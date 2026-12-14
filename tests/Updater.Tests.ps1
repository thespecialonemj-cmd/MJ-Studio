param([string]$PreviewDirectory='')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$root=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.UpdateTests-'+[guid]::NewGuid())
$assertions=0
function Assert($value,[string]$message) { if (!$value) { throw ('FAILED: '+$message+' '+$script:lastUpdaterError) }; $script:assertions++ }
function Write-Json($value,[string]$path) { [IO.Directory]::CreateDirectory((Split-Path $path -Parent)) | Out-Null; $value | ConvertTo-Json -Depth 40 | Set-Content -LiteralPath $path -Encoding UTF8 }
function Run-Updater([string]$source,[string]$target,[switch]$Check) {
 $arguments='--no-ui --source "'+$source+'" --target "'+$target+'"'
 if ($Check) { $arguments+=' --check' }
 $start=[Diagnostics.ProcessStartInfo]::new()
 $start.FileName=Join-Path $published 'Updater.exe'; $start.Arguments=$arguments; $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.RedirectStandardError=$true
 $process=[Diagnostics.Process]::Start($start)
 $errorTask=$process.StandardError.ReadToEndAsync()
 if (!$process.WaitForExit(60000)) { $process.Kill(); throw 'Updater-Test überschritt das Zeitlimit.' }
 $script:lastUpdaterError=$errorTask.GetAwaiter().GetResult()
 return $process.ExitCode
}
function New-OldInstallation([string]$path) {
 [IO.Directory]::CreateDirectory((Join-Path $path 'src')) | Out-Null
 [IO.Directory]::CreateDirectory((Join-Path $path 'data\My Game\weapons')) | Out-Null
 'old executable' | Set-Content -LiteralPath (Join-Path $path 'GameManager.exe')
 'old app' | Set-Content -LiteralPath (Join-Path $path 'src\App.ps1')
 'old recoil' | Set-Content -LiteralPath (Join-Path $path 'src\Recoil.ps1')
 $retiredSchema=Get-Content -LiteralPath (Join-Path $repo 'UpdateSchema.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 foreach ($relative in $retiredSchema.RetiredFiles) { 'obsolete program' | Set-Content -LiteralPath (Join-Path $path $relative) }
 'my custom image' | Set-Content -LiteralPath (Join-Path $path 'data\My Game\weapons\custom.png')
 'private arbitrary settings' | Set-Content -LiteralPath (Join-Path $path 'data\custom-settings.txt')
 [IO.Directory]::CreateDirectory((Join-Path $path 'data\icons\nested'))|Out-Null
 'old icon' | Set-Content -LiteralPath (Join-Path $path 'data\icons\old.png')
 'unassigned old icon' | Set-Content -LiteralPath (Join-Path $path 'data\icons\nested\unused.png')
 [IO.File]::SetAttributes((Join-Path $path 'data\icons'),([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReadOnly))
 Write-Json ([pscustomobject]@{
  Version=4; ActiveId='my-weapon'; ActiveGameId='my-game'; StandingKeys=@('Space'); CrouchingKeys=@('C')
  Settings=[pscustomobject]@{Enabled=$false;Count=0;Name='';Note=$null;Unknown='keep'}
  GlobalMappings=@([pscustomobject]@{Input='F10';Output='MouseX1';Enabled=$true;HoldEnabled=$true});GlobalMappingHoldMs=650
  Games=@([pscustomobject]@{Id='my-game';Name='My Game';Icon='icons/old.png';CalibrationId='my-cal';ShowWeaponCard=$false;MappingHoldEnabled=$true;MappingHoldMs=550;Mappings=@([pscustomobject]@{Input='C';Output='H';Enabled=$true},[pscustomobject]@{Input='G';Output='J';Enabled=$false;HoldEnabled=$false})})
  Profiles=@([pscustomobject]@{Id='my-weapon';Name='Private weapon';GameId='my-game';CalibrationId='my-cal';FireRateRpm=900;Attachments=@('personal-attachment');Standing=@([pscustomobject]@{Speed=13;Angle=180;DurationMs=123});Crouching=@([pscustomobject]@{Speed=7;Angle=190;DurationMs=321})})
 }) (Join-Path $path 'data\profiles.json')
 Write-Json ([pscustomobject]@{Version=1;Calibrations=@([pscustomobject]@{Id='my-cal';Name='My calibration';Dpi=1600;Horizontal=[pscustomobject]@{CountsPerDegree=123.45};Vertical=$null})}) (Join-Path $path 'data\calibrations.json')
}
try {
 $published=Join-Path $root 'Published package'
 $version=(Get-Content -LiteralPath (Join-Path $repo 'src/ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version
 Expand-Archive -LiteralPath (Join-Path $repo ('output/Release-'+$version+'.zip')) -DestinationPath $published
 $source=Join-Path $root 'New release'; $target=Join-Path $root 'Existing installation'
 [IO.Directory]::CreateDirectory($source) | Out-Null
 $manifest=Get-Content -LiteralPath (Join-Path $published 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 $entries=@()
 foreach ($entry in $manifest.Files) {
  $relative=$entry.Path.Replace('/','\')
  if ($relative -notlike 'src\*' -and $relative -notin @('GameManager.exe','Updater.exe','Start.cmd','LIESMICH.txt','UpdateSchema.json')) { continue }
  $destination=Join-Path $source $relative; [IO.Directory]::CreateDirectory((Split-Path $destination -Parent)) | Out-Null
  Copy-Item -LiteralPath (Join-Path $published $relative) -Destination $destination
  $entries+=@($entry)
 }
 $schema=Get-Content -LiteralPath (Join-Path $source 'UpdateSchema.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 $schema.Files[0].Defaults | Add-Member -NotePropertyName Settings -NotePropertyValue ([pscustomobject]@{Enabled=$true;Count=9;Name='default';Note='default';NewField=42})
 $schema.Files+=@([pscustomobject]@{Path='data/new-settings.json';CreateIfMissing=$true;Defaults=[pscustomobject]@{Enabled=$true};Collections=[pscustomobject]@{}})
 Write-Json $schema (Join-Path $source 'UpdateSchema.json')
 foreach ($entry in $entries) { $entry.SHA256=(Get-FileHash -LiteralPath (Join-Path $source $entry.Path)).Hash }
 Write-Json ([pscustomobject]@{Profiles=@([pscustomobject]@{Name='Publisher secret profile'})}) (Join-Path $source 'data\profiles.json')
 $entries+=@([pscustomobject]@{Path='data\profiles.json';SHA256=(Get-FileHash -LiteralPath (Join-Path $source 'data\profiles.json')).Hash})
 $packageVersion=(Get-Content -LiteralPath (Join-Path $source 'src\ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version
 Write-Json ([pscustomobject]@{Version=$packageVersion;Files=$entries}) (Join-Path $source 'manifest.json')
 New-OldInstallation $target
 $obsoleteState=Get-Content -LiteralPath (Join-Path $target 'data\profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 foreach ($name in $schema.Files[0].RemoveProperties) { $obsoleteState | Add-Member $name 42 -Force }
 foreach ($name in $schema.Files[0].Collections.Profiles.RemoveProperties) { $obsoleteState.Profiles[0] | Add-Member $name 42 -Force }
 foreach ($property in @('Scope2Standing','Scope2Crouching','SideStanding','SideCrouching')) {
  $obsoleteState.Profiles[0] | Add-Member -NotePropertyName $property -NotePropertyValue @([pscustomobject]@{Speed=121;Angle=180;DurationMs=17}) -Force
 }
 Write-Json $obsoleteState (Join-Path $target 'data\profiles.json')
 Copy-Item -LiteralPath (Join-Path $target 'data\profiles.json') -Destination (Join-Path $target 'data\profiles.json.before-table.bak')
 Copy-Item -LiteralPath (Join-Path $target 'data\calibrations.json') -Destination (Join-Path $target 'data\calibrations.json.bak')
 $oldBackups=@(
  (Join-Path $target 'UpdateBackups\20260401-110000-a0123456'),
  (Join-Path $target 'UpdateBackups\20260402-110000-b0123456')
 )
 foreach ($oldBackup in $oldBackups) {
  $null=[IO.Directory]::CreateDirectory((Join-Path $oldBackup 'data'))
  Set-Content -LiteralPath (Join-Path $oldBackup 'data\old.txt') -Value 'obsolete backup'
 }
 $unrelated=Join-Path $target 'UpdateBackups\notes.txt'
 Set-Content -LiteralPath $unrelated -Value 'keep this file'
 $beforeExe=(Get-FileHash -LiteralPath (Join-Path $target 'GameManager.exe')).Hash
 Assert ((Run-Updater $source $target -Check) -eq 0) 'standalone EXE can validate an update without UI'
 Assert ((Get-FileHash -LiteralPath (Join-Path $target 'GameManager.exe')).Hash -eq $beforeExe -and (@(Get-ChildItem -LiteralPath (Join-Path $target 'UpdateBackups') -Directory).Count -eq 2)) 'check mode leaves installation and previous backups unchanged'
 Assert (Test-Path -LiteralPath (Join-Path $target 'data\icons\nested\unused.png')) 'check mode does not delete old icon tree'
 Assert ((Run-Updater $source $target) -eq 0) 'standalone updater applies real release payload'
 Assert ((Get-Content -LiteralPath (Join-Path $target 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version -eq $packageVersion -and (Get-Content -LiteralPath (Join-Path $target 'src\ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).Version -eq $packageVersion) 'installed manifest and changelog upgraded to package version'
 Assert ((Get-FileHash -LiteralPath (Join-Path $target 'GameManager.exe')).Hash -eq (Get-FileHash -LiteralPath (Join-Path $source 'GameManager.exe')).Hash) 'program executable upgraded'
 $state=Get-Content -LiteralPath (Join-Path $target 'data\profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert (!(Test-Path -LiteralPath (Join-Path $target 'data\icons')) -and $state.Games[0].Icon -eq '' -and $state.Games[0].ProcessPath -eq '') 'update deletes global icon folder with all content and clears old icon references; missing process stays unassigned'
 foreach ($name in $schema.Files[0].RemoveProperties) { Assert (!$state.PSObject.Properties[$name]) 'retired root setting removed' }
 foreach ($name in $schema.Files[0].Collections.Profiles.RemoveProperties) { Assert (!$state.Profiles[0].PSObject.Properties[$name]) 'retired weapon setting removed' }
 foreach ($relative in $schema.RetiredFiles) { Assert (!(Test-Path -LiteralPath (Join-Path $target $relative))) 'retired program file removed' }
 Assert ($state.Profiles[0].Randomization.Speed -eq 0.1 -and $state.Profiles[0].Randomization.Angle -eq 0.1 -and $state.Profiles[0].Randomization.DurationMs -eq 10) 'shared defaults added to existing profiles'
 Assert ($state.Profiles.Count -eq 1 -and $state.Profiles[0].Name -eq 'Private weapon' -and $state.Profiles[0].FireRateRpm -eq 900) 'private profiles and RPM preserved; publisher profiles ignored'
 Assert (!$state.Games[0].PSObject.Properties['ShowWeaponCard'] -and $state.Profiles[0].Attachments[0] -eq 'personal-attachment') 'existing false values, arrays and recoil curves never overwritten'
 Assert ($state.Games[0].UseRecoil -eq $true -and !$state.PSObject.Properties['Analog'] -and !$state.PSObject.Properties['ControllerHiding']) 'updater keeps compatible recoil default without removed controller settings'
 Assert ($state.AnalogMovement.Enabled -eq $false -and !$state.AnalogMovement.PSObject.Properties['ToleranceDegrees'] -and $state.AnalogMovement.SneakMaxPercent -eq 50) 'new analog settings default to disabled without an angle override'
 Assert ($state.Games[0].UseSecondScope -eq $false -and $state.Games[0].ResetScopeOnRightRelease -eq $false -and $state.Games[0].UseSideScope -eq $false -and $state.Profiles[0].Scope2Standing.Count -eq 0 -and $state.Profiles[0].SideCrouching.Count -eq 0) 'new scope settings and empty curves are added to existing profiles'
 Assert ($state.Settings.Enabled -eq $false -and $state.Settings.Count -eq 0 -and $state.Settings.Name -eq '' -and $null -eq $state.Settings.Note -and $state.Settings.Unknown -eq 'keep' -and $state.Settings.NewField -eq 42) 'recursive defaults preserve false, zero, empty, null and unknown fields'
 Assert ($state.GlobalMappings[0].Input -eq 'F10' -and $state.GlobalMappings[0].Output -eq 'MouseX1' -and $state.GlobalMappings[0].HoldEnabled -and $state.GlobalMappingHoldMs -eq 650) 'updater preserves existing global mappings and independent timing'
 Assert ($null -ne $state.Profiles[0].PSObject.Properties['WeaponImage'] -and $state.Games[0].Mappings.Count -eq 2) 'missing fields added while existing game mappings preserved'
 Assert ($null -ne $state.PSObject.Properties['AutoclickerKey'] -and $state.AutoclickerKey -ceq '') 'old installs get an unassigned autoclicker hotkey'
 Assert ($state.Games[0].HipFovInfo -ceq '' -and $state.Games[0].AdsFovInfo -ceq '') 'old profiles get blank FOV fields'
 Assert ($state.Games[0].LastActiveWeaponId -ceq '') 'updater adds a missing per-game weapon preference'
 Assert ($state.WeaponOverlayEnabled -eq $true -and $state.WeaponOverlayPosition.X -eq 1.0 -and $state.WeaponOverlayPosition.Y -eq 0.0 -and $state.WeaponOverlayTransparency -eq 27.06) 'updater initializes missing overlay settings'
 Assert ($state.RecoilOverlayEnabled -eq $false -and $state.RecoilOverlayPosition.X -eq 1.0 -and $state.RecoilOverlayPosition.Y -eq 1.0) 'updater adds independent, opt-in recoil overlay defaults'
 Assert ($state.Games[0].MappingHoldMs -eq 550 -and $state.Games[0].Mappings[0].HoldEnabled -and !$state.Games[0].Mappings[1].HoldEnabled -and !$state.Games[0].Mappings[1].Enabled -and !$state.Games[0].PSObject.Properties['MappingHoldEnabled']) 'updater migrates old global timing to rows without overwriting individual choices'
 Assert ((Get-Content -LiteralPath (Join-Path $target 'data\My Game\weapons\custom.png') -Raw).Trim() -eq 'my custom image' -and (Get-Content -LiteralPath (Join-Path $target 'data\custom-settings.txt') -Raw).Trim() -eq 'private arbitrary settings') 'custom files and images preserved'
 Assert ((Get-Content -LiteralPath (Join-Path $target 'data\new-settings.json') -Raw | ConvertFrom-Json).Enabled) 'explicit neutral template can add a new configuration file'
 Assert ($state.Version -eq 5 -and !$state.Games[0].PSObject.Properties['CalibrationId'] -and !$state.Profiles[0].PSObject.Properties['CalibrationId']) 'old calibration references are removed'
 foreach ($property in @('Standing','Crouching','Scope2Standing','Scope2Crouching','SideStanding','SideCrouching')) {
  Assert ($state.Profiles[0].$property -is [array] -and !$state.Profiles[0].$property.Count) "old $property points are cleared"
 }
 Assert (!(Test-Path -LiteralPath (Join-Path $target 'data\calibrations.json'))) 'calibration file is deleted'
 Assert (!(Test-Path -LiteralPath (Join-Path $target 'data\calibrations.json.bak')) -and !(Test-Path -LiteralPath (Join-Path $target 'data\profiles.json.before-table.bak'))) 'old calibration and profile sidecar backups are deleted'
 $backups=@(Get-ChildItem -LiteralPath (Join-Path $target 'UpdateBackups') -Directory)
 Assert ($backups.Count -eq 0) 'transition removes backups containing legacy calibration and curves after success'
 Assert (!(Test-Path -LiteralPath $oldBackups[0]) -and !(Test-Path -LiteralPath $oldBackups[1])) 'successful update removes both older backups'
 Assert (Test-Path -LiteralPath $unrelated -PathType Leaf) 'backup cleanup preserves unrelated files'
 $state.Profiles[0].Standing=@([pscustomobject]@{Speed=500;Angle=180;DurationMs=200})
 Write-Json $state (Join-Path $target 'data\profiles.json')
 $firstHash=(Get-FileHash -LiteralPath (Join-Path $target 'data\profiles.json')).Hash
 Assert ((Run-Updater $source $target) -eq 0 -and (Get-FileHash -LiteralPath (Join-Path $target 'data\profiles.json')).Hash -eq $firstHash) 'repeated update leaves fully migrated config byte-for-byte unchanged'
 Assert (@(Get-ChildItem -LiteralPath (Join-Path $target 'UpdateBackups') -Directory).Count -eq 1) 'later updates create their regular backup'
 $legacyTarget=Join-Path $root 'Legacy ranges'; New-OldInstallation $legacyTarget
 $legacyState=Get-Content -LiteralPath (Join-Path $legacyTarget 'data\profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 $legacyState.Games[0] | Add-Member UseRecoil $false
 $legacyState | Add-Member WeaponOverlayTransparency 81.25
 $legacyState | Add-Member RecoilOverlayEnabled $true
 $legacyState | Add-Member RecoilOverlayPosition ([pscustomobject]@{X=0.25;Y=0.75})
 $legacyState | Add-Member Crosshair ([pscustomobject]@{Enabled=$true;Shape='Dot';Size=10;Stroke=4;Color='#00FFFF';OffsetX=-12;OffsetY=7;HideKey='MouseX1';HideMode='Toggle'})
 $legacyState.Games[0] | Add-Member ProcessPath 'C:\Games\Personal\game.exe'
 $legacyState | Add-Member Analog ([pscustomobject]@{Enabled=$true;Controller=2;ToleranceDegrees=18;SneakKey='Ctrl'})
 $legacyState | Add-Member AnalogMovement ([pscustomobject]@{Enabled=$false;ControllerSlot=2;ToleranceDegrees=18;SneakKeys=@('Ctrl');SneakMaxPercent=63})
 $legacyState | Add-Member ControllerHiding ([pscustomobject]@{SelectedDevice='my-controller';OwnedPaths=@('HID\PERSONAL')})
 $legacyState.Profiles[0] | Add-Member Randomization ([pscustomobject]@{Standing=[pscustomobject]@{Speed=2;Angle=0;DurationMs=20};Crouching=[pscustomobject]@{Speed=3;Angle=0;DurationMs=30}})
 Write-Json $legacyState (Join-Path $legacyTarget 'data\profiles.json')
 Assert ((Run-Updater $source $legacyTarget) -eq 0) 'updater migrates existing stance ranges'
 $legacyState=Get-Content -LiteralPath (Join-Path $legacyTarget 'data\profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert (!$legacyState.Games[0].UseRecoil -and !$legacyState.PSObject.Properties['Analog'] -and !$legacyState.PSObject.Properties['ControllerHiding']) 'updater removes obsolete controller settings while preserving disabled game recoil'
 Assert ($legacyState.Games[0].ProcessPath -eq 'C:\Games\Personal\game.exe') 'updater preserves a personal process association'
 Assert ($legacyState.WeaponOverlayTransparency -eq 81.25) 'updater preserves a saved personal overlay transparency'
 Assert ($legacyState.RecoilOverlayEnabled -and $legacyState.RecoilOverlayPosition.X -eq 0.25 -and $legacyState.RecoilOverlayPosition.Y -eq 0.75) 'updater preserves a saved recoil overlay position and activation'
 Assert ($legacyState.Profiles[0].Randomization.Speed -eq 0.1 -and $legacyState.Profiles[0].Randomization.Angle -eq 0.1 -and $legacyState.Profiles[0].Randomization.DurationMs -eq 10 -and !$legacyState.Profiles[0].Randomization.PSObject.Properties['Standing']) 'old randomization values with angular units are reset on update'
 $crosshairStart=Start-Process -FilePath (Join-Path $legacyTarget 'GameManager.exe') -ArgumentList '--check' -WorkingDirectory $legacyTarget -WindowStyle Hidden -PassThru
 if(!$crosshairStart.WaitForExit(20000)){$crosshairStart.Kill();throw 'Crosshair migration startup timed out.'}
 Assert ($crosshairStart.ExitCode -eq 0) 'updated test-build settings load successfully'
 $crosshairState=Get-Content -LiteralPath (Join-Path $legacyTarget 'data\profiles.json') -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($crosshairState.Games[0].ShowCrosshair -and !$crosshairState.Games[0].UseRecoil -and !$crosshairState.Crosshair.PSObject.Properties['Enabled']) 'legacy global enable migrates to active game independently of disabled recoil'
 Assert (!$crosshairState.AnalogMovement.PSObject.Properties['ToleranceDegrees'] -and $crosshairState.AnalogMovement.ControllerSlot -eq 2 -and $crosshairState.AnalogMovement.SneakMaxPercent -eq 63 -and 'Ctrl' -in $crosshairState.AnalogMovement.SneakKeys) 'the updated app retires only the old angle setting and preserves personal analog settings'
 Assert ($crosshairState.Crosshair.Shape -eq 'Dot' -and $crosshairState.Crosshair.Color -eq '#00FFFF' -and $crosshairState.Crosshair.OffsetX -eq -12 -and $crosshairState.Crosshair.HideKey -eq 'MouseX1' -and $crosshairState.Crosshair.HideMode -eq 'Toggle') 'updater preserves personal crosshair style, offset and hotkey'
 Assert (!(Get-ChildItem -LiteralPath $target -Directory -Filter '.update-stage-*')) 'staging cleaned after success'
 $installed=Get-Content -LiteralPath (Join-Path $target 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 foreach ($file in $installed.Files) { Assert ((Get-FileHash -LiteralPath (Join-Path $target $file.Path)).Hash -eq $file.SHA256) 'installed manifest reflects preserved user data and updated program files' }
 . (Join-Path $repo 'src\Update.ps1') -Source $source -Target $target -LibraryOnly
 $ui=New-UpdaterWindow $source
 try {
  $ui.FindName('TargetFolder').Text=$target; $ui.FindName('Apply').IsEnabled=$true
  if ($PreviewDirectory) {
   [IO.Directory]::CreateDirectory($PreviewDirectory) | Out-Null
   $ui.Content.Background=$ui.Background; $ui.Content.Measure([Windows.Size]::new(680,420)); $ui.Content.Arrange([Windows.Rect]::new(0,0,680,420)); $ui.Content.UpdateLayout()
   $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(680,420,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($ui.Content)
   $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
   $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'updater.png')); try { $encoder.Save($stream) } finally { $stream.Dispose() }
  }
  $lockedOldBackupFile=Join-Path $target 'UpdateBackups\20260401-110000-a0123456\locked.txt'
  $null=[IO.Directory]::CreateDirectory((Split-Path -Parent $lockedOldBackupFile))
  Set-Content -LiteralPath $lockedOldBackupFile -Value 'locked old backup'
  $heldBackup=[IO.File]::Open($lockedOldBackupFile,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
  try {
   $ui.FindName('Apply').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  } finally { $heldBackup.Dispose() }
  Assert ($ui.FindName('Result').Text -like 'Update erfolgreich*konnten nicht gelöscht werden*') 'locked old backup is reported without turning a successful install into a failure'
  Assert ($ui.FindName('Result').Text -like 'Update erfolgreich*') ('updater UI button completes same safe workflow: '+$ui.FindName('Result').Text)
 } finally { $ui.Close() }
 $broken=Join-Path $root 'Broken config'; New-OldInstallation $broken
 'not json' | Set-Content -LiteralPath (Join-Path $broken 'data\profiles.json')
 $brokenHash=(Get-FileHash -LiteralPath (Join-Path $broken 'GameManager.exe')).Hash
 Assert ((Run-Updater $source $broken) -ne 0 -and (Get-FileHash -LiteralPath (Join-Path $broken 'GameManager.exe')).Hash -eq $brokenHash) 'malformed configuration aborts before replacing binaries'
 $lockedTarget=Join-Path $root 'Locked installation'; New-OldInstallation $lockedTarget
 $lockedHistory=Join-Path $lockedTarget 'UpdateBackups\20260401-110000-a0123456'
 $null=[IO.Directory]::CreateDirectory($lockedHistory)
 Set-Content -LiteralPath (Join-Path $lockedHistory 'history.txt') -Value 'keep on rollback'
 $lockedExe=(Get-FileHash -LiteralPath (Join-Path $lockedTarget 'GameManager.exe')).Hash
 $lockedConfig=(Get-FileHash -LiteralPath (Join-Path $lockedTarget 'data\profiles.json')).Hash
 $hold=[IO.File]::Open((Join-Path $lockedTarget 'src\Recoil.ps1'),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try { $exit=Run-Updater $source $lockedTarget } finally { $hold.Dispose() }
 Assert ($exit -ne 0 -and (Get-FileHash -LiteralPath (Join-Path $lockedTarget 'GameManager.exe')).Hash -eq $lockedExe -and (Get-FileHash -LiteralPath (Join-Path $lockedTarget 'data\profiles.json')).Hash -eq $lockedConfig) 'mid-update file lock rolls already replaced files back without data loss'
 Assert (Test-Path -LiteralPath (Join-Path $lockedTarget 'data\icons\nested\unused.png')) 'failed update preserves old icons together with original configuration'
 Assert (Test-Path -LiteralPath (Join-Path $lockedHistory 'history.txt')) 'failed update preserves previous backups'
 Assert (Test-Path -LiteralPath (Join-Path $lockedTarget 'data\calibrations.json')) 'failed update preserves legacy calibration'
 Assert (!(Get-ChildItem -LiteralPath $lockedTarget -Directory -Filter '.update-stage-*')) 'staging cleaned after rollback'
 $rollbackReset=Join-Path $root 'Locked manifest after recoil reset'; New-OldInstallation $rollbackReset
 $rollbackProfiles=Join-Path $rollbackReset 'data\profiles.json'
 $rollbackHash=(Get-FileHash -LiteralPath $rollbackProfiles).Hash
 $rollbackManifest=Join-Path $rollbackReset 'manifest.json'
 Set-Content -LiteralPath $rollbackManifest -Value '{"Version":"1.7.12"}'
 $hold=[IO.File]::Open($rollbackManifest,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try { $exit=Run-Updater $source $rollbackReset } finally { $hold.Dispose() }
 Assert ($exit -ne 0 -and (Get-FileHash -LiteralPath $rollbackProfiles).Hash -eq $rollbackHash -and (Test-Path -LiteralPath (Join-Path $rollbackReset 'data\calibrations.json'))) 'failure after deletion restores old points and calibration'
 $lockedData=Join-Path $root 'Locked configuration'; New-OldInstallation $lockedData
 $hold=[IO.File]::Open((Join-Path $lockedData 'data\profiles.json'),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try { $exit=Run-Updater $source $lockedData } finally { $hold.Dispose() }
 Assert ($exit -ne 0) 'configuration lock aborts after program changes'
 foreach ($relative in $schema.RetiredFiles) { Assert ((Get-Content -LiteralPath (Join-Path $lockedData $relative) -Raw).Trim() -eq 'obsolete program') 'rollback restores retired files deleted earlier in failed update' }
 $interrupted=Join-Path $root 'Interrupted save';New-OldInstallation $interrupted
 $calibrationPath=Join-Path $interrupted 'data\calibrations.json'
 [IO.File]::Move($calibrationPath,$calibrationPath+'.tmp')
 $interruptedProfiles=Join-Path $interrupted 'data\profiles.json'
 [IO.File]::Move($interruptedProfiles,$interruptedProfiles+'.tmp')
 Assert ((Run-Updater $source $interrupted) -eq 0) 'update succeeds with missing calibration main file and existing temporary data'
 $recoveredStart=Start-Process -FilePath (Join-Path $interrupted 'GameManager.exe') -ArgumentList '--check' -WorkingDirectory $interrupted -WindowStyle Hidden -PassThru
 if(!$recoveredStart.WaitForExit(20000)){$recoveredStart.Kill();throw 'Recovery startup timed out.'}
 Assert ($recoveredStart.ExitCode -eq 0 -and !(Test-Path -LiteralPath $calibrationPath) -and !(Test-Path -LiteralPath ($calibrationPath+'.tmp'))) 'updated application starts without old calibration main or recovery files'
 $corrupt=Join-Path $root 'Corrupt payload target'; New-OldInstallation $corrupt
 $corruptHash=(Get-FileHash -LiteralPath (Join-Path $corrupt 'GameManager.exe')).Hash
 'corrupt payload' | Add-Content -LiteralPath (Join-Path $source 'src\App.ps1')
 Assert ((Run-Updater $source $corrupt) -ne 0 -and (Get-FileHash -LiteralPath (Join-Path $corrupt 'GameManager.exe')).Hash -eq $corruptHash) 'source checksum mismatch rejects update before changes'
 Write-Output "PASS: $assertions updater assertions (standalone EXE, preservation, defaults, backup, idempotency, validation and rollback)."
} finally {
 $absolute=[IO.Path]::GetFullPath($root)
 if ($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $absolute -Leaf) -like 'GameManager.UpdateTests-*') { Remove-Item -LiteralPath $absolute -Recurse -Force }
}
