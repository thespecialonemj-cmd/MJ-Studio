param([Parameter(Mandatory=$true)][string]$Version,[switch]$Dev)
$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
. (Join-Path $PSScriptRoot 'src\Changelog.ps1')
$releaseNotes=Get-ReleaseNotes
if ($Version -ne [string]$releaseNotes.Version) { throw 'Build-Version stimmt nicht mit ReleaseNotes.json überein.' }
$automation = [System.Management.Automation.PowerShell].Assembly.Location
$buildDirectory=Join-Path $PSScriptRoot 'output\build'
[IO.Directory]::CreateDirectory($buildDirectory) | Out-Null
$compiledExe=Join-Path $buildDirectory 'GameManager.exe'
$versionSource=Join-Path $buildDirectory 'Version.cs'
('[assembly: System.Reflection.AssemblyVersion("'+$version+'.0")][assembly: System.Reflection.AssemblyFileVersion("'+$version+'.0")][assembly: System.Reflection.AssemblyInformationalVersion("'+$version+'")]') | Set-Content -LiteralPath $versionSource -Encoding UTF8
& $compiler /nologo /target:winexe "/out:$compiledExe" "/win32icon:$PSScriptRoot\src\App.ico" "/reference:$automation" /reference:System.Windows.Forms.dll "$PSScriptRoot\src\Launcher.cs" $versionSource
if ($LASTEXITCODE -ne 0) { throw 'Build fehlgeschlagen.' }
if ($Dev) {
 Copy-Item -LiteralPath $compiledExe -Destination (Join-Path $PSScriptRoot 'GameManager.exe') -Force
 Write-Output 'Entwicklungsbuild im Projektstamm erstellt.'
 return
}
$compiledUpdater=Join-Path $buildDirectory 'Updater.exe'
& $compiler /nologo /target:winexe "/out:$compiledUpdater" "/win32icon:$PSScriptRoot\src\App.ico" "/reference:$automation" /reference:System.Windows.Forms.dll "$PSScriptRoot\src\UpdaterLauncher.cs" $versionSource
if ($LASTEXITCODE -ne 0) { throw 'Updater-Build fehlgeschlagen.' }

# Assemble every package from a fresh directory using the runtime allowlist.
$output=Join-Path $PSScriptRoot 'output'
$package=Join-Path $output ('package-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory((Join-Path $package 'src')) | Out-Null
try {
 Copy-Item -LiteralPath $compiledExe,$compiledUpdater,(Join-Path $PSScriptRoot 'Start.cmd'),(Join-Path $PSScriptRoot 'UpdateSchema.json') -Destination $package
 $runtime=@(
  'App.ps1','App.ico','TitleBar.ico','BrandLogo.png','MainWindow.xaml','Fluent.xaml',
  'AnalogMovement.ps1','AutoUpdateHandoff.ps1','AutoUpdateUI.ps1','Autoclicker.ps1',
  'Changelog.ps1','Crosshair.ps1','CurveEditor.ps1','CurveView.ps1','Equalizer.ps1','EqualizerAudio.cs',
  'GameEditor.ps1','Games.ps1','GitHubUpdate.ps1','GitHubUpdateFeed.json','GlobalMappings.ps1','GlobalToggleHotkeys.ps1',
  'IconStorage.ps1','KeyCapture.ps1','Mapping.ps1','MappingSettings.ps1','ProcessIcon.ps1',
  'ProfileScrolling.ps1','Randomization.ps1','Recoil.ps1','ReleaseNotes.json','Scope.ps1',
  'StanceEditors.ps1','StateCleanup.ps1','StateStorage.ps1','Update.ps1','WeaponOverlay.ps1',
  'WeaponOverview.ps1','WeaponProfileEditor.ps1','WindowSizing.ps1'
 )
 foreach ($name in $runtime) {
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot ('src\'+$name)) -Destination (Join-Path $package 'src')
 }
 $files=foreach ($file in Get-ChildItem -LiteralPath $package -Recurse -File) {
  @{Path=$file.FullName.Substring($package.Length+1); SHA256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash}
 }
 [ordered]@{Version=$Version; BuiltAt=(Get-Date).ToUniversalTime().ToString('o'); Files=@($files)} |
  ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $package 'manifest.json') -Encoding UTF8
 $archive=Join-Path $output ('Release-'+$Version+'.zip')
 Compress-Archive -Path (Join-Path $package '*') -DestinationPath $archive -Force
 Write-Output ('Release-Paket für GitHub erstellt: '+$archive)
} finally {
 $absolute=[IO.Path]::GetFullPath($package)
 if ((Split-Path -Parent $absolute) -eq [IO.Path]::GetFullPath($output) -and
     (Split-Path -Leaf $absolute) -match '^package-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $absolute)) {
  Remove-Item -LiteralPath $absolute -Recurse -Force
 }
}
