$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'src/GitHubUpdate.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.AutoUpdateTest-'+[guid]::NewGuid().ToString('N'))
$installation=Join-Path $root 'Installed Game Manager'
$store=Get-GitHubUpdateStore $installation
$work=Join-Path $store ('update-'+[guid]::NewGuid().ToString('N'))
$package=Join-Path $work 'package'
function Assert($condition,[string]$message) { if (!$condition) { throw ('FAILED: '+$message) } }
function Assert-Throws([scriptblock]$action,[string]$message) {
 $failed=$false
 try { $null=& $action } catch { $failed=$true }
 Assert $failed $message
}
try {
 $releaseRoot=$repo
 $version=(Get-Content -LiteralPath (Join-Path $releaseRoot 'src/ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version
 $archive=Join-Path $releaseRoot ('output/Release-'+$version+'.zip')
 $hash=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
 $release=[pscustomobject]@{
  tag_name='v'+$version; draft=$false; prerelease=$false
  assets=@([pscustomobject]@{name='Release-'+$version+'.zip'; state='uploaded'; id=123; size=(Get-Item -LiteralPath $archive).Length; digest='sha256:'+$hash})
 }
 Assert (!(Get-GitHubUpdateCandidate $release ([version]$version))) 'current version does not download'
 $release.prerelease=$true
 Assert (!(Get-GitHubUpdateCandidate $release ([version]'0.0.0'))) 'prerelease does not download'
 $release.prerelease=$false
 $candidate=Get-GitHubUpdateCandidate $release ([version]'0.0.0')
 Assert ($candidate.Sha256 -eq $hash -and $candidate.Version -eq $version -and $candidate.AssetId -eq 123) 'select versioned asset and digest'
 $release.assets[0].digest='sha1:'+('0'*40)
 Assert-Throws { Get-GitHubUpdateCandidate $release ([version]'0.0.0') } 'missing SHA-256 rejects update'
 $wrong=[pscustomobject]@{Version=$version; Size=$candidate.Size; Sha256='0'*64}
 Assert-Throws { Expand-VerifiedGitHubUpdate $archive $package $wrong } 'wrong digest is rejected before extraction'
 Assert (!(Test-Path -LiteralPath $package)) 'failed verification leaves no package'
 $release.assets[0].digest='sha256:'+$hash
 [IO.Directory]::CreateDirectory($store) | Out-Null
 $tokenFile=Join-Path $store 'fixture-access.dat'
 $secure=ConvertTo-SecureString 'fixture-token' -AsPlainText -Force
 try { [IO.File]::WriteAllText($tokenFile,($secure | ConvertFrom-SecureString)) }
 finally { $secure.Dispose() }
 $script:fixtureCalls=[Collections.Generic.List[string]]::new()
 $script:fixtureArchive=$archive
 $script:fixtureExpectedToken=''
 function Open-GitHubUpdateResponse([uri]$uri,[string]$accept,[string]$token='') {
  $script:fixtureCalls.Add($uri.Host)
  $response=[pscustomobject]@{StatusCode=200; Headers=@{}; Stream=$null}
  if ($uri.AbsolutePath -like '*/releases/latest') {
   Assert ($token -eq $script:fixtureExpectedToken -and $accept -eq 'application/vnd.github+json') 'metadata uses the configured authentication mode'
   $json=$release | ConvertTo-Json -Depth 5 -Compress
   $response.Stream=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($json))
  } elseif ($uri.AbsolutePath -like '*/releases/assets/123') {
   Assert (!$token -and $accept -eq 'application/octet-stream') 'public asset request uses binary accept without a token'
   $response.StatusCode=302
   $response.Headers.Location='https://release-assets.githubusercontent.com/mock-asset'
  } else {
   Assert ($uri.Host -eq 'release-assets.githubusercontent.com' -and !$token) 'download redirect never receives the GitHub token'
   $response.Stream=[IO.File]::OpenRead($script:fixtureArchive)
  }
  $response | Add-Member ScriptMethod GetResponseStream { $this.Stream }
  $response | Add-Member ScriptMethod Dispose { if ($this.Stream) { $this.Stream.Dispose() } }
  return $response
 }
 $ready=Get-GitHubUpdatePackage ([version]'0.0.0') $tokenFile $work
 Assert ($ready.Version -eq $version -and $script:fixtureCalls.Count -eq 3) 'background download follows metadata and verified asset flow'
 & {
  function Get-GitHubUpdateFeed { [pscustomobject]@{Repository='example/public-downloads'; Private=$false} }
  $script:fixtureExpectedToken=''
  $script:fixtureCalls.Clear()
  $current=Get-GitHubUpdatePackage ([version]$version) 'no-token-needed' $work
  Assert (!$current -and $script:fixtureCalls.Count -eq 1) 'public channel checks without credentials and skips current version'
 }
 Assert (!(Test-Path -LiteralPath (Join-Path $package 'data'))) 'download never stages publisher data'
 foreach ($name in @('GitHubUpdate.ps1','AutoUpdateHandoff.ps1')) {
  Copy-Item -LiteralPath (Join-Path $repo ('src/'+$name)) -Destination $work
 }
 [IO.Directory]::CreateDirectory((Join-Path $installation 'src')) | Out-Null
 [IO.Directory]::CreateDirectory((Join-Path $installation 'data')) | Out-Null
 Copy-Item -LiteralPath (Join-Path $package 'GameManager.exe') -Destination $installation
 Set-Content -LiteralPath (Join-Path $installation 'src/App.ps1') -Value '# Previous installation'
 Set-Content -LiteralPath (Join-Path $installation 'data/profiles.json') -Value '{"Version":4,"PrivateSetting":"keep","Games":[],"Profiles":[]}'
 Set-Content -LiteralPath (Join-Path $installation 'data/calibrations.json') -Value '{"Calibrations":[{"Id":"personal","Dpi":1600}]}'
 Set-Content -LiteralPath (Join-Path $installation 'data/custom-image.png') -Value 'personal image'
 $oldBackup=Join-Path $installation 'UpdateBackups\20260401-110000-a0123456'
 $null=[IO.Directory]::CreateDirectory($oldBackup)
 Set-Content -LiteralPath (Join-Path $oldBackup 'old.txt') -Value 'obsolete backup'
 $imageHash=(Get-FileHash -LiteralPath (Join-Path $installation 'data/custom-image.png')).Hash
 $hostExe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
 $parent=Start-Process -FilePath $hostExe -ArgumentList '-NoProfile -Command "Start-Sleep -Seconds 2"' -WindowStyle Hidden -PassThru
 $worker=Start-Process -FilePath $hostExe -ArgumentList ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+(Join-Path $work 'AutoUpdateHandoff.ps1')+'" -Installation "'+$installation+'" -ParentProcessId '+$parent.Id+' -Version '+$version) -WindowStyle Hidden -PassThru
 if (!$worker.WaitForExit(45000)) { throw 'Automatic update fixture timed out.' }
 if ($worker.ExitCode -ne 0) { throw (Get-Content -LiteralPath (Join-Path $store 'last-error.txt') -Raw) }
 $profiles=Get-Content -LiteralPath (Join-Path $installation 'data/profiles.json') -Raw | ConvertFrom-Json
 Assert ($profiles.PrivateSetting -eq 'keep') 'installer retains personal settings'
 $calibrations=Get-Content -LiteralPath (Join-Path $installation 'data/calibrations.json') -Raw | ConvertFrom-Json
 Assert ($calibrations.Calibrations[0].Id -eq 'personal' -and $calibrations.Calibrations[0].Dpi -eq 1600) 'installer retains calibration data when adding schema defaults'
 Assert ((Get-FileHash -LiteralPath (Join-Path $installation 'data/custom-image.png')).Hash -eq $imageHash) 'installer retains custom image'
 Assert ((Get-Content -LiteralPath (Join-Path $installation 'manifest.json') -Raw | ConvertFrom-Json).Version -eq $version) 'installer records new version'
 Assert (@(Get-ChildItem -LiteralPath (Join-Path $installation 'UpdateBackups') -Directory).Count -eq 1) 'installer retains one backup'
 Assert (!(Test-Path -LiteralPath $oldBackup)) 'automatic update removes the previous backup'
 Assert (!(Test-Path -LiteralPath $work)) 'handoff removes temporary package'
 & {
  Add-Type -AssemblyName PresentationFramework
  . (Join-Path $repo 'src/AutoUpdateUI.ps1')
  $script:autoUpdateStore=$store
  $script:autoUpdateInstallation=$installation
  $script:autoUpdatePoll=[Windows.Threading.DispatcherTimer]::new()
  $AutoUpdateStatus=[pscustomobject]@{Text=''}
  $window=[pscustomobject]@{IsActive=$false; Closed=$false}
  $window | Add-Member ScriptMethod Close { $this.Closed=$true }
  $script:changelogUpdateButton=[pscustomobject]@{IsEnabled=$false}
  $decisions=[System.Collections.Generic.Queue[bool]]::new()
  $decisions.Enqueue($false)
  $decisions.Enqueue($true)
  $calls=[System.Collections.Generic.List[string]]::new()
  function Confirm-AutoUpdateInstallation([string]$offeredVersion) {
   $calls.Add('prompt:'+ $offeredVersion)
   Assert (!$script:autoUpdatePoll.IsEnabled) 'polling is stopped during the modal prompt'
   $decisions.Dequeue()
  }
  function Commit-CurveTable { $calls.Add('save') }
  function Start-Process($FilePath,$ArgumentList,$WorkingDirectory,$WindowStyle) { $calls.Add('install') }

  $null=New-Item -ItemType Directory -Path $work
  $script:autoUpdateReady=[pscustomobject]@{Version=$version}
  $script:autoUpdateWork=$work
  $script:autoUpdatePoll.Start()
  Complete-AutoUpdateCheck
  Assert ($calls.Count -eq 0) 'background window does not prompt'
  $window.IsActive=$true
  $script:changelogOpen=$true
  Complete-AutoUpdateCheck
  Assert ($calls.Count -eq 0) 'open changelog defers the prompt'
  $script:changelogOpen=$false
  Complete-AutoUpdateCheck
  Assert (($calls -join ',') -eq ('prompt:'+$version) -and !$window.Closed) 'cancellation neither installs nor closes the main window'
  Assert (!$script:autoUpdateReady -and !(Test-Path -LiteralPath $work) -and $script:changelogUpdateButton.IsEnabled) 'cancellation cleans the download and allows retry'
  Complete-AutoUpdateCheck
  Assert ($calls.Count -eq 1) 'cancellation does not immediately prompt again'

  $null=New-Item -ItemType Directory -Path $work
  $script:autoUpdateReady=[pscustomobject]@{Version=$version}
  $script:autoUpdateWork=$work
  $script:autoUpdatePoll.Start()
  Complete-AutoUpdateCheck
  Assert (($calls -join ',') -eq ("prompt:$version,prompt:$version,save,install") -and $window.Closed -and $script:autoUpdateHandedOff) 'confirmation saves edits, starts installation and closes the main window'
 }
 'PASS: update confirmation and cancellation, integrity check, detached installation, personal data and backups.'
} finally {
 $fullRoot=[IO.Path]::GetFullPath($root)
 if ($fullRoot.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and
     (Split-Path -Leaf $fullRoot) -like 'GameManager.AutoUpdateTest-*' -and (Test-Path -LiteralPath $fullRoot)) {
  Remove-Item -LiteralPath $fullRoot -Recurse -Force
 }
 $storeRoot=[IO.Path]::GetFullPath((Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'GameManager\Updates'))
 if ((Split-Path -Parent $store) -eq $storeRoot -and (Split-Path -Leaf $store) -match '^[A-F0-9]{64}$' -and (Test-Path -LiteralPath $store)) {
  Remove-Item -LiteralPath $store -Recurse -Force
 }
}
