param(
 [Parameter(Mandatory=$true)][string]$Installation,
 [Parameter(Mandatory=$true)][int]$ParentProcessId,
 [Parameter(Mandatory=$true)][string]$Version,
 [switch]$Restart
)
$ErrorActionPreference='Stop'
$installation=[IO.Path]::GetFullPath($Installation).TrimEnd('\')
$work=$PSScriptRoot
. (Join-Path $work 'GitHubUpdate.ps1')
$store=Get-GitHubUpdateStore $installation
if ((Split-Path -Parent $work) -ne $store -or (Split-Path -Leaf $work) -notmatch '^update-[a-f0-9]{32}$' -or
    (Get-Item -LiteralPath $work -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
 throw 'Ungültiger Arbeitsordner des automatischen Updates.'
}
$resultPath=Join-Path $store 'result.txt'
$result='Automatisches Update fehlgeschlagen. Die bisherige Installation wird erneut geöffnet.'
$exitCode=1
$canRestart=$true
try {
 $parent=Get-Process -Id $ParentProcessId -ErrorAction SilentlyContinue
 if ($parent -and !$parent.WaitForExit(30000)) {
  $canRestart=$false
  throw 'Die Anwendung wurde nicht geschlossen.'
 }
 $dataPath=[IO.Path]::GetFullPath((Join-Path $installation 'data')).TrimEnd('\').ToUpperInvariant()
 $sha=[Security.Cryptography.SHA256]::Create()
 try { $identity=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($dataPath))).Replace('-','') }
 finally { $sha.Dispose() }
 $mutex=[Threading.Mutex]::new($false,('Local\GameManager.Data.'+$identity))
 $locked=$false
 try {
  try { $locked=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked=$true }
  if (!$locked) {
   $canRestart=$false
   throw 'Diese Installation wurde inzwischen wieder geöffnet.'
  }
  $package=Join-Path $work 'package'
  # Run the same verified script as Updater.exe, outside the installed app process.
  $update=& (Join-Path $package 'src\Update.ps1') -Source $package -Target $installation -NoUI
  $result='Update auf '+$Version+' installiert.'
  if ($update.OldBackupsCleared -eq $false) { $result+=' Einige ältere Sicherungen konnten nicht gelöscht werden.' }
  $exitCode=0
 } finally {
  if ($locked) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
 }
} catch {
 $log=Join-Path $store 'last-error.txt'
 $details=$_.Exception.Message
 if ($details -like '*Wiederherstellung für*') {
  $canRestart=$false
  $result='Update fehlgeschlagen. Bitte die Sicherung unter UpdateBackups prüfen.'
 }
 [IO.File]::WriteAllText($log,$details,[Text.Encoding]::UTF8)
} finally {
 [IO.File]::WriteAllText($resultPath,$result,[Text.Encoding]::UTF8)
 try { Remove-Item -LiteralPath $work -Recurse -Force } catch { }
 if ($Restart -and $canRestart -and (Test-Path -LiteralPath (Join-Path $installation 'GameManager.exe'))) {
  Start-Process -FilePath (Join-Path $installation 'GameManager.exe') -WorkingDirectory $installation -WindowStyle Normal
 }
}
exit $exitCode
