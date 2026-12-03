$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$version=(Get-Content -LiteralPath (Join-Path $root 'src/ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version
$archive=Join-Path $root ('output/Release-'+$version+'.zip')
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.CleanRelease-'+[guid]::NewGuid().ToString('N'))
try {
 Expand-Archive -LiteralPath $archive -DestinationPath $fixture
 $manifest=Get-Content -LiteralPath (Join-Path $fixture 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if ($manifest.Version -ne $version) { throw 'Release version mismatch.' }
 $unexpected=@(Get-ChildItem -LiteralPath $fixture -Force | Where-Object Name -notin @('GameManager.exe','Updater.exe','Start.cmd','UpdateSchema.json','manifest.json','src'))
 if ($unexpected.Count) { throw 'Release contains files outside the runtime allowlist.' }
 foreach ($file in $manifest.Files) {
  $path=Join-Path $fixture $file.Path
  if (!(Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $file.SHA256) { throw ('Release file did not verify: '+$file.Path) }
 }
 $feed=Get-Content -LiteralPath (Join-Path $fixture 'src/GitHubUpdateFeed.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if ($feed.Private -or $feed.Repository -ne 'thespecialonemj-cmd/MJ-Studio') { throw 'Wrong public update channel.' }
 foreach ($name in @('GameManager.exe','Updater.exe')) {
  if ([Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $fixture $name)).ProductVersion -ne $version) { throw ('Wrong version: '+$name) }
 }
 foreach ($pass in 1,2) {
  $process=Start-Process -FilePath (Join-Path $fixture 'GameManager.exe') -ArgumentList '--check' -WorkingDirectory $fixture -WindowStyle Hidden -PassThru
  if (!$process.WaitForExit(30000)) { $process.Kill(); throw 'Clean startup timed out.' }
  if ($process.ExitCode -ne 0) { throw ('Startup failed: '+$process.ExitCode) }
  $profiles=Get-Content -LiteralPath (Join-Path $fixture 'data/profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $calibrations=Get-Content -LiteralPath (Join-Path $fixture 'data/calibrations.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($profiles.Version -ne 4 -or $profiles.Games.Count -or $profiles.Profiles.Count -or $calibrations.Calibrations.Count) {
   throw 'A clean installation must have no game, weapon or calibration profiles.'
  }
 }
 'PASS: public package allowlist, file hashes, first start and reopening an empty profile library.'
} finally {
 $absolute=[IO.Path]::GetFullPath($fixture)
 if ($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and
     (Split-Path -Leaf $absolute) -like 'GameManager.CleanRelease-*' -and (Test-Path -LiteralPath $absolute)) {
  Remove-Item -LiteralPath $absolute -Recurse -Force
 }
}
