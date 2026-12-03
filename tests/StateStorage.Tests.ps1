$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'src\StateStorage.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.Storage-'+[guid]::NewGuid().ToString('N'))
$assertions=0
function Assert($value,[string]$message){if(!$value){throw ('FAILED: '+$message)};$script:assertions++}
function Throws([scriptblock]$action){try{& $action;return $false}catch{return $true}}
Add-Type -TypeDefinition @'
public static class StorageLockTest {
 public static void ReleaseAfter(System.IO.Stream stream,int ms){
  var thread=new System.Threading.Thread(()=>{System.Threading.Thread.Sleep(ms);stream.Dispose();});thread.IsBackground=true;thread.Start();
 }
}
'@
try{
 [IO.Directory]::CreateDirectory($root)|Out-Null
 $library=Join-Path $root 'calibrations.json';$profiles=Join-Path $root 'profiles.json'
 $oldLibrary='{"Version":1,"Calibrations":[{"Id":"old","Name":"Kalibrierung ä"}]}'
 $newLibrary='{"Version":1,"Calibrations":[{"Id":"new","Name":"Kalibrierung ö"}]}'
 $oldProfiles='{"Version":4,"Games":[{"Id":"game"}],"Profiles":[],"Revision":1}'
 $newProfiles='{"Version":4,"Games":[{"Id":"game"}],"Profiles":[],"Revision":2}'
 [RecoilStudio.StateFiles]::SavePair($library,$oldLibrary,$profiles,$oldProfiles)
 Assert (([RecoilStudio.StateFiles]::ReadText($library)|ConvertFrom-Json).Calibrations[0].Name -eq 'Kalibrierung ä') 'UTF8 JSON preserves calibration names'
 $time=(Get-Item $library).LastWriteTimeUtc
 [RecoilStudio.StateFiles]::SavePair($library,$oldLibrary,$profiles,$newProfiles)
 Assert ((Get-Item $library).LastWriteTimeUtc -eq $time) 'profile-only save does not rewrite calibration library'
 Assert ([RecoilStudio.StateFiles]::ReadText($profiles+'.bak') -eq $oldProfiles) 'atomic replacement preserves previous valid data in backup'
 $locked=[IO.File]::Open($library,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try{
  Assert (Throws {[RecoilStudio.StateFiles]::SavePair($library,$newLibrary,$profiles,$oldProfiles)}) 'persistent file lock reports save failure'
  Assert ([RecoilStudio.StateFiles]::ReadText($library) -eq $oldLibrary) 'locked calibration destination remains present and unchanged'
  Assert ([RecoilStudio.StateFiles]::ReadText($profiles) -eq $newProfiles) 'failed calibration commit does not replace profile state'
  $staged=@(Get-ChildItem -LiteralPath $root -Filter 'calibrations.json.*.tmp')
  Assert ($staged.Count -gt 0 -and ([RecoilStudio.StateFiles]::ReadText($staged[0].FullName)|ConvertFrom-Json).Calibrations[0].Id -eq 'new') 'failed replacement retains complete uniquely named recovery file'
 }finally{$locked.Dispose()}
 $locked=[IO.File]::Open($library,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 [StorageLockTest]::ReleaseAfter($locked,150)
 [RecoilStudio.StateFiles]::SavePair($library,$newLibrary,$profiles,$newProfiles)
 Assert ([RecoilStudio.StateFiles]::ReadText($library) -eq $newLibrary) 'transient external file lock is retried successfully'
 $locked=[IO.File]::Open($profiles,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try{
  Assert (Throws {[RecoilStudio.StateFiles]::SavePair($library,$oldLibrary,$profiles,$oldProfiles)}) 'blocked profile destination reports failure'
  Assert ([RecoilStudio.StateFiles]::ReadText($library) -eq $newLibrary) 'profile commit failure restores previous calibration library'
 }finally{$locked.Dispose()}
 $recovery=Join-Path $root 'recovery';[IO.Directory]::CreateDirectory($recovery)|Out-Null
 $path=Join-Path $recovery 'calibrations.json'
 [IO.File]::WriteAllText($path+'.tmp',$newLibrary,[Text.UTF8Encoding]::new($true))
 Restore-MissingStateFile $path 'Calibration'
 Assert ([RecoilStudio.StateFiles]::ReadText($path) -eq $newLibrary -and (Test-Path -LiteralPath ($path+'.tmp'))) 'missing calibration file recovers from legacy tmp without consuming original'
 [IO.File]::WriteAllText($path+'.tmp',$oldLibrary)
 Restore-MissingStateFile $path 'Calibration'
 Assert ([RecoilStudio.StateFiles]::ReadText($path) -eq $newLibrary) 'existing main file takes priority over stale temporary data'
 $bad=Join-Path $recovery 'profiles.json';[IO.File]::WriteAllText($bad+'.tmp','{broken')
 Assert (Throws {Restore-MissingStateFile $bad 'Profiles'}) 'invalid leftover tmp blocks creation of empty default profile data'
 Assert (!(Test-Path -LiteralPath $bad) -and (Test-Path -LiteralPath ($bad+'.tmp'))) 'invalid recovery source remains untouched'
 $backupPath=Join-Path $recovery 'backup-only.json';[IO.File]::WriteAllText($backupPath+'.bak',$oldLibrary)
 Restore-MissingStateFile $backupPath 'Calibration'
 Assert ([RecoilStudio.StateFiles]::ReadText($backupPath) -eq $oldLibrary) 'missing state can recover from valid last-good backup'
 $parallel=Join-Path $root 'parallel';[IO.Directory]::CreateDirectory($parallel)|Out-Null
 $worker=Join-Path $root 'worker.ps1'
 @'
param($Module,$Directory,[int]$Number)
$ErrorActionPreference='Stop'
. $Module
foreach($iteration in 1..3){
 $library=@{Version=1;Calibrations=@();Worker=$Number;Iteration=$iteration}|ConvertTo-Json -Compress
 $profiles=@{Version=4;Games=@();Profiles=@();Worker=$Number;Iteration=$iteration}|ConvertTo-Json -Compress
 [RecoilStudio.StateFiles]::SavePair((Join-Path $Directory 'calibrations.json'),$library,(Join-Path $Directory 'profiles.json'),$profiles)
}
'@ | Set-Content -LiteralPath $worker -Encoding UTF8
 $workers=@()
 foreach($number in 1..4){
  $start=[Diagnostics.ProcessStartInfo]::new('powershell.exe')
  $start.Arguments='-NoProfile -ExecutionPolicy Bypass -File "'+$worker+'" -Module "'+(Join-Path $repo 'src\StateStorage.ps1')+'" -Directory "'+$parallel+'" -Number '+$number
  $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.RedirectStandardError=$true
  $workers+=[Diagnostics.Process]::Start($start)
 }
 $failures=@()
 foreach($process in $workers){
  if(!$process.WaitForExit(20000)){$process.Kill();$failures+='timeout'}
  elseif($process.ExitCode -ne 0){$failures+=$process.StandardError.ReadToEnd()}
  $process.Dispose()
 }
 Assert ($failures.Count -eq 0) ('concurrent writers finish without temporary-name collisions: '+($failures -join ' '))
 $parallelLibrary=Get-Content -LiteralPath (Join-Path $parallel 'calibrations.json') -Raw -Encoding UTF8|ConvertFrom-Json
 $parallelProfiles=Get-Content -LiteralPath (Join-Path $parallel 'profiles.json') -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($parallelLibrary.Worker -eq $parallelProfiles.Worker -and $parallelLibrary.Iteration -eq $parallelProfiles.Iteration) 'concurrent writes serialize matching calibration and profile snapshots'
 Write-Output "PASS: $assertions storage assertions (atomic replacement, locks, retries, rollback, recovery, UTF8)."
}finally{
 $absolute=[IO.Path]::GetFullPath($root)
 if($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $absolute -Leaf) -like 'GameManager.Storage-*'){Remove-Item -LiteralPath $absolute -Recurse -Force}
}
