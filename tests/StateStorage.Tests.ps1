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
 $profiles=Join-Path $root 'profiles.json'
 $oldProfiles='{"Version":5,"Games":[{"Id":"game","Name":"Spiele ä"}],"Profiles":[],"Revision":1}'
 $newProfiles='{"Version":5,"Games":[{"Id":"game","Name":"Spiele ö"}],"Profiles":[],"Revision":2}'
 [RecoilStudio.StateFiles]::WriteJson($profiles,$oldProfiles)
 Assert (([RecoilStudio.StateFiles]::ReadText($profiles)|ConvertFrom-Json).Games[0].Name -eq 'Spiele ä') 'UTF8 JSON preserves game names'
 $time=(Get-Item $profiles).LastWriteTimeUtc
 [RecoilStudio.StateFiles]::WriteJson($profiles,$oldProfiles)
 Assert ((Get-Item $profiles).LastWriteTimeUtc -eq $time) 'unchanged profiles are not rewritten'
 [RecoilStudio.StateFiles]::WriteJson($profiles,$newProfiles)
 Assert ([RecoilStudio.StateFiles]::ReadText($profiles+'.bak') -eq $oldProfiles) 'atomic replacement preserves previous valid data in backup'
 $locked=[IO.File]::Open($profiles,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try {
  Assert (Throws {[RecoilStudio.StateFiles]::WriteJson($profiles,$oldProfiles)}) 'persistent file lock reports save failure'
  Assert ([RecoilStudio.StateFiles]::ReadText($profiles) -eq $newProfiles) 'locked profile remains unchanged'
  $staged=@(Get-ChildItem -LiteralPath $root -Filter 'profiles.json.*.tmp')
  Assert ($staged.Count -gt 0 -and [RecoilStudio.StateFiles]::ReadText($staged[0].FullName) -eq $oldProfiles) 'failed write leaves a complete recovery copy'
 } finally { $locked.Dispose() }
 $locked=[IO.File]::Open($profiles,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 [StorageLockTest]::ReleaseAfter($locked,150)
 [RecoilStudio.StateFiles]::WriteJson($profiles,$oldProfiles)
 Assert ([RecoilStudio.StateFiles]::ReadText($profiles) -eq $oldProfiles) 'transient file locks are retried'
 $recovery=Join-Path $root 'recovery'; [IO.Directory]::CreateDirectory($recovery)|Out-Null
 $path=Join-Path $recovery 'profiles.json'
 [IO.File]::WriteAllText($path+'.tmp',$newProfiles,[Text.UTF8Encoding]::new($true))
 Restore-MissingStateFile $path
 Assert ([RecoilStudio.StateFiles]::ReadText($path) -eq $newProfiles -and (Test-Path -LiteralPath ($path+'.tmp'))) 'profile recovery leaves its source intact'
 [IO.File]::WriteAllText($path+'.tmp',$oldProfiles)
 Restore-MissingStateFile $path
 Assert ([RecoilStudio.StateFiles]::ReadText($path) -eq $newProfiles) 'existing profiles take priority over a stale temporary file'
 $bad=Join-Path $recovery 'invalid.json'; [IO.File]::WriteAllText($bad+'.tmp','{broken')
 Assert (Throws {Restore-MissingStateFile $bad}) 'bad recovery data blocks creation of blank profiles'
 Assert (!(Test-Path -LiteralPath $bad) -and (Test-Path -LiteralPath ($bad+'.tmp'))) 'invalid recovery source remains intact'
 $backupPath=Join-Path $recovery 'backup-only.json'; [IO.File]::WriteAllText($backupPath+'.bak',$oldProfiles)
 Restore-MissingStateFile $backupPath
 Assert ([RecoilStudio.StateFiles]::ReadText($backupPath) -eq $oldProfiles) 'last good backup can restore missing profiles'
 $parallel=Join-Path $root 'parallel';[IO.Directory]::CreateDirectory($parallel)|Out-Null
 $worker=Join-Path $root 'worker.ps1'
 @'
param($Module,$Directory,[int]$Number)
$ErrorActionPreference='Stop'
. $Module
foreach($iteration in 1..3){
 $profiles=@{Version=5;Games=@();Profiles=@();Worker=$Number;Iteration=$iteration}|ConvertTo-Json -Compress
 [RecoilStudio.StateFiles]::WriteJson((Join-Path $Directory 'profiles.json'),$profiles)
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
 $parallelProfiles=Get-Content -LiteralPath (Join-Path $parallel 'profiles.json') -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($parallelProfiles.Worker -in 1..4 -and $parallelProfiles.Iteration -eq 3) 'last concurrent write contains a complete profile snapshot'
 Write-Output "PASS: $assertions storage assertions (atomic replacement, locks, retries, rollback, recovery, UTF8)."
}finally{
 $absolute=[IO.Path]::GetFullPath($root)
 if($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $absolute -Leaf) -like 'GameManager.Storage-*'){Remove-Item -LiteralPath $absolute -Recurse -Force}
}
