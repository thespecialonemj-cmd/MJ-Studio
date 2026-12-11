param([string]$PreviewDirectory = '')
$ErrorActionPreference='Stop'
$repoRoot=Split-Path $PSScriptRoot -Parent
$testRoot=Join-Path ([IO.Path]::GetTempPath()) ('RecoilStudio.Tests-'+[guid]::NewGuid())
$assertions=0
function Assert($condition,[string]$message) { if (!$condition) { throw "FAILED: $message" }; $script:assertions++ }
function Assert-Throws([scriptblock]$action,[string]$message) { $thrown=$false; try { & $action } catch { $thrown=$true }; Assert $thrown $message }
function Click($button) { $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) }
function Click-Toggle($button) {
 $onClick=[Windows.Controls.Primitives.ToggleButton].GetMethod('OnClick',[Reflection.BindingFlags]'Instance,NonPublic')
 $null=$onClick.Invoke($button,@())
}
function Select-MappingKey($combo,[string]$key) { $combo.SelectedItem=@($combo.Items | Where-Object Key -eq $key)[0] }
function Invoke-GameProfileMenu([string]$id,[string]$action='Delete',[switch]$OpenOnly) {
 $item=@($GameList.Items | Where-Object Tag -eq $id)[0]
 Assert ($item.ContextMenu -eq $script:gameProfileMenu) 'game list item exposes its context menu'
 $script:gameProfileMenu.PlacementTarget=$item
 $script:gameProfileMenu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
 $script:gameProfileMenu.PlacementTarget=$null
 if (!$OpenOnly) {
  $entry=@($script:gameProfileMenu.Items | Where-Object Tag -eq $action)[0]
  $entry.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
 }
}
function Find-Visual($node,[type]$type) {
 if ($node -is $type) { $node }
 for ($i=0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($node); $i++) { Find-Visual ([Windows.Media.VisualTreeHelper]::GetChild($node,$i)) $type }
}
try {
 [IO.Directory]::CreateDirectory((Join-Path $testRoot 'src')) | Out-Null
 [IO.Directory]::CreateDirectory((Join-Path $testRoot 'data')) | Out-Null
 Copy-Item -Path (Join-Path $repoRoot 'src\*') -Destination (Join-Path $testRoot 'src')
 Copy-Item -LiteralPath (Join-Path $repoRoot 'UpdateSchema.json') -Destination $testRoot
 [IO.Directory]::CreateDirectory((Join-Path $testRoot 'data\Wardogs')) | Out-Null
 Copy-Item -LiteralPath (Join-Path $repoRoot 'data\Wardogs\weapons') -Destination (Join-Path $testRoot 'data\Wardogs') -Recurse
 Copy-Item -LiteralPath (Join-Path $repoRoot 'data\Wardogs\attachments') -Destination (Join-Path $testRoot 'data') -Recurse
 $app=Get-Content -LiteralPath (Join-Path $repoRoot 'src\App.ps1') -Raw -Encoding UTF8
 $app.Replace('$null=$window.ShowDialog()','$script:timer.Stop()') | Set-Content -LiteralPath (Join-Path $testRoot 'src\App.ps1') -Encoding UTF8
 # The fixture's main window stays invisible, so modal editors have no owner.
 $editorPath=Join-Path $testRoot 'src\GameEditor.ps1'
 (Get-Content $editorPath -Raw -Encoding UTF8).Replace('$dialog.Owner=$window','$dialog.ShowInTaskbar=$false') | Set-Content $editorPath -Encoding UTF8
 $rows=@([pscustomobject]@{Speed=10;Angle=180;DurationMs=100})
 $fixture=[pscustomobject]@{Version=3;StandingKeys=@('Space');CrouchingKeys=@('C');ActiveId='one';Profiles=@(
  [pscustomobject]@{Id='one';Name='M4';CalibrationId='shared';Standing=$rows;Crouching=$rows},
  [pscustomobject]@{Id='two';Name='AK';CalibrationId='shared';Standing=$rows;Crouching=$rows})}
 $fixture | Add-Member RecoilOverlayToggleKey 'F11'
 $fixture | Add-Member Analog ([pscustomobject]@{Enabled=$true;Controller=0;ToleranceDegrees=22;SneakKey='Ctrl'})
 $fixture | Add-Member AnalogMovement ([pscustomobject]@{Enabled=$false;ControllerSlot=0;ToleranceDegrees=15;SneakKeys=@()})
 $fixture | Add-Member ControllerHiding ([pscustomobject]@{SelectedDevice='old-device';OwnedPaths=@()})
 $fixture | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $testRoot 'data\profiles.json') -Encoding UTF8
 [pscustomobject]@{Version=1;Calibrations=@([pscustomobject]@{Id='shared';Name='Wardogs';Dpi=800;Horizontal=$null;Vertical=$null})} | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $testRoot 'data\calibrations.json') -Encoding UTF8
 [IO.File]::Move((Join-Path $testRoot 'data\calibrations.json'),(Join-Path $testRoot 'data\calibrations.json.tmp'))
 . (Join-Path $testRoot 'src\App.ps1')
 $originalProcessGate=(Get-Item Function:Test-GameProcessForeground).ScriptBlock
 $script:testGameForeground=$true
 function Test-GameProcessForeground {return $script:testGameForeground}
 # RawInput.Tests owns native registration. This fixture supplies measured deltas.
 function Start-CalibrationInput {return $true}
 & {
  $game=Current-Game
  $savedRecoil=$game.UseRecoil
  $savedOverlay=$state.WeaponOverlayEnabled
  $savedRecoilOverlay=$state.RecoilOverlayEnabled
  $originalStatus=$Status.Text
  $called=[Collections.Generic.List[string]]::new()
  function Update-Recoil { $called.Add('recoil') }
  function Update-WeaponOverlay { $called.Add('mini overlay') }
  function Update-RecoilOverlay { $called.Add('recoil overlay') }
  function Update-CrosshairOverlay { $called.Add('crosshair') }
  function Update-StanceHotkeys { $called.Add('stance') }
  function Update-ScopeHotkey { $called.Add('scope') }
  function Update-AnalogMovement { $called.Add('analog') }
  function Update-Autoclicker { $called.Add('autoclicker') }
  function Update-MappingContext { $called.Add('mappings') }
  try {
   $game.UseRecoil=$false
   [MouseNative]::TrackButton(122,$true)
   Invoke-GameManagerTick
   Assert ($called.Count -eq 0 -and $Status.Text -eq $originalStatus) 'disabled features are skipped at the runtime dispatcher even with an input event'
   [MouseNative]::TrackButton(122,$false)
   $game.UseRecoil=$true
   $state.WeaponOverlayEnabled=$false
   [MouseNative]::TrackButton(122,$true)
   Invoke-GameManagerTick
   Assert (($called -join ',') -eq 'stance,recoil,recoil overlay') 'active recoil and stance run, and the assigned hotkey still reaches the disabled overlay'
  } finally {
   [MouseNative]::TrackButton(122,$false)
   $RecoilOverlayEnabled.IsChecked=$savedRecoilOverlay
   $game.UseRecoil=$savedRecoil
   $state.WeaponOverlayEnabled=$savedOverlay
  }
 }
 Assert (![RecoilStudio.GameProcess]::PathsMatch('','C:\Games\game.exe')) 'unconfigured process cannot enable output'
 Assert ([RecoilStudio.GameProcess]::PathsMatch('C:\Games\GAME.exe','c:\games\game.exe') -and ![RecoilStudio.GameProcess]::PathsMatch('C:\Games\game.exe','C:\Other\game.exe')) 'process matching uses full case-insensitive executable path rather than just file name'
 Assert ($state.RecoilOverlayToggleKey -eq 'F11' -and $RecoilOverlayToggleKeyLabel.Text -eq 'F11') 'existing overlay binding is shown in its new location'
 & {
  $cases=@(
   @{Setting='MouseOutputToggleKey'; Key='F2'; Code=113; CheckBox=$RecoilEnabled}
   @{Setting='StanceHotkeysToggleKey'; Key='F3'; Code=114; CheckBox=$HotkeysEnabled}
   @{Setting='WeaponOverlayToggleKey'; Key='MouseX2'; Code=6; CheckBox=$WeaponOverlayEnabled}
   @{Setting='RecoilOverlayToggleKey'; Key='F11'; Code=122; CheckBox=$RecoilOverlayEnabled}
  )
  function Update-Recoil {}
  function Update-WeaponOverlay {}
  function Update-RecoilOverlay {}
  foreach ($case in $cases) {
   $before=$case.CheckBox.IsChecked
   $code=$case.Code
   Set-GlobalToggleHotkey $case.Setting $case.Key
   try {
    [MouseNative]::TrackButton($code,$true)
    Invoke-GameManagerTick
    Assert ($case.CheckBox.IsChecked -ne $before) ($case.Setting+' toggles the existing checkbox')
    [MouseNative]::TrackButton($code,$true)
    Invoke-GameManagerTick
    Assert ($case.CheckBox.IsChecked -ne $before) ($case.Setting+' does not retrigger while held')
    [MouseNative]::TrackButton($code,$false)
    [MouseNative]::TrackButton($code,$true)
    Invoke-GameManagerTick
    Assert ($case.CheckBox.IsChecked -eq $before) ($case.Setting+' toggles back on the next press')
   } finally { [MouseNative]::TrackButton($code,$false); $case.CheckBox.IsChecked=$before }
  }
  Assert ($RecoilStatus.Text -like 'Bereit*' -and $state.WeaponOverlayEnabled -and !$state.RecoilOverlayEnabled) 'toggle hotkeys use the normal checkbox handlers'
  Assert-Throws { Set-GlobalToggleHotkey 'MouseOutputToggleKey' 'F8' } 'reserved calibration key cannot be assigned'
  Click $RemoveMouseOutputToggleKey
  Assert (!$state.MouseOutputToggleKey -and !$RemoveMouseOutputToggleKey.IsEnabled) 'removing a hotkey clears the persisted assignment and updates the row'
  Click $RemoveRecoilOverlayToggleKey
  Assert ($state.RecoilOverlayToggleKey -eq '' -and !$RemoveRecoilOverlayToggleKey.IsEnabled) 'the moved recoil overlay hotkey can be removed'
  Set-GlobalToggleHotkey 'RecoilOverlayToggleKey' 'F11'
 }
 Assert ($WeaponOverlayEnabled.IsChecked -and $state.WeaponOverlayEnabled) 'test build enables weapon overlay by default'
 Assert ($state.WeaponOverlayPosition.X -eq 1.0 -and $state.WeaponOverlayPosition.Y -eq 0.0) 'existing configuration defaults to the top right'
 $positionEditor=New-OverlayPositionDialog
 try {
  $draft=$positionEditor.Tag

  $startLeft=[Windows.Controls.Canvas]::GetLeft($draft.Marker)
  $delta=[Windows.Controls.Primitives.DragDeltaEventArgs]::new(-$draft.TravelX/2,$draft.TravelY/3)
  $delta.RoutedEvent=[Windows.Controls.Primitives.Thumb]::DragDeltaEvent
  $draft.Marker.RaiseEvent($delta)
  Assert ([Math]::Abs($draft.X-0.5) -lt 0.001 -and [Math]::Abs($draft.Y-(1.0/3.0)) -lt 0.001 -and [Windows.Controls.Canvas]::GetLeft($draft.Marker) -lt $startLeft) 'dragging supports fractional positions anywhere inside the preview'
  Assert ($state.WeaponOverlayPosition.X -eq 1.0 -and $state.WeaponOverlayPosition.Y -eq 0.0) 'preview movement stays independent until save'
  Click ($positionEditor.FindName('ResetOverlayPosition'))
  Assert ($draft.X -eq 1.0 -and $draft.Y -eq 0.0) 'position dialog can reset to the top right'
  Move-OverlayPositionPreview $draft -100 999
  Assert ($draft.X -eq 0.0 -and $draft.Y -eq 1.0) 'dragging past an edge clamps the overlay to the preview'
  Assert ($draft.Horizontal.Text -eq '0' -and $draft.Vertical.Text -eq '100') 'moving the preview updates the numeric fields'
  $draft.Horizontal.Text='24,5'; $draft.Vertical.Text='61.25'
  Assert ([Math]::Abs($draft.X-0.245) -lt 0.00001 -and [Math]::Abs($draft.Y-0.6125) -lt 0.00001 -and $draft.Save.IsEnabled) 'decimal positions move the preview with either decimal separator'
  $draft.Horizontal.Text='101'
  Assert (!$draft.Save.IsEnabled -and $draft.Error.Text -and [Math]::Abs($draft.X-0.245) -lt 0.00001) 'out-of-range positions cannot be saved and preserve the last valid preview'
  $draft.Horizontal.Text='24,5'
  $draft.TransparencyInput.Text='75,5'
  Assert ($draft.Save.IsEnabled -and [Math]::Abs($draft.Marker.Background.Opacity-0.245) -lt 0.00001) 'transparency updates only the preview background'
  $draft.TransparencyInput.Text='101'
  Move-OverlayPositionPreview $draft 100 100
  Assert (!$draft.Save.IsEnabled) 'invalid transparency remains blocked even after dragging'
  $draft.TransparencyInput.Text='100'
  Assert ($draft.Save.IsEnabled -and $draft.Marker.Background.Opacity -eq 0.0) 'fully transparent background is supported'
  Assert ([Math]::Abs($state.WeaponOverlayTransparency-27.06) -lt 0.00001) 'preview does not save transparency automatically'
 } finally { $positionEditor.Close() }
 Assert (!$RecoilOverlayEnabled.IsChecked -and !$positionEditor.FindName('OverlayShowRecoilSpeed')) 'live recoil is opt-in and separate from the mini overlay'
 $recoilEditor=New-OverlayPositionDialog -Recoil
 Assert (!$recoilEditor.FindName('RecoilOverlayCapture')) 'recoil overlay position dialog no longer contains the hotkey recorder'
 try {
  $draft=$recoilEditor.Tag
  Move-OverlayPositionPreview $draft 100 100
  Assert ($draft.X -gt 0 -and $draft.X -lt 1 -and $draft.Y -gt 0 -and $draft.Y -lt 1) 'recoil overlay can be positioned freely'
  Assert ($state.RecoilOverlayPosition.Y -eq 1 -and $state.WeaponOverlayPosition.Y -eq 0) 'moving the recoil preview does not move either saved overlay'
  Click ($recoilEditor.FindName('ResetOverlayPosition'))
  Assert ($draft.X -eq 1 -and $draft.Y -eq 1) 'recoil overlay can reset to its own default'
 } finally { $recoilEditor.Close() }
 Update-WeaponOverlay $false ([IntPtr]::Zero) 0
 Assert (!$script:weaponOverlay) 'overlay is not created while the game is unfocused'
 $overlayFixture=[Windows.Window]::new()
 $overlayFixture.ShowActivated=$false
 $overlayFixture.ShowInTaskbar=$false
 $overlayFixture.WindowStartupLocation='Manual'
 $overlayFixture.Left=90
 $overlayFixture.Top=90
 $overlayFixture.Width=400
 $overlayFixture.Height=260
 try {
  $fixtureHandle=[Windows.Interop.WindowInteropHelper]::new($overlayFixture).EnsureHandle()
  Update-WeaponOverlay $true $fixtureHandle 10
  Assert ($script:weaponOverlay.Window.IsVisible -and !$script:weaponOverlay.Window.IsActive -and $script:weaponOverlay.Window.AllowsTransparency) 'overlay opens as a transparent non-activating window'
  Assert ($script:weaponOverlay.Weapon.Text -eq $ProfileTitle.Text -and $script:weaponOverlay.Stance.Text -eq 'Stehen') 'overlay shows the active profile and standing stance'
  $scopeGame=Current-Game
  $scopeGame | Add-Member UseSecondScope $true -Force
  $scopeGame | Add-Member ScopeSwitchKey 'F6' -Force
  Sync-GameScope $scopeGame
  Update-ScopeHotkey @(117) $false $false
  Assert ((Get-ActiveScope) -eq 1) 'scope shortcut ignores other foreground applications'
  Update-ScopeHotkey @(117) $true $false
  Update-WeaponOverlay $true $fixtureHandle 11
  Assert ((Get-ActiveScope) -eq 2 -and $script:weaponOverlay.Weapon.Text -eq $ProfileTitle.Text -and $script:weaponOverlay.ScopeMark.IsVisible -and $script:weaponOverlay.ScopeMark.Text -eq 'X2') 'scope toggle appends X2 to the live overlay'
  $scopeGame | Add-Member UseSideScope $true -Force
  $scopeGame | Add-Member SideScopeSwitchKey 'F7' -Force
  Sync-GameScope $scopeGame
  Update-ScopeHotkey @(118) $true $false
  Update-WeaponOverlay $true $fixtureHandle 11.1
  Assert ((Get-ActiveScope) -eq 3 -and $script:weaponOverlay.ScopeMark.IsVisible -and $script:weaponOverlay.ScopeMark.Text -eq 'Side' -and (Get-OverlayWeaponName) -eq ($ProfileTitle.Text+' Side')) 'side scope replaces X2 with Side on the live overlay and position preview'
  Update-ScopeHotkey @(117) $true $false
  Assert ((Get-ActiveScope) -eq 3) 'zoom shortcut does not change the active side scope'
  Update-ScopeHotkey @(118) $true $false
  Update-WeaponOverlay $true $fixtureHandle 11.2
  Assert ((Get-ActiveScope) -eq 2 -and $script:weaponOverlay.ScopeMark.Text -eq 'X2') 'leaving side scope restores the previous primary scope and marker'
  Update-ScopeHotkey @(117) $true $false
  Update-WeaponOverlay $true $fixtureHandle 11.5
  Assert ((Get-ActiveScope) -eq 1 -and $script:weaponOverlay.Weapon.Text -eq $ProfileTitle.Text -and $script:weaponOverlay.ScopeMark.Visibility -eq 'Collapsed') 'second press returns to scope 1 and removes X2'
  $release=[MouseNative]::RightButtonReleased
  Update-ScopeHotkey @(117,$release) $true $false
  Assert ((Get-ActiveScope) -eq 2 -and $ActiveScopeStatus.Text -eq 'Im Spiel aktiv: Scope V2') 'missing reset setting preserves Scope V2 on release'
  $scopeGame | Add-Member ResetScopeOnRightRelease $true -Force
  Update-ScopeHotkey @($release) $false $false
  Assert ((Get-ActiveScope) -eq 2) 'release outside the game is ignored'
  Update-ScopeHotkey @(2,1) $true $false
  Assert ((Get-ActiveScope) -eq 2) 'mouse presses do not reset Scope V2'
  Update-ScopeHotkey @(118,$release) $true $false
  Assert ((Get-ActiveScope) -eq 3) 'right release leaves Sidescope active'
  Update-ScopeHotkey @(118) $true $false
  Update-WeaponOverlay $true $fixtureHandle 11.6
  Assert ((Get-ActiveScope) -eq 1 -and $ActiveScopeStatus.Text -eq 'Im Spiel aktiv: Scope' -and $script:weaponOverlay.ScopeMark.Visibility -eq 'Collapsed') 'right release resets V2 underneath Side and clears X2 when leaving Side'
  $null=[MouseNative]::DrainInputEvents()
  [MouseNative]::TrackButton(2,$true)
  [MouseNative]::TrackKeyboardKey(117,$true)
  [MouseNative]::TrackKeyboardKey(117,$false)
  [MouseNative]::TrackButton(2,$false)
  [MouseNative]::TrackButton(2,$false)
  $scopeEvents=[MouseNative]::DrainInputEvents()
  Assert (($scopeEvents -join ',') -eq ('2,117,'+$release)) 'physical release is queued exactly once after the scope hotkey even within one tick'
  Update-ScopeHotkey $scopeEvents $true $false
  Assert ((Get-ActiveScope) -eq 1) 'fast right click still resets V2 when release follows the hotkey'
  Update-ScopeHotkey @($release,117) $true $false
  Assert ((Get-ActiveScope) -eq 1) 'hotkey after releasing aim cannot activate V2'
  Update-ScopeHotkey @(117,2) $true $false
  Assert ((Get-ActiveScope) -eq 1) 'hotkey before the right press cannot activate V2'
  Update-ScopeHotkey @(2,117) $true $false
  Assert ((Get-ActiveScope) -eq 2) 'hotkey after the right press activates V2'
  Update-ScopeHotkey @($release) $true $false
  $scopeGame.ScopeSwitchKey=Get-CapturedKeyName 160
  Assert ($scopeGame.ScopeSwitchKey -eq 'Shift' -and (Get-CapturedKeyName 161) -eq 'Shift') 'both Shift keys can be captured for the scope hotkey'
  Update-ScopeHotkey @(16) $true $false
  Assert ((Get-ActiveScope) -eq 1) 'Shift without aiming cannot activate V2'
  [MouseNative]::TrackButton(2,$true)
  $null=[MouseNative]::DrainInputEvents()
  [MouseNative]::TrackKeyboardKey(161,$true)
  [MouseNative]::TrackKeyboardKey(161,$false)
  Update-ScopeHotkey ([MouseNative]::DrainInputEvents()) $true $false
  Assert ((Get-ActiveScope) -eq 2) 'Shift activates V2 when right mouse was already held'
  [MouseNative]::TrackButton(2,$false)
  Update-ScopeHotkey ([MouseNative]::DrainInputEvents()) $true $false
  Assert ((Get-ActiveScope) -eq 1) 'releasing aim also resets V2 activated with Shift'
  $scopeGame.ScopeSwitchKey='F6'
  $scopeGame.ResetScopeOnRightRelease=$false
  $scopeGame.UseSideScope=$false
  $scopeGame.UseSecondScope=$false
  Sync-GameScope $scopeGame
  $initialLeft=$script:weaponOverlay.Window.Left
  $initialTop=$script:weaponOverlay.Window.Top
  Set-WeaponOverlayPosition ([pscustomobject]@{X=0.0;Y=1.0}) 100
  Update-WeaponOverlay $true $fixtureHandle 12
  Assert ($script:weaponOverlay.Window.Left -lt $initialLeft -and $script:weaponOverlay.Window.Top -gt $initialTop) 'saved bottom-left position moves the actual overlay window'
  $storedPosition=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).WeaponOverlayPosition
  Assert ($storedPosition.X -eq 0.0 -and $storedPosition.Y -eq 1.0) 'overlay position is saved to disk'
  Assert ($script:weaponOverlay.Backdrop.Opacity -eq 0.0 -and $script:weaponOverlay.Weapon.Opacity -eq 1.0) 'live overlay keeps its text visible on a transparent background'
  Assert ((Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).WeaponOverlayTransparency -eq 100) 'the chosen transparency is saved alongside position'
  Set-WeaponOverlayPosition $state.WeaponOverlayPosition 27.06
  Set-WeaponOverlayPosition ([pscustomobject]@{X=1.0;Y=0.0})
  $ActiveStance.Text='Knien'
  Update-WeaponOverlay $true $fixtureHandle 20
  Assert ($script:weaponOverlay.Stance.Text -eq 'Knien') 'overlay immediately updates crouching stance'
  $script:recoilRun=[pscustomobject]@{Foreground=$fixtureHandle;Point=2;Speed=12.34;Start=7.6}
  try {
   Update-RecoilOverlay $true $fixtureHandle 20
   Assert (!$script:recoilOverlay) 'disabled recoil overlay stays hidden'
   $RecoilOverlayEnabled.IsChecked=$true
   Set-RecoilOverlayPosition ([pscustomobject]@{X=0.1;Y=0.9})
   $overlayState=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($overlayState.RecoilOverlayEnabled -and $overlayState.RecoilOverlayPosition.X -eq 0.1 -and $overlayState.WeaponOverlayPosition.X -eq 1) 'recoil overlay keeps independent persisted settings'
   $WeaponOverlayEnabled.IsChecked=$false
   Update-RecoilOverlay $true $fixtureHandle 20
   Assert ($script:recoilOverlay.Window.IsVisible -and !$script:weaponOverlay.Window.IsVisible -and $script:recoilOverlay.Point.Text -eq 'Punkt 2' -and $script:recoilOverlay.Speed.Text -eq ('{0:0.##} °/s' -f 12.34)) 'separate overlay shows the live point and speed with the mini overlay off'
   Assert ($script:recoilOverlay.Time.Visibility -eq 'Collapsed') 'elapsed time is optional'
   $oldLeft=$script:recoilOverlay.Window.Left
   Set-RecoilOverlayPosition ([pscustomobject]@{X=0.9;Y=0.9})
   $script:recoilRun.Speed=0
   Update-RecoilOverlay $true $fixtureHandle 21
   Assert ($script:recoilOverlay.Window.Left -gt $oldLeft -and $script:recoilOverlay.Speed.Text -eq '0 °/s') 'saved position moves the live overlay and pause displays zero'
   Set-RecoilOverlayPosition $state.RecoilOverlayPosition $true
   Set-GlobalToggleHotkey 'RecoilOverlayToggleKey' 'MouseX1'
   Update-RecoilOverlay $true $fixtureHandle 22
   Assert ($script:recoilOverlay.Time.Visibility -eq 'Visible' -and $script:recoilOverlay.Time.Text -eq 'Zeit: 14 ms') 'timer uses elapsed milliseconds from the actual run start'
   $saved=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($saved.RecoilOverlayTimerEnabled -and $saved.RecoilOverlayToggleKey -eq 'MouseX1') 'timer and hotkey settings persist'
   Stop-Recoil -now 23
   Update-RecoilOverlay $true $fixtureHandle 23
   Update-RecoilOverlay $true $fixtureHandle 200
   Assert ($script:recoilOverlay.Window.IsVisible -and $script:recoilOverlay.Point.Text -eq 'Punkt 2' -and $script:recoilOverlay.Speed.Text -eq '0 °/s' -and $script:recoilOverlay.Time.Text -eq 'Zeit: 15 ms') 'point, speed and timer remain frozen after playback'
   Update-GlobalToggleHotkeys @{5=$true}
   Update-RecoilOverlay $true $fixtureHandle 202
   $saved=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert (!$RecoilOverlayEnabled.IsChecked -and !$saved.RecoilOverlayEnabled -and !$script:recoilOverlay.Window.IsVisible) 'hotkey unchecks and saves the overlay checkbox'
   $script:testGameForeground=$false
   try {
    [MouseNative]::TrackButton(5,$true)
    Invoke-GameManagerTick
   } finally { [MouseNative]::TrackButton(5,$false); $script:testGameForeground=$true }
   Assert (!$RecoilOverlayEnabled.IsChecked) 'hotkey outside the game does not change the checkbox'
   Update-GlobalToggleHotkeys @{5=$true}
   Update-RecoilOverlay $true $fixtureHandle 204
   $saved=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($RecoilOverlayEnabled.IsChecked -and $saved.RecoilOverlayEnabled -and $script:recoilOverlay.Window.IsVisible -and $script:recoilOverlay.Time.Text -eq 'Zeit: 15 ms') 'hotkey re-enables from unchecked and restores the last result'
   $script:recoilRun=[pscustomobject]@{Foreground=$fixtureHandle;Point=1;Speed=20;Start=205}
   Update-RecoilOverlay $true $fixtureHandle 205
   Assert ($script:recoilOverlay.Point.Text -eq 'Punkt 1' -and $script:recoilOverlay.Speed.Text -eq '20 °/s' -and $script:recoilOverlay.Time.Text -eq 'Zeit: 0 ms') 'new run replaces the previous output immediately'
   Stop-Recoil -now 207
   Update-RecoilOverlay $false $fixtureHandle 208
   Assert (!$script:recoilOverlay.Window.IsVisible) 'focus loss hides the overlay'
  } finally {
   Stop-Recoil
   Close-RecoilOverlay
   $RecoilOverlayEnabled.IsChecked=$false
   $WeaponOverlayEnabled.IsChecked=$true
   Update-WeaponOverlay $true $fixtureHandle 22
  }
  Assert ($script:weaponOverlay.Autoclicker.Visibility -eq 'Collapsed') 'overlay omits the autoclicker status while off'
  $script:autoclickerWindow=$fixtureHandle
  try {
   Update-WeaponOverlay $true $fixtureHandle 22
   Assert ($script:weaponOverlay.Autoclicker.Visibility -eq 'Visible') 'overlay shows the status while the autoclicker is toggled on'
  } finally { $script:autoclickerWindow=[IntPtr]::Zero }
  Update-WeaponOverlay $true $fixtureHandle 24
  Assert ($script:weaponOverlay.Autoclicker.Visibility -eq 'Collapsed') 'overlay removes the status when the autoclicker switches off'
  Update-WeaponOverlay $false $fixtureHandle 30
  Assert (!$script:weaponOverlay.Window.IsVisible) 'overlay hides when the assigned game loses focus'
  $WeaponOverlayEnabled.IsChecked=$false
  Assert (!$state.WeaponOverlayEnabled -and !(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).WeaponOverlayEnabled) 'overlay toggle persists when turned off'
  Update-WeaponOverlay $true $fixtureHandle 40
  Assert (!$script:weaponOverlay.Window.IsVisible) 'disabled overlay stays hidden with the game focused'
  $WeaponOverlayEnabled.IsChecked=$true
  Update-WeaponOverlay $true $fixtureHandle 50
  Assert ($script:weaponOverlay.Window.IsVisible) 're-enabled overlay returns on the game window'
  Set-GameRecoilEnabled (Current-Game) $false
  Update-WeaponOverlay $true $fixtureHandle 60
  Assert (!$script:weaponOverlay.Window.IsVisible) 'turning recoil off hides an already visible overlay'
  Set-GameRecoilEnabled (Current-Game) $true
 } finally {
  $ActiveStance.Text='Stehen'
  Close-WeaponOverlay
  $overlayFixture.Close()
 }
 Assert ([RecoilStudio.GameProcess]::ImagePath([uint32]$PID) -like '*.exe') 'limited-information process path can be read without elevation'
 Assert (!(& $originalProcessGate)) 'real process gate stays closed for game without association'
 Assert ((Test-Path -LiteralPath (Join-Path $testRoot 'data\calibrations.json')) -and (Test-Path -LiteralPath (Join-Path $testRoot 'data\calibrations.json.tmp'))) 'startup recovers interrupted calibration save while preserving temporary original'
 Assert ($state.Version -eq 4 -and $state.Games.Count -eq 1) 'old profiles migrate into games'
 Assert (!$state.PSObject.Properties['Analog'] -and !$state.PSObject.Properties['ControllerHiding']) 'startup removes obsolete controller configuration'
 Assert ($state.Profiles.Count -eq 2 -and $state.Profiles[0].Standing[0].Speed -eq 10) 'migration preserves both weapons and curves'
 Assert ($state.Games[0].Name -eq 'Wardogs' -and $state.Games[0].CalibrationId -eq 'shared') 'game derives name and shared calibration from existing data'
 Assert (Test-Path -LiteralPath "$storage.before-games.bak") 'original state backed up before migration'
 Assert ($MainTabs.Items.Count -eq 4 -and $MainTabs.Items[2] -eq $AnalogTab -and $MainTabs.Items[3] -eq $CrosshairTab) 'analog and crosshair have their own main tabs'
 foreach($section in 'Stance','GlobalMapping','GameMapping','Autoclicker'){
  $infoButton=$window.FindName($section+'InfoButton')
  $infoPanel=$window.FindName($section+'InfoPanel')
  Assert ($infoButton -is [Windows.Controls.Primitives.ToggleButton] -and $infoPanel.Visibility -eq 'Collapsed') "$section help starts collapsed"
  Click-Toggle $infoButton
  Assert ($infoButton.IsChecked -and $infoPanel.Visibility -eq 'Visible') "$section info button opens the corresponding description"
  if($section -in @('GlobalMapping','GameMapping')){
   $infoSize=[Windows.Size]::new(340,[double]::PositiveInfinity)
   $infoPanel.Measure($infoSize)
   $infoPanel.Arrange([Windows.Rect]::new(0,0,340,$infoPanel.DesiredSize.Height))
   $paragraphs=@(Find-Visual $infoPanel ([Windows.Controls.TextBlock]))
   Assert ($paragraphs.Count -eq 4 -and @($paragraphs | Where-Object { $_.ActualHeight -gt 2*$_.FontSize }).Count -eq 4) "$section wraps all help paragraphs at narrow widths"
  }
  Click-Toggle $infoButton
  Assert (!$infoButton.IsChecked -and $infoPanel.Visibility -eq 'Collapsed') "$section info button closes the description"
 }
 Assert ($GlobalMappingInfoPanel.Child.Children[1].ContentTemplate -eq $GameMappingInfoPanel.Child.Children[1].ContentTemplate -and $null -ne $GameMappingInfoPanel.Child.Children[1].ContentTemplate) 'mapping help shares the explanation of common controls'
 $analogOnDisk=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).AnalogMovement
 Assert (!$state.AnalogMovement.Enabled -and !$analogOnDisk.PSObject.Properties['ToleranceDegrees']) 'analog output is opt-in and saved angle overrides are retired'
 Assert (!$window.FindName('AnalogTolerance') -and !$window.FindName('AnalogSaveTolerance')) 'the fixed angle has no input or save button'
 Assert ($state.AnalogMovement.SneakMaxPercent -eq 50 -and $AnalogRadarZone.Text -eq 'Schleichbereich · 5–50 %') 'existing profiles get the original sneak band by default'
 Assert (!(Get-AnalogFrame 0 1500 75.5).Sneak -and (Get-AnalogFrame 0 24000 75.5).Sneak -and !(Get-AnalogFrame 0 26000 75.5).Sneak) 'the custom ceiling preserves the fixed lower threshold'
 $AnalogSneakMax.Text='4,9'; Click $AnalogSaveSneakMax
 Assert ($state.AnalogMovement.SneakMaxPercent -eq 50 -and $AnalogSneakMaxStatus.Text) 'an out-of-range ceiling does not replace the setting'
 $AnalogSneakMax.Text='75,5'; Click $AnalogSaveSneakMax
 $savedCeiling=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).AnalogMovement.SneakMaxPercent
 Assert ($savedCeiling -eq 75.5 -and [Math]::Abs($AnalogRadarSneakRing.Width-155.53) -lt 0.01 -and !$AnalogSneakMaxStatus.Text) 'the decimal ceiling is saved and redrawn'
 $directions=@(
  @(0,32767,'87'),@(23000,23000,'87,68'),@(32767,0,'68'),@(23000,-23000,'83,68'),
  @(0,-32768,'83'),@(-23000,-23000,'83,65'),@(-32768,0,'65'),@(-23000,23000,'87,65')
 )
 foreach ($point in $directions) {
  $frame=Get-AnalogFrame $point[0] $point[1]
  Assert (($frame.Keys -join ',') -eq $point[2] -and !$frame.Sneak) 'strong input maps to the expected direction without sneak'
 }
 Assert (!(Get-AnalogFrame 0 1600).Keys.Count -and (Get-AnalogFrame 0 1700).Sneak) '5 percent deadzone starts movement and sneak at the expected boundary'
 for ($sector=0; $sector -lt 8; $sector++) {
  foreach ($side in -1,1) {
   $angle=($sector*45+22.5+$side*0.1)*[Math]::PI/180
   $frame=Get-AnalogFrame ([int](15000*[Math]::Sin($angle))) ([int](15000*[Math]::Cos($angle)))
   $expected=if ($side -lt 0) { $sector } else { ($sector+1)%8 }
   Assert ($frame.Sector -eq $expected -and $frame.Keys.Count -gt 0) "movement remains active on side $side of sector boundary $sector"
  }
 }
 Add-AnalogSneakKey 'Shift'
 Add-AnalogSneakKey 'Ctrl'
 Assert ($AnalogSneakKeys.Items.Count -eq 2 -and ($state.AnalogMovement.SneakKeys -join ',') -eq 'Shift,Ctrl') 'multiple sneak keys are saved and listed together'
 Assert ($AnalogRadarSectors.Children.Count -eq 8 -and $AnalogRadarLabels.Children[1].Text -eq 'W + D') 'radar has eight labeled direction sectors'
 $null=Read-AnalogLeftStick 0 # Verify that Windows can load XInput.
 $originalReadStick=(Get-Item Function:Read-AnalogLeftStick).ScriptBlock
 $originalAnalogSend=(Get-Item Function:Send-AnalogKey).ScriptBlock
 try {
  $script:analogReadFixture=[int[]]@(0,12000)
  $script:analogEvents=[Collections.Generic.List[string]]::new()
  $script:analogReads=0
  function Read-AnalogLeftStick([int]$slot) {
   $script:analogReads++
   return ,$script:analogReadFixture
  }
  function Send-AnalogKey([int]$key,[bool]$down) { $script:analogEvents.Add(('{0}:{1}' -f $key,$down)); return $true }
  $MainTabs.SelectedItem=$AnalogTab
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert ($script:analogReads -eq 0 -and $AnalogInputStatus.Text -eq 'Analog-Funktion deaktiviert') 'disabled analog option does not poll the controller even on its tab'
  $AnalogEnabled.IsChecked=$true
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert (!$script:analogEvents.Count -and $AnalogInputStatus.Text -match '12000' -and $AnalogOutputStatus.Text -match 'W') 'live preview shows stick input and computed movement without sending keys'
  Assert ($AnalogRadarMarker.Visibility -eq 'Visible' -and $AnalogRadarVector.X2 -eq 145 -and [Math]::Abs($AnalogRadarVector.Y2-(145-103*12000/32767)) -lt 0.01) 'forward preview moves the marker up in proportion to stick strength'
  Assert ($script:analogRadarSector -eq 0 -and $script:analogRadarPaths[0].Fill -eq $script:analogRadarActiveBrush -and $AnalogRadarZone.Foreground -eq $script:analogRadarSneakBrush) 'radar highlights forward and the sneak zone at low deflection'
  $script:analogReadFixture=[int[]]@(8230,20000)
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert ($script:analogRadarSector -eq 0 -and $AnalogRadarMarker.Visibility -eq 'Visible') 'radar keeps W active just before the W + D boundary'
  $script:analogReadFixture=[int[]]@(8330,20000)
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert ($script:analogRadarSector -eq 1 -and $AnalogRadarTolerance.Text -eq ('±{0:0.##}°' -f 22.5)) 'radar shows the same fixed angle at the next sector'
  $script:analogReadFixture=[int[]]@(0,12000)
  $foregroundFixture=[IntPtr]123
  Update-AnalogMovement $true $foregroundFixture
  Assert (($script:analogKeysHeld.ToArray() -join ',') -eq '16,17,87') 'at low deflection both sneak keys are held with W'
  $script:analogReadFixture=[int[]]@(0,24000)
  Update-AnalogMovement $true $foregroundFixture
  Assert (($script:analogKeysHeld.ToArray() -join ',') -eq '16,17,87') 'custom upper limit adds both sneak keys above the former 50 percent limit'
  $script:analogReadFixture=[int[]]@(0,28000)
  Update-AnalogMovement $true $foregroundFixture
  Assert (($script:analogKeysHeld.ToArray() -join ',') -eq '87' -and '16:False' -in $script:analogEvents -and '17:False' -in $script:analogEvents) 'above the configured ceiling only W remains down'
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert (!$script:analogKeysHeld.Count -and '87:False' -in $script:analogEvents) 'focus loss releases analog movement keys'
  Update-AnalogMovement $true $foregroundFixture
  $script:analogReadFixture=$null
  Update-AnalogMovement $true $foregroundFixture
  Assert (87 -in $script:analogKeysHeld -and $AnalogModeStatus.Text -like '*kurz gehalten') 'first missing reading keeps the movement output'
  $script:analogReadFixture=[int[]]@(0,28000)
  $beforeRecovery=$script:analogEvents.Count
  Update-AnalogMovement $true $foregroundFixture
  Assert (87 -in $script:analogKeysHeld -and $script:analogEvents.Count -eq $beforeRecovery) 'recovery keeps W down without a release and repress'
  $script:analogReadFixture=$null
  Update-AnalogMovement $true $foregroundFixture
  $script:analogSignalLossSince=[Diagnostics.Stopwatch]::GetTimestamp()-[Diagnostics.Stopwatch]::Frequency
  Update-AnalogMovement $true $foregroundFixture
  Assert (!$script:analogKeysHeld.Count -and $AnalogInputStatus.Text -like 'Kein Controller*') 'disconnect releases output and updates the live display'
  Assert ($AnalogRadarMarker.Visibility -eq 'Collapsed' -and $AnalogRadarVector.Visibility -eq 'Collapsed' -and $script:analogRadarSector -eq -1) 'disconnect clears the live marker and active sector'
  $script:analogReadFixture=[int[]]@(0,28000)
  Update-AnalogMovement $true $foregroundFixture
  $script:analogReadFixture=[int[]]@(0,1400)
  Update-AnalogMovement $true $foregroundFixture
  Assert (87 -in $script:analogKeysHeld) 'first neutral reading also keeps W down'
  $script:analogReadFixture=[int[]]@(28000,0)
  Update-AnalogMovement $true $foregroundFixture
  Assert ((68 -in $script:analogKeysHeld) -and (87 -notin $script:analogKeysHeld)) 'valid switch from W to D is immediate'
  $script:analogReadFixture=[int[]]@(0,0)
  Update-AnalogMovement $true $foregroundFixture
  Assert (68 -in $script:analogKeysHeld) 'hold also preserves D during a dropout'
  Update-AnalogMovement $false ([IntPtr]::Zero)
  Assert (!$script:analogKeysHeld.Count -and $null -eq $script:analogSignalLossSince) 'focus loss immediately cancels the hold'
 } finally {
  Stop-AnalogMovement
  $AnalogEnabled.IsChecked=$false
  $MainTabs.SelectedItem=$ProfilesTab
  Set-Item Function:Read-AnalogLeftStick $originalReadStick
  Set-Item Function:Send-AnalogKey $originalAnalogSend
 }
 $AnalogSneakKeys.SelectedIndex=0
 Click $AnalogRemoveKey
 Assert ($AnalogSneakKeys.Items.Count -eq 1 -and $state.AnalogMovement.SneakKeys[0] -eq 'Ctrl') 'remove control deletes only the selected sneak key'
 $symbolKey=Get-CapturedKeyName 191
 $symbolLabel=Get-KeyLabel 191
 Add-AnalogSneakKey $symbolKey
 Assert ($AnalogSneakKeys.DisplayMemberPath -eq 'Label' -and $AnalogSneakKeys.SelectedValue -eq $symbolKey -and $AnalogSneakKeys.SelectedItem.Label -eq $symbolLabel -and $symbolLabel -notlike 'Oem*') 'analog shows the symbol and keeps the original key selected'
 Refresh-AnalogSneakKeys
 Click $AnalogRemoveKey
 Assert ($state.AnalogMovement.SneakKeys.Count -eq 1 -and $state.AnalogMovement.SneakKeys[0] -eq 'Ctrl') 'refresh and removal use the original analog key'
 $editableKeys=@($symbolKey;(Get-CapturedKeyName 188);'Space';'MouseX1')
 $friendlyText=Format-StanceKeyText $editableKeys
 Assert ($friendlyText -notmatch 'Oem|MouseX1|Space' -and ((Read-Keys $friendlyText -DisplayNames) -join ',') -eq ($editableKeys -join ',')) 'friendly editable labels round-trip symbols, space and mouse buttons'
 Assert ($null -eq $window.FindName('ProfileCalibration') -and $null -eq $window.FindName('Activate')) 'no per-weapon calibration selector or activate button'
 Assert ($ProfileList -is [Windows.Controls.ListBox] -and $ProfileList.SelectedValuePath -eq 'Id') 'weapons selected by the tile list'
 Assert ($CalibrationWarning.Visibility -eq [Windows.Visibility]::Visible) 'uncalibrated game shows warning immediately'
 Assert ((Current-Game).HipSensitivityInfo -eq '' -and (Current-Game).AdsSensitivityInfo -eq '') 'existing game loads with empty optional sensitivity information'
 Assert ($FovInfo.Text -eq 'FOV Hüfte: — · FOV ADS: —') 'existing profiles default to unfilled FOV values'
 $calibrationBefore=$library | ConvertTo-Json -Depth 12 -Compress
 $curvesBefore=$state.Profiles | ConvertTo-Json -Depth 12 -Compress
 Set-GameSensitivityInfo (Current-Game) ' 1,25 ' '0,80'
 Set-GameFovInfo (Current-Game) ' 100 ' '75,5'; Refresh-Games; Save-State
 Assert ($FovInfo.Text -eq 'FOV Hüfte: 100 · FOV ADS: 75,5') 'game profile displays both trimmed FOV values'
 Assert ($SensitivityInfo.Text -eq 'Empfindlichkeit Hüfte: 1,25 · Empfindlichkeit ADS: 0,80') 'profile shows trimmed sensitivity text with decimal comma'
 Assert ($SensitivityInfo.FontSize -eq $ActiveWeapon.FontSize) 'sensitivity information uses active weapon font size'
 Assert ($GameList.Items[0].Content.Children[1].Text -eq 'Wardogs') 'left game list still displays only game name'
 Assert (($library | ConvertTo-Json -Depth 12 -Compress) -eq $calibrationBefore -and ($state.Profiles | ConvertTo-Json -Depth 12 -Compress) -eq $curvesBefore) 'informational values do not change calibrations or weapon curves'
 $editDialog=New-GameEditorWindow (Current-Game)
 Click ($editDialog.FindName('RefreshGameProcesses'))
 $originalRefreshFunction=${function:Refresh-GameProcessChoices};$originalProcessReader=${function:Get-GameProcesses}
 try{
  function Get-GameProcesses {
   if([Environment]::GetEnvironmentVariable('GameManagerProcessRefreshTestFail') -eq '1'){throw 'Simulated process refresh failure'}
   return [pscustomobject]@{Path='C:\Test\Running.exe';Label='Running.exe'}
  }
  $scopeDialog=New-GameEditorWindow (Current-Game)
  $scopeDialog.Tag.ProcessPath='C:\Test\Stopped.exe';$scopeDialog.Tag.Path='pending-upload.png';$scopeDialog.Tag.FromProcess=$false
  Remove-Item Function:Refresh-GameProcessChoices;Remove-Item Function:Get-GameProcesses
  Click ($scopeDialog.FindName('RefreshGameProcesses'))
  Assert ($scopeDialog.FindName('ErrorLabel').Text -eq '' -and $scopeDialog.FindName('GameProcessChoice').SelectedItem.Path -eq 'C:\Test\Stopped.exe') 'refresh button works without helper function names in caller scope and retains stopped process'
  Assert ($scopeDialog.Tag.Path -eq 'pending-upload.png' -and !$scopeDialog.Tag.FromProcess -and !$scopeDialog.Tag.RefreshingProcesses) 'refresh preserves pending icon choice and resets reentrancy guard'
  $itemsBefore=$scopeDialog.FindName('GameProcessChoice').ItemsSource
  $env:GameManagerProcessRefreshTestFail='1'
  Click ($scopeDialog.FindName('RefreshGameProcesses'))
  Assert ($scopeDialog.FindName('ErrorLabel').Text -like '*Simulated process refresh failure*' -and [object]::ReferenceEquals($itemsBefore,$scopeDialog.FindName('GameProcessChoice').ItemsSource)) 'refresh failure stays in dialog and preserves previous list'
  $env:GameManagerProcessRefreshTestFail=$null
  Click ($scopeDialog.FindName('RefreshGameProcesses'))
  Assert ($scopeDialog.FindName('ErrorLabel').Text -eq '') 'refresh can recover after temporary enumeration failure'
  $scopeDialog.Close()
 }finally{
  $env:GameManagerProcessRefreshTestFail=$null
  Set-Item Function:Refresh-GameProcessChoices $originalRefreshFunction;Set-Item Function:Get-GameProcesses $originalProcessReader
 }
 Assert ($editDialog.FindName('HipSensitivityInput').Text -eq '1,25' -and $editDialog.FindName('AdsSensitivityInput').Text -eq '0,80') 'edit dialog restores both sensitivity fields'
 Assert ($editDialog.FindName('HipFovInput').Text -eq '100' -and $editDialog.FindName('AdsFovInput').Text -eq '75,5') 'edit dialog loads both saved FOV values'
 $editDialog.FindName('HipFovInput').Text='95'
 $editDialog.FindName('HipSensitivityInput').Text='99'; $editDialog.Close()
 Assert ((Current-Game).HipSensitivityInfo -eq '1,25') 'editing dialog fields without saving does not mutate game information'
 Assert ((Current-Game).HipFovInfo -eq '100') 'canceling edit preserves FOV'
 $newDialog=New-GameEditorWindow $null
 Assert ($newDialog.FindName('HipSensitivityInput').Text -eq '' -and $newDialog.FindName('AdsSensitivityInput').Text -eq '') 'new game dialog begins with blank sensitivity fields'
 Assert ($newDialog.FindName('HipFovInput').Text -eq '' -and $newDialog.FindName('AdsFovInput').Text -eq '') 'new game begins with blank FOV fields'
 $newDialog.Close()
 $cardGame=Current-Game
 Assert ($WeaponCard.Visibility -eq 'Visible' -and [object]::ReferenceEquals($CardWeaponManagementHost.Content,$WeaponManagement)) 'recoil-enabled games show their weapon management in the card'
 Assert ([object]::ReferenceEquals($CardFireRateHost.Content.Child,$FireRatePanel)) 'fire rate remains in the weapon card'
 $cardDialog=New-GameEditorWindow $null
 Assert ($null -eq $cardDialog.FindName('ShowWeaponCardInput') -and $cardDialog.FindName('UseRecoilInput').IsChecked) 'new game uses the recoil checkbox without the retired card setting'
 Assert (!$cardDialog.FindName('UseSecondScopeInput').IsChecked -and $cardDialog.FindName('ScopeKeyPanel').Visibility -eq 'Collapsed') 'second scope is optional and starts disabled'
 Assert ($cardDialog.FindName('UseSecondScopeInput').Content -eq 'Umschaltbares Scope' -and $cardDialog.FindName('ResetScopeOnRightReleaseInput').Content -eq 'Scope V2 nur beim Zielen' -and !$cardDialog.FindName('ResetScopeOnRightReleaseInput').IsChecked) 'scope reset is opt-in for new games'
 $cardDialog.FindName('UseSecondScopeInput').IsChecked=$true
 Assert ($cardDialog.FindName('ScopeKeyPanel').Visibility -eq 'Visible') 'enabling the second scope allows key capture'
 Assert (!$cardDialog.FindName('UseSideScopeInput').IsChecked -and $cardDialog.FindName('SideScopeKeyPanel').Visibility -eq 'Collapsed') 'side scope is optional and starts disabled'
 $cardDialog.FindName('UseSideScopeInput').IsChecked=$true
 Assert ($cardDialog.FindName('SideScopeKeyPanel').Visibility -eq 'Visible') 'enabling side scope allows independent key capture'
 $cardDialog.Tag.ScopeSwitchKey='F6'
 Assert-Throws { Test-DistinctScopeKeys $cardDialog 'SideScopeSwitchKey' 'F6' } 'scope shortcuts reject a duplicate assignment'
 $cardDialog.FindName('UseRecoilInput').IsChecked=$false
 Assert (!$cardDialog.FindName('UseSideScopeInput').IsEnabled -and $cardDialog.FindName('SideScopeKeyPanel').Visibility -eq 'Collapsed') 'recoil-off disables side scope settings'
 Assert (!$cardDialog.FindName('UseSecondScopeInput').IsEnabled -and $cardDialog.FindName('ScopeKeyPanel').Visibility -eq 'Collapsed') 'recoil-off disables the second scope settings'
 $cardDialog.Close()
 $cardGame | Add-Member ShowWeaponCard $false -Force
 Initialize-RecoilSettings $state
 Refresh-Games
 Assert (!$cardGame.PSObject.Properties['ShowWeaponCard'] -and $WeaponCard.Visibility -eq 'Visible') 'retired weapon-card flag no longer hides a recoil-enabled game'
 Click $OpenMapping
 Refresh-Games
 Assert ($WeaponCard.Visibility -eq 'Collapsed') 'refreshing the game does not show the card while mapping is open'
 Click $BackFromMapping
 Assert ($WeaponCard.Visibility -eq 'Visible') 'returning from mapping restores the weapon card'
 Click $OpenMapping
 # Game mappings remain available when recoil is disabled.
 $recoilGame=Current-Game
 $recoilSnapshot=$state.Profiles | ConvertTo-Json -Depth 12 -Compress
 $calibrationSnapshot=$library | ConvertTo-Json -Depth 12 -Compress
 $recoilDialog=New-GameEditorWindow $null
 Assert ($recoilDialog.FindName('UseRecoilInput').IsChecked) 'new game enables recoil by default'
 $recoilDialog.Close()
 $originalGameEditor=(Get-Item Function:New-GameEditorWindow).ScriptBlock
 try {
  function New-GameEditorWindow($game) {
   $dialog=& $originalGameEditor $game
   $dialog.Add_Loaded({$this.FindName('UseRecoilInput').IsChecked=$false;$this.FindName('HipFovInput').Text='110';Click ($this.FindName('Accept'));if($this.IsVisible){throw $this.FindName('ErrorLabel').Text}})
   return $dialog
  }
  Invoke-GameProfileMenu $state.ActiveGameId 'Edit'
  Assert ((Current-Game).HipFovInfo -eq '110' -and (Current-Game).AdsFovInfo -eq '75,5') 'editing saves FOV alongside other game options'
 } finally {Set-Item Function:New-GameEditorWindow $originalGameEditor}
 Assert (!(Test-GameRecoilEnabled $recoilGame) -and $MappingTab.IsSelected) 'saving game editor disables recoil and selects usable mapping page'
 Invoke-GameProfileMenu $state.ActiveGameId 'Calibrate' -OpenOnly
 Assert ($RecoilTab.Content.Visibility -eq 'Collapsed' -and $CalibrationTab.Content.Visibility -eq 'Collapsed' -and $script:gameMenuCalibration.Visibility -eq 'Collapsed' -and $BackFromMapping.Visibility -eq 'Collapsed') 'recoil selection and calibration sections completely hidden'
 Assert ($CalibrationWarning.Visibility -eq 'Collapsed' -and $RecoilEnabled.Visibility -eq 'Collapsed' -and !(Test-RecoilOutputAllowed)) 'no calibration warning or recoil output for disabled game'
 Assert ($WeaponCard.Visibility -eq 'Collapsed' -and $ActiveStancePanel.Visibility -eq 'Collapsed' -and $OpenMapping.Visibility -eq 'Visible') 'recoil-off hides weapons, stance and overlay controls but leaves mapping available'
 Update-StanceHotkeys @{67=$true} $false
 Assert ($script:stance -eq 'Standing') 'stance hotkey is ignored with recoil disabled'
 Update-WeaponOverlay $true ([IntPtr]123) 60
 Assert (!$script:weaponOverlay) 'recoil-off game cannot open the overlay'
 $GameTabs.SelectedItem=$CalibrationTab;Toggle-Measurement
 Assert ($MappingTab.IsSelected -and !$script:measuring) 'disabled calibration cannot be opened or started by F8'
 $recoilDisk=(Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games | Where-Object Id -eq $recoilGame.Id
 Assert ($recoilDisk.UseRecoil -eq $false) 'disabled recoil persists per game'
 $recoilDialog=New-GameEditorWindow $recoilGame
 Assert (!$recoilDialog.FindName('UseRecoilInput').IsChecked) 'editing restores disabled recoil setting'
 $recoilDialog.FindName('UseRecoilInput').IsChecked=$true;$recoilDialog.Close()
 Assert (!(Test-GameRecoilEnabled $recoilGame)) 'cancel leaves disabled recoil unchanged'
 $countBeforeNewGame=$state.Games.Count
 Click $AddGame
 $creation=$script:gameCreationEditor
 Assert ($NewGameTab.IsSelected -and $NewGameHost.Content -and $GameHeader.Visibility -eq 'Collapsed' -and $WeaponCard.Visibility -eq 'Collapsed') 'add icon opens standalone game creation, even for a game without recoil'
 Click ($creation.FindName('Accept'))
 Assert ($creation.FindName('ErrorLabel').Text -and $state.Games.Count -eq $countBeforeNewGame) 'invalid game creation keeps the standalone form open without changes'
 Click ($creation.FindName('CancelGameEditor'))
 Assert (!$script:gameCreationEditor -and $MappingTab.IsSelected -and $GameHeader.Visibility -eq 'Visible' -and $state.Games.Count -eq $countBeforeNewGame) 'canceling returns to the previous mapping view and does not create a game'
 Click $AddGame
 $creation=$script:gameCreationEditor
 $creation.FindName('NameInput').Text='No recoil game'
 $creation.FindName('HipFovInput').Text='90'
 $creation.FindName('AdsFovInput').Text='65'
 $creation.FindName('UseSecondScopeInput').IsChecked=$true
 $creation.FindName('ResetScopeOnRightReleaseInput').IsChecked=$true
 $creation.Tag.ScopeSwitchKey='F6'
 $creation.FindName('UseSideScopeInput').IsChecked=$true
 $creation.Tag.SideScopeSwitchKey='F7'
 $creation.FindName('UseRecoilInput').IsChecked=$false
 Click ($creation.FindName('Accept'))
 Assert (!$script:gameCreationEditor -and $FovInfo.Text -eq 'FOV Hüfte: 90 · FOV ADS: 65') 'saving the standalone form closes it, selects the new game and persists the FOV values'
 $savedScopeGame=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games | Where-Object Id -eq $state.ActiveGameId
 Assert ($savedScopeGame.ResetScopeOnRightRelease -and $savedScopeGame.UseSecondScope -and $savedScopeGame.ScopeSwitchKey -eq 'F6' -and $savedScopeGame.UseSideScope -and $savedScopeGame.SideScopeSwitchKey -eq 'F7' -and $ScopeCurveSettings.Visibility -eq 'Collapsed') 'creation saves scope choice and key without activating either while recoil is off'
 $noRecoilGame=Current-Game
 Assert ($noRecoilGame.Name -eq 'No recoil game' -and !$noRecoilGame.UseRecoil -and $null -eq (Current-Profile)) 'new game can be saved without recoil or weapon profiles'
 Assert ($CalibrationWarning.Visibility -eq 'Collapsed' -and $MappingTab.IsSelected -and $WeaponCard.Visibility -eq 'Collapsed') 'new game without recoil needs no calibration and automatically hides the weapon card'
 Select-Game $recoilGame.Id
 Assert ($RecoilTab.Content.Visibility -eq 'Collapsed' -and $MappingTab.IsSelected) 'switching games restores per-game recoil setting'
 Remove-GameData $noRecoilGame.Id
 Select-Game $recoilGame.Id
 $recoilGame=Current-Game
 if($PreviewDirectory){
  [IO.Directory]::CreateDirectory($PreviewDirectory)|Out-Null
  $root=$window.Content;$root.Background=$window.Background
  $root.Measure([Windows.Size]::new(1180,1000));$root.Arrange([Windows.Rect]::new(0,0,1180,1000));$root.UpdateLayout()
  $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,1000,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bitmap.Render($root)
  $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
  $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'without-recoil.png'));try{$encoder.Save($stream)}finally{$stream.Dispose()}
 }
 Set-GameRecoilEnabled $recoilGame $true;Refresh-Games;Save-State;Click $BackFromMapping
 Invoke-GameProfileMenu $state.ActiveGameId 'Calibrate' -OpenOnly
 Assert ($RecoilTab.IsSelected -and $RecoilTab.Content.Visibility -eq 'Visible' -and $CalibrationTab.Content.Visibility -eq 'Visible' -and $script:gameMenuCalibration.Visibility -eq 'Visible') 'reenabling restores recoil navigation and calibration'
 Assert ($WeaponCard.Visibility -eq 'Visible' -and $ActiveStancePanel.Visibility -eq 'Visible') 'reenabling restores the weapon card and active stance'
 Assert (($state.Profiles | ConvertTo-Json -Depth 12 -Compress) -eq $recoilSnapshot -and ($library | ConvertTo-Json -Depth 12 -Compress) -eq $calibrationSnapshot) 'toggling recoil preserves weapon curves and calibration values'
 Click $OpenMapping
 Assert ($MappingTab.IsSelected -and $MappingTable.Columns.Count -eq 4 -and $WeaponCard.Visibility -eq 'Collapsed') 'mapping button opens the per-game table and hides the weapon card'
 Click $AddMapping
 $root=$window.Content; $root.Measure([Windows.Size]::new(1180,1000)); $root.Arrange([Windows.Rect]::new(0,0,1180,1000)); $root.UpdateLayout()
 $inputCombo=@(Find-Visual ($MappingTable.Columns[1].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.ComboBox]))[0]
 $outputCombo=@(Find-Visual ($MappingTable.Columns[2].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.ComboBox]))[0]
 Assert ($null -ne $inputCombo -and $null -ne $outputCombo) 'mapping table renders actual input and output selectors'
 Assert ($inputCombo.IsVisible -or $inputCombo.Parent.Visibility -eq 'Visible') 'adding a mapping opens the inline editor'
 $captureInputButton=@(Find-Visual ($MappingTable.Columns[1].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.Button]) | Where-Object Tag -eq 'CaptureInput')[0]
 $captureOutputButton=@(Find-Visual ($MappingTable.Columns[2].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.Button]) | Where-Object Tag -eq 'CaptureOutput')[0]
 $originalShowCapture=(Get-Item Function:Show-KeyCapture).ScriptBlock
 try {
  function Show-KeyCapture($mode,$stance,$row,$field) {$script:lastCapture=[pscustomobject]@{Mode=$mode;Stance=$stance;Row=$row;Field=$field}}
  Click $captureInputButton
  Assert ($script:lastCapture.Mode -eq 'Mapping' -and $script:lastCapture.Field -eq 'Input' -and [object]::ReferenceEquals($script:lastCapture.Row,$script:mappingRows[0])) 'mapping input recording receives actual table row'
  Click $captureOutputButton
  Assert ($script:lastCapture.Field -eq 'Output') 'mapping output has its own recorder'
  Click $AddStandingHotkey
  Assert ($script:lastCapture.Mode -eq 'Global' -and $script:lastCapture.Stance -eq 'Standing') 'standing add button opens global recorder'
  Click $AddCrouchingHotkey
  Assert ($script:lastCapture.Stance -eq 'Crouching') 'crouching add button opens global recorder'
 } finally {Set-Item Function:Show-KeyCapture $originalShowCapture}
 Select-MappingKey $inputCombo 'G'; Select-MappingKey $outputCombo 'H'
 Assert ((Current-Game).Mappings.Count -eq 1 -and (Current-Game).Mappings[0].Input -eq 'G' -and (Current-Game).Mappings[0].Output -eq 'H') 'real table selection automatically saves G to H'
 Assert (!$script:mappingInvalid) 'valid mapping is applied without error'
 Select-MappingKey $outputCombo 'G'
 Assert ($script:mappingInvalid -and (Current-Game).Mappings[0].Output -eq 'H') 'identical input and output are rejected without overwriting saved rule'
 Select-MappingKey $outputCombo 'H'
 Assert (!$script:mappingInvalid) 'correcting output resumes mapping'
 $toggle=@(Find-Visual ($MappingTable.Columns[0].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.CheckBox]))[0]
 $toggle.IsChecked=$false; Click $toggle
 Assert (!(Current-Game).Mappings[0].Enabled) 'activation checkbox disables saved mapping'
 $toggle.IsChecked=$true; Click $toggle
 Assert ((Current-Game).Mappings[0].Enabled) 'activation checkbox enables saved mapping'
 Click $AddMapping; $root.UpdateLayout()
 $input2=@(Find-Visual ($MappingTable.Columns[1].GetCellContent($MappingTable.Items[1])) ([Windows.Controls.ComboBox]))[0]
 $output2=@(Find-Visual ($MappingTable.Columns[2].GetCellContent($MappingTable.Items[1])) ([Windows.Controls.ComboBox]))[0]
 Select-MappingKey $input2 'Alt'; Select-MappingKey $output2 'C'
 Assert (!$script:mappingInvalid -and (Current-Game).Mappings.Count -eq 2) 'second valid mapping including modifier activates without array conversion error'
 $disk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert ($disk.Games[0].Mappings.Count -eq 2 -and $disk.Games[0].Mappings[1].Input -eq 'Alt') 'multiple valid mappings persist together'
 Refresh-Mapping; $root.UpdateLayout()
 Assert (!$script:mappingInvalid -and $script:mappingRows.Count -eq 2) 'multiple valid mappings reload and apply together'
 $input2=@(Find-Visual ($MappingTable.Columns[1].GetCellContent($MappingTable.Items[1])) ([Windows.Controls.ComboBox]))[0]
 $output2=@(Find-Visual ($MappingTable.Columns[2].GetCellContent($MappingTable.Items[1])) ([Windows.Controls.ComboBox]))[0]
 Select-MappingKey $input2 'G'; Select-MappingKey $output2 'J'
 Assert ($script:mappingInvalid -and (Current-Game).Mappings.Count -eq 2 -and $MappingStatus.Text -like 'Mapping pausiert:*') 'duplicate source pauses mapping and preserves last valid state'
 $MappingTable.SelectedIndex=1; Click $DeleteMapping
 Assert (!$script:mappingInvalid -and $script:mappingRows.Count -eq 1) 'removing invalid row restores valid mappings'
 Assert (@($inputCombo.Items | Where-Object Key -eq 'F8').Count -eq 0) 'calibration hotkey is not offered for mapping'
 $disk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert ($disk.Games[0].Mappings[0].Output -eq 'H') 'mapping persists in game profile'
 Assert ($null -eq $window.FindName('MappingHoldEnabled') -and $MappingHoldInput.Text -eq '300' -and !(Current-Game).Mappings[0].HoldEnabled) 'hold duration is shared while existing rows default to immediate mapping'
 Assert ($window.Resources['MappingKeys'] -contains '$' -and $window.Resources['MappingKeys'] -contains '/') 'mapping selection offers dollar and slash characters'
 Assert ($script:mappingOutputMap['/'] -eq [RecoilStudio.KeyboardMapping]::UnicodeKey([char]'/') -and $script:mappingOutputMap['$'] -eq [RecoilStudio.KeyboardMapping]::UnicodeKey([char]'$')) 'symbol outputs use direct character tokens instead of modifier chords'
 $root.UpdateLayout()
 $choices=@(Find-Visual ($MappingTable.Columns[3].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.RadioButton]))
 $instantToggle=$choices[0];$holdToggle=$choices[1]
 Assert ($choices.Count -eq 2 -and $instantToggle.IsChecked -and !$holdToggle.IsChecked) 'game mappings start with immediate selected'
 $editMapping=@(Find-Visual ($MappingTable.Columns[3].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.Button]) | Where-Object Tag -eq 'EditMapping')[0]
 Assert ($editMapping.Content -eq 'Bearbeiten' -and $holdToggle.Parent.Visibility -eq 'Collapsed') 'saved rows show a summary by default'
 Click $editMapping
 Assert ($editMapping.Content -eq 'Fertig' -and $holdToggle.Parent.Visibility -eq 'Visible') 'edit reveals the mapping controls'
 Click-Toggle $holdToggle
 Assert ($holdToggle.IsChecked -and !$instantToggle.IsChecked) 'choosing hold clears immediate'
 Click-Toggle $holdToggle
 Assert ($holdToggle.IsChecked -and !$instantToggle.IsChecked) 'clicking the active hold option keeps it selected'
 Assert ((Current-Game).Mappings[0].HoldEnabled -and (Current-Game).Mappings[0].Enabled) 'row hold toggle persists without changing active state'
 $savedRule=(Current-Game).Mappings | ConvertTo-Json -Depth 8 -Compress
 $MappingHoldInput.Text='450'
 $disk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($disk.Games[0].MappingHoldMs -eq 450 -and $disk.Games[0].Mappings[0].HoldEnabled) 'shared duration and individual hold flag persist together'
 Assert (((Current-Game).Mappings | ConvertTo-Json -Depth 8 -Compress) -eq $savedRule) 'shared duration does not modify individual mapping choices'
 $MappingHoldInput.Text='0'
 Assert ($script:mappingInvalid -and (Current-Game).MappingHoldMs -eq 450) 'invalid hold time pauses mapping and preserves saved setting'
 Try-SaveMapping
 Assert ($script:mappingInvalid) 'editing rows cannot bypass invalid shared hold time'
 $MappingHoldInput.Text='300'
 Assert (!$script:mappingInvalid -and (Current-Game).MappingHoldMs -eq 300) 'valid hold time resumes mapping'
 $script:mappingRows[0].Input='/';$script:mappingRows[0].Output='$';Save-MappingRows
 Refresh-Mapping
 Assert ($script:mappingRows[0].Input -eq '/' -and $script:mappingRows[0].Output -eq '$' -and $script:mappingRows[0].HoldEnabled) 'symbols and per-row timing survive refresh'
 $script:mappingRows[0].Input='G';$script:mappingRows[0].Output='H';Save-MappingRows
 $root.UpdateLayout()
 $choices=@(Find-Visual ($MappingTable.Columns[3].GetCellContent($MappingTable.Items[0])) ([Windows.Controls.RadioButton]))
 Assert (!$choices[0].IsChecked -and $choices[1].IsChecked) 'reloaded delayed mapping still selects hold'
 Click-Toggle $choices[0]
 Click-Toggle $choices[0]
 Assert ($choices[0].IsChecked -and !$choices[1].IsChecked) 'immediate clears hold and stays selected on repeat clicks'
 Assert (!(Current-Game).Mappings[0].HoldEnabled -and (Current-Game).MappingHoldMs -eq 300) 'row can return to immediate mapping without changing shared time'
 Click $BackFromMapping
 $MainTabs.SelectedItem=$HotkeysTab;Click $AddGlobalMapping
 $root.Measure([Windows.Size]::new(1180,1200));$root.Arrange([Windows.Rect]::new(0,0,1180,1200));$root.UpdateLayout()
 Assert ($GlobalMappingTable.Columns.Count -eq 4 -and $GlobalMappingHoldInput.Text -eq '300') 'hotkeys contains global mapping table with independent common delay'
 Assert (!$script:mappingIncludesGame) 'hotkeys configures global rules without game-specific rules'
 $globalInput=@(Find-Visual ($GlobalMappingTable.Columns[1].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.ComboBox]))[0]
 $globalOutput=@(Find-Visual ($GlobalMappingTable.Columns[2].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.ComboBox]))[0]
 Select-MappingKey $globalInput 'G';Select-MappingKey $globalOutput 'J'
 $globalChoices=@(Find-Visual ($GlobalMappingTable.Columns[3].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.RadioButton]))
 Assert ($globalChoices.Count -eq 2 -and $globalChoices[0].IsChecked -and !$globalChoices[1].IsChecked) 'global mappings start with immediate selected'
 Click-Toggle $globalChoices[1]
 $GlobalMappingHoldInput.Text='450'
 Assert (!$globalChoices[0].IsChecked -and $globalChoices[1].IsChecked -and $globalChoices[1].Content.Text -eq 'Nach 450 ms') 'global choices are exclusive and show the configured hold time'
 $disk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($disk.GlobalMappings[0].Input -eq 'G' -and $disk.GlobalMappings[0].Output -eq 'J' -and $disk.GlobalMappings[0].HoldEnabled -and $disk.GlobalMappingHoldMs -eq 450 -and $disk.Games[0].MappingHoldMs -eq 300) 'real global controls persist root-level rules and independent timing'
 $oemChoice=@($globalOutput.Items | Where-Object Key -like 'Oem*')[0]
 Assert ($oemChoice.Label -and $oemChoice.Label -notlike 'Oem*') 'OEM mapping choices show a readable key label'
 $oemCode=[int]$script:keyMap[$oemChoice.Key]
 Assert ((Get-InputLabels @($oemCode)) -eq $oemChoice.Label) 'stance and capture previews share OEM labels with the mappings'
 Select-MappingKey $globalOutput $oemChoice.Key
 Assert ($state.GlobalMappings[0].Output -eq $oemChoice.Key -and $globalOutput.SelectedItem.Label -eq $oemChoice.Label) 'picking an OEM label persists the original physical key'
 Refresh-MappingKeyChoices
 $root.UpdateLayout()
 $globalOutput=@(Find-Visual ($GlobalMappingTable.Columns[2].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.ComboBox]))[0]
 $globalHold=@(Find-Visual ($GlobalMappingTable.Columns[3].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.RadioButton]) | Where-Object Tag -eq 'DelayedMapping')[0]
 Assert ($globalOutput.SelectedValue -eq $oemChoice.Key -and $state.GlobalMappings[0].Output -eq $oemChoice.Key) "refreshing layout labels retains physical key $($oemChoice.Key) (selection: $($globalOutput.SelectedValue), saved: $($state.GlobalMappings[0].Output))"
 Select-MappingKey $globalOutput 'J'
 Assert ($GlobalMappingTable.Columns[1].ActualWidth -ge 180 -and $GlobalMappingTable.Columns[2].ActualWidth -ge 180) 'global input and output columns remain readable'
 for($column=0;$column -lt 4;$column++){
  Assert ([object]::ReferenceEquals($MappingTable.Columns[$column].CellTemplate,$GlobalMappingTable.Columns[$column].CellTemplate)) 'game and global mappings use the same compact row template'
 }
 $editGlobal=@(Find-Visual ($GlobalMappingTable.Columns[3].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.Button]) | Where-Object Tag -eq 'EditMapping')[0]
 Click $editGlobal
 $root.UpdateLayout()
 $globalDelay=@(Find-Visual ($GlobalMappingTable.Columns[3].GetCellContent($GlobalMappingTable.Items[0])) ([Windows.Controls.TextBlock]) | Where-Object Text -eq '450 ms')
 Assert ($editGlobal.Content -eq 'Bearbeiten' -and $globalHold.Parent.Visibility -eq 'Collapsed' -and $globalDelay.Count -gt 0) 'compact global summary shows the effective hold duration'
 if($PreviewDirectory){
  [IO.Directory]::CreateDirectory($PreviewDirectory)|Out-Null
  $root.Background=$window.Background;$root.UpdateLayout()
  $globalBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,1200,96,96,[Windows.Media.PixelFormats]::Pbgra32);$globalBitmap.Render($root)
  $globalEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$globalEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($globalBitmap))
  $globalStream=[IO.File]::Create((Join-Path $PreviewDirectory 'global-mappings.png'));try{$globalEncoder.Save($globalStream)}finally{$globalStream.Dispose()}
 }
 $effective=Get-EffectiveMappings $state.GlobalMappings (Current-Game).Mappings $state.GlobalMappingHoldMs (Current-Game).MappingHoldMs
 Assert ($effective[0].Output -eq 'J' -and $effective[0].DelayMs -eq 450 -and (Current-Game).Mappings[0].Output -eq 'H') 'global priority preserves conflicting game rule without overwriting it'
 Set-CapturedMapping $script:globalMappingRows[0] 'Output' 'K'
 Assert ($state.GlobalMappings[0].Output -eq 'K' -and (Current-Game).Mappings[0].Output -eq 'H') 'key capture saves into global scope without changing game rule'
 Set-CapturedMapping $script:globalMappingRows[0] 'Output' 'J'
 $GlobalMappingHoldInput.Text='0'
 Assert ($script:globalMappingInvalid -and $state.GlobalMappingHoldMs -eq 450) 'invalid global timing pauses mapping and preserves saved value'
 $GlobalMappingHoldInput.Text='450'
 Assert (!$script:globalMappingInvalid) 'corrected global timing resumes mapping'
 Click $AddGlobalMapping;$script:globalMappingRows[1].Input='G';$script:globalMappingRows[1].Output='M';Try-SaveGlobalMapping
 Assert ($script:globalMappingInvalid -and $state.GlobalMappings.Count -eq 1) 'duplicate global input is rejected without corrupting saved rules'
 $GlobalMappingTable.SelectedIndex=1;Click $DeleteGlobalMapping
 Assert (!$script:globalMappingInvalid -and $script:globalMappingRows.Count -eq 1) 'removing duplicate global row restores valid mapping'
 $MainTabs.SelectedItem=$ProfilesTab
 Assert ($script:mappingIncludesGame) 'returning to games re-enables game-specific rules alongside global rules'
 $gameMappingSnapshot=(Current-Game).Mappings | ConvertTo-Json -Depth 8 -Compress
 $script:recoilRun=[pscustomobject]@{Test=$true}
 $ProfileList.SelectedIndex=1
 Assert ($state.ActiveId -eq 'two' -and (Current-Profile).Name -eq 'AK') 'selection immediately activates exactly the selected weapon'
 Assert (((Current-Game).Mappings | ConvertTo-Json -Depth 8 -Compress) -eq $gameMappingSnapshot -and !$script:mappingInvalid) 'weapon switch preserves the game-wide mapping rules'
 Assert (@($state.Profiles | Where-Object {$_.PSObject.Properties['Mappings']}).Count -eq 0) 'mapping rules are stored only on game profiles, not weapons'
 Assert ($state.GlobalMappings[0].Output -eq 'J' -and $script:globalMappingRows[0].Input -eq 'G') 'global mapping survives weapon switch'
 $GlobalMappingTable.SelectedIndex=0;Click $DeleteGlobalMapping
 Assert ($state.GlobalMappings.Count -eq 0 -and (Get-EffectiveMappings $state.GlobalMappings (Current-Game).Mappings 450 300)[0].Output -eq 'H') 'deleting global rule restores saved game mapping'
 Assert ($null -eq $script:recoilRun -and $script:recoilLatched) 'weapon change interrupts playback and requires release'
 Assert ($ActiveWeapon.Text -eq 'Aktiv: Wardogs / AK') 'active display follows selection'
 Assert ((Get-Content -LiteralPath $storage -Raw | ConvertFrom-Json).ActiveId -eq 'two') 'active weapon persists immediately'
 Toggle-Measurement; Assert (!$script:measuring) 'F8 has no effect in recoil view'
 Invoke-GameProfileMenu $state.ActiveGameId 'Calibrate'
 Assert ($CalibrationTab.IsSelected -and !(Test-RecoilOutputAllowed) -and $WeaponCard.Visibility -eq 'Collapsed') 'calibration button opens calibration, hides weapon card and blocks recoil'
 $MeasurementAxis.SelectedIndex=0; Toggle-Measurement; $script:rawX=-18000; Toggle-Measurement
 $c=Current-Calibration
 Assert ($c.Horizontal.CountsPerDegree -eq 100 -and $c.Horizontal.Degrees -eq 180) 'horizontal measurement uses fixed 180 degrees'
 Assert ($CalibrationWarning.Visibility -eq [Windows.Visibility]::Visible) 'one measured axis still shows incomplete calibration warning'
 $MeasurementAxis.SelectedIndex=1; Toggle-Measurement; $script:rawY=-9000; Toggle-Measurement
 Assert ($c.Vertical.CountsPerDegree -eq 50 -and $c.Horizontal.CountsPerDegree -eq 100) 'vertical measurement preserves horizontal result'
 Assert ($CalibrationWarning.Visibility -eq [Windows.Visibility]::Collapsed) 'warning disappears after both axes are measured'
 $ProfileList.SelectedIndex=0
 Assert ((Current-Calibration).Id -eq $c.Id -and (Current-Calibration).Vertical.CountsPerDegree -eq 50) 'both weapons use game calibration'
 Toggle-Measurement; Click $BackToRecoil
 Assert (!$script:measuring -and $RecoilTab.IsSelected -and $WeaponCard.Visibility -eq 'Visible') 'returning from calibration stops measurement and restores the weapon card'
 Invoke-GameProfileMenu $state.ActiveGameId 'Calibrate'; Toggle-Measurement; $MeasurementAxis.SelectedIndex=0
 Assert (!$script:measuring) 'axis change aborts measurement'
 $DpiInput.Text='1600'; Commit-Dpi
 Assert ($c.Dpi -eq 1600 -and !$c.Horizontal -and !$c.Vertical) 'DPI change clears both axes for every weapon'
 Assert ($CalibrationWarning.Visibility -eq [Windows.Visibility]::Visible) 'DPI reset restores warning'
 $DpiInput.Text='bad'; Assert-Throws { Commit-Dpi } 'invalid DPI rejected'; $DpiInput.Text='1600'
 $labels=@(Get-InputLabels @(1,2,16,160,87))
 Assert (($labels -join ' + ') -eq 'Maus links + Maus rechts + W + Shift links') 'held keyboard and mouse inputs combined without duplicated modifier'
 Assert (@(Get-InputLabels @()).Count -eq 0) 'released inputs produce empty held state'
 $other=New-Calibration 'Other'; $library.Calibrations=@($library.Calibrations)+@($other)
 $state.Games+=@([pscustomobject]@{Id='other-game';Name='Other';Icon='';CalibrationId=$other.Id})
 Select-Game 'other-game'
 Assert (!((Current-Game).PSObject.Properties['MappingHoldEnabled']) -and (Current-Game).MappingHoldMs -eq 300) 'new game gets independent hold defaults'
 Assert ($state.ActiveId -eq '' -and !$CurveTable.IsEnabled -and $ProfileList.Items.Count -eq 0) 'empty game disables curve editing and deactivates old weapon'
 Assert ($script:mappingRows.Count -eq 0) 'another game has an independent empty mapping table'
 Assert ($SensitivityInfo.Text -eq 'Empfindlichkeit Hüfte: — · Empfindlichkeit ADS: —') 'unfilled sensitivity values stay independent per game'
 Assert ($NewWeaponForm.Visibility -eq [Windows.Visibility]::Collapsed) 'new weapon input initially hidden'
 $count=$state.Profiles.Count; Click $AddProfile
 Assert ($NewWeaponForm.Visibility -eq 'Visible' -and $state.Profiles.Count -eq $count) 'add button reveals form without creating a weapon'
 Assert ($NewWeaponTab.IsSelected -and !$RecoilTab.IsSelected -and $WeaponCard.Visibility -eq 'Collapsed' -and $NewWeaponHost.Content -eq $NewWeaponForm) 'new weapon form replaces the weapon card and recoil page'
 Click $CreateProfile
 Assert ($NewWeaponError.Visibility -eq 'Visible' -and $state.Profiles.Count -eq $count -and $NewWeaponTab.IsSelected) 'invalid name keeps the standalone form open'
 $NewProfileName.Text='Discard'; Click $CancelProfile
 Assert ($NewWeaponForm.Visibility -eq 'Collapsed' -and $NewProfileName.Text -eq '' -and $RecoilTab.IsSelected -and $WeaponCard.Visibility -eq 'Visible') 'cancel clears the draft and restores recoil and the card'
 Click $AddProfile; $NewProfileName.Text='Pending mapping'; Click $OpenMapping
 Assert ($MappingTab.IsSelected -and $WeaponCard.Visibility -eq 'Collapsed' -and !$script:weaponDraft) 'navigating to mapping closes the creation form without showing recoil'
 Click $BackFromMapping
 Click $AddProfile; $NewProfileName.Text='New weapon'; Click $CreateProfile
 Assert ($NewWeaponForm.Visibility -eq 'Collapsed' -and $RecoilTab.IsSelected -and $WeaponCard.Visibility -eq 'Visible') 'saving exits the creation page and returns to the weapon card'
 Assert ((Current-Profile).GameId -eq 'other-game' -and (Current-Profile).CalibrationId -eq $other.Id) 'new weapon inherits calibration and activates'
 Assert ((Current-Calibration).Id -eq $other.Id -and !$other.Vertical) 'game calibrations remain isolated'
 $firstOtherWeaponId=$state.ActiveId
 Click $AddProfile; $NewProfileName.Text='Second other weapon'; Click $CreateProfile
 $secondOtherWeaponId=$state.ActiveId
 $wardogsId=$state.Games[0].Id
 Select-Game $wardogsId
 $ProfileList.SelectedIndex=1
 Select-Game 'other-game'
 Assert ($state.ActiveId -eq $secondOtherWeaponId -and $ProfileList.SelectedIndex -eq 1) 'switching back restores the second weapon in the other game'
 Select-Game $wardogsId
 Assert ($state.ActiveId -eq 'two' -and $ProfileList.SelectedIndex -eq 1) 'switching back restores the second weapon in Wardogs'
 $savedSelections=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games
 Assert ($savedSelections[0].LastActiveWeaponId -eq 'two' -and $savedSelections[1].LastActiveWeaponId -eq $secondOtherWeaponId) 'each game remembers its selection in profiles.json'
 Select-Game 'other-game'
 Remove-WeaponProfile $secondOtherWeaponId
 Assert ($state.ActiveId -eq $firstOtherWeaponId -and (Current-Game).LastActiveWeaponId -eq $firstOtherWeaponId) 'deleting the remembered weapon saves a valid replacement'
 Select-Game $wardogsId
 $ProfileList.SelectedIndex=0
 Select-Game 'other-game'
 Select-Game $state.Games[0].Id
 Click $AddProfile; $NewProfileName.Text='Pending'; Select-Game 'other-game'
 Assert ($NewWeaponForm.Visibility -eq [Windows.Visibility]::Collapsed -and $NewProfileName.Text -eq '') 'game switch closes pending weapon form'
 Select-Game $state.Games[0].Id
 Assert ($ProfileList.Items.Count -eq 2 -and (Current-Calibration).Id -eq $c.Id) 'game selection filters weapons and restores its calibration'
 $previousGame=$state.ActiveGameId
 Invoke-GameProfileMenu 'other-game' 'Calibrate'
 Assert ($state.ActiveGameId -eq 'other-game' -and $CalibrationTab.IsSelected -and (Current-Calibration).Id -eq $other.Id) 'calibration opens for the right-clicked game instead of the previously selected one'
 Select-Game $previousGame
 Assert ($script:mappingRows.Count -eq 1 -and $script:mappingRows[0].Output -eq 'H') 'returning to game restores its mappings for all weapons'
 $iconFile=Join-Path $testRoot 'sample.png'
 $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(16,16,96,96,[Windows.Media.PixelFormats]::Pbgra32)
 $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
 $stream=[IO.File]::Create($iconFile); try { $encoder.Save($stream) } finally { $stream.Dispose() }
 $state.Games[0].Icon=Import-GameIcon $iconFile
 Assert ($state.Games[0].Icon -like '*/icon/icon.png' -and $null -ne (Get-GameImage $state.Games[0])) 'uploaded icon stored in per-game folder and reloads'
 $savedIcon=$state.Games[0].Icon
 $iconDirectory=Join-Path (Split-Path $storage -Parent) ($state.Games[0].AssetFolder+'/icon')
 $iconCount=@(Get-ChildItem -LiteralPath $iconDirectory -File).Count
 $iconDialog=New-GameEditorWindow $state.Games[0]
 $iconSelector=$iconDialog.FindName('ExistingIcons')
 Assert ($iconSelector.Items.Count -eq 2 -and $iconSelector.SelectedItem.Icon -eq $savedIcon) 'edit dialog lists saved icons and preselects current icon'
 Assert ($null -ne $iconSelector.SelectedItem.Image -and $iconSelector.SelectedItem.Label -eq $state.Games[0].Name) 'saved icon has image preview and associated game name'
 $iconSelector.SelectedIndex=0
 Assert ($iconDialog.Tag.Icon -eq '' -and $state.Games[0].Icon -eq $savedIcon) 'icon selection edits draft without changing game before saving'
 $iconDialog.Tag.Path=$iconFile; $iconSelector.SelectedIndex=1
 Assert ($iconDialog.Tag.Icon -eq $savedIcon -and $iconDialog.Tag.Path -eq '') 'choosing existing icon replaces pending upload with stored reference'
 $null=Import-GameIcon $iconFile
 Assert (@(Get-ChildItem -LiteralPath $iconDirectory -File).Count -eq 1 -and $iconCount -eq 1) 'replacing or reselecting icon leaves exactly one file'
 $iconDialog.Close()
 $processIconPath=[RecoilStudio.GameProcess]::ImagePath([uint32]$PID)
 $processGame=Current-Game
 $processIcon=Import-ProcessIcon $processIconPath $processGame
 $processGame.Icon=$processIcon
 $originalImage=Get-GameImage $processGame
 $smallImage=New-GameListImage $processGame
 Assert ($smallImage.Source.PixelWidth -eq [int][math]::Ceiling(32*[Windows.Media.VisualTreeHelper]::GetDpi($smallImage).DpiScaleX) -and $smallImage.Source.IsFrozen) 'list icon is decoded into a frozen bitmap matching physical display pixels'
 Assert ($smallImage.SnapsToDevicePixels -and $smallImage.UseLayoutRounding -and [Windows.Media.RenderOptions]::GetBitmapScalingMode($smallImage) -eq 'HighQuality') 'small icon uses quality resampling and pixel-aligned layout'
 $savedImageReader=${function:Get-GameImage}
 try{
  Remove-Item Function:Get-GameImage;$smallImage.Tag.Pixels=0
  $smallImage.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.FrameworkElement]::LoadedEvent))
  Assert ($smallImage.Source -and !$smallImage.ToolTip) 'loaded thumbnail callback works without named image helper in caller scope'
 }finally{Set-Item Function:Get-GameImage $savedImageReader}
 $lastImage=$smallImage.Source;$reader=$smallImage.Tag.Reader;$smallImage.Tag.Reader={throw 'Simulated image read failure'};$smallImage.Tag.Pixels=0
 $smallImage.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.FrameworkElement]::LoadedEvent))
 Assert ([object]::ReferenceEquals($lastImage,$smallImage.Source) -and $smallImage.ToolTip -like 'Spiel-Icon konnte nicht geladen*') 'thumbnail loading failure preserves previous image without crashing an event callback'
 $smallImage.Tag.Reader=$reader
 Assert ((Get-GameImage $processGame 64).PixelWidth -eq 64 -and (Get-GameImage $processGame).PixelWidth -eq $originalImage.PixelWidth -and @((Get-ChildItem -LiteralPath $iconDirectory -File)).Count -eq 1) 'high-DPI thumbnail uses 64 pixels without changing original or adding icon files'
 Assert ($processIcon -eq $savedIcon -and @((Get-ChildItem -LiteralPath $iconDirectory -File)).Count -eq 1 -and (Get-GameImage $processGame).PixelWidth -gt 0) 'process icon replaces single stored image and is independently readable'
 $processEditor=New-GameEditorWindow $processGame
 $choice=[pscustomobject]@{Path=$processIconPath;Label='Test process'}
 $processEditor.FindName('GameProcessChoice').ItemsSource=@($choice)
 $processEditor.FindName('GameProcessChoice').SelectedItem=$choice
 Assert ($processEditor.Tag.ProcessPath -eq $processIconPath -and $processEditor.Tag.FromProcess) 'choosing actual process schedules its icon and persistent executable path'
 $processEditor.Close()
 $originalProcessList=(Get-Item Function:Get-GameProcesses).ScriptBlock
 $originalEditor=(Get-Item Function:New-GameEditorWindow).ScriptBlock
 try{
  function Get-GameProcesses {return [pscustomobject]@{Path=$processIconPath;Label='Test process'}}
  function New-GameEditorWindow($game){
   $dialog=& $originalEditor $game
   $dialog.Add_Loaded({$choice=@($this.FindName('GameProcessChoice').Items | Where-Object Path -eq $processIconPath)[0];$this.FindName('GameProcessChoice').SelectedItem=$choice;Click ($this.FindName('Accept'));if($this.IsVisible){throw $this.FindName('ErrorLabel').Text}})
   return $dialog
  }
  Show-GameEditor $true
  $processDisk=(Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games | Where-Object Id -eq (Current-Game).Id
  Assert ($processDisk.ProcessPath -eq $processIconPath -and $processDisk.Icon -eq $savedIcon -and @((Get-ChildItem -LiteralPath $iconDirectory -File)).Count -eq 1) 'saving process selection persists binding and one extracted icon'
  $refreshEditor=& $originalEditor (Current-Game)
  Assert ($refreshEditor.FindName('ReloadProcessIcon').IsEnabled -and !$refreshEditor.Tag.FromProcess) 'saved process icon is retained until user requests refresh'
  Click ($refreshEditor.FindName('ReloadProcessIcon'))
  Assert ($refreshEditor.Tag.FromProcess -and $refreshEditor.Tag.Path -eq '') 'reload button schedules high resolution extraction for the existing process'
  $refreshEditor.Close()
 }finally{Set-Item Function:Get-GameProcesses $originalProcessList;Set-Item Function:New-GameEditorWindow $originalEditor}
 $state.Games[0].Icon=''; Save-State
 $iconDialog=New-GameEditorWindow $null
 $iconSelector=$iconDialog.FindName('ExistingIcons')
 Assert ($iconSelector.Items.Count -eq 1 -and $iconSelector.SelectedIndex -eq 0) 'new game cannot access another games stored icon'
 Assert ($iconDialog.Tag.Icon -eq '') 'new game starts without a shared icon'
 $iconDialog.Close()
 $loaded=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert ($loaded.Version -eq 4 -and $loaded.Games.Count -eq 2 -and $loaded.Profiles.Count -eq 3) 'games and weapons round-trip'
 $restart=@'
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'src\App.ps1')
try {
 if ($state.Version -ne 4 -or $state.Games.Count -ne 2 -or $state.Profiles.Count -ne 3) { throw 'Game state did not reload' }
 if ((Current-Game).CalibrationId -ne (Current-Calibration).Id) { throw 'Game calibration did not reload' }
 if ((Current-Profile).Id -ne $state.ActiveId) { throw 'Active weapon did not reload' }
 if ($state.Games[0].LastActiveWeaponId -ne $state.ActiveId -or $state.Games[1].LastActiveWeaponId -ne ($state.Profiles | Where-Object GameId -eq 'other-game').Id) { throw 'Per-game weapon preferences did not survive restart' }
 if ($state.Games[0].Mappings[0].Input -ne 'G' -or $state.Games[0].Mappings[0].Output -ne 'H') { throw 'Game mapping did not reload' }
 if ($state.Games[0].HipSensitivityInfo -ne '1,25' -or $state.Games[0].AdsSensitivityInfo -ne '0,80') { throw 'Game sensitivity information did not reload' }
 if ($state.Games[0].HipFovInfo -ne '110' -or $state.Games[0].AdsFovInfo -ne '75,5') { throw 'Game FOV information did not reload' }
} finally { $window.Close() }
'@
 $restart | Set-Content -LiteralPath (Join-Path $testRoot 'Restart.ps1') -Encoding UTF8
 & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $testRoot 'Restart.ps1')
 Assert ($LASTEXITCODE -eq 0) 'fresh process restores games, weapons and calibration'
 # Exercise playback through the real application controller with a recording
 # output function. No native mouse movement is generated by these checks.
 $originalSampler=${function:Get-RandomizedCurve}
 function Get-RandomizedCurve($rows,$settings) { return ,(Read-CurveRows $rows) }
 $originalSender=${function:Send-RecoilMovement}
 $script:recordedMoves=[Collections.Generic.List[object]]::new()
 function Send-RecoilMovement([int]$x,[int]$y) { $script:recordedMoves.Add(@($x,$y)) }
 try {
  $MainTabs.SelectedItem=$ProfilesTab; $GameTabs.SelectedItem=$RecoilTab; $GameTabs.SelectedItem=$RecoilTab
  $script:stance='Standing'
  $c.Horizontal=[pscustomobject]@{ CountsPerDegree=100 }; $c.Vertical=[pscustomobject]@{ CountsPerDegree=100 }
  (Current-Profile).CalibrationId=$c.Id
  (Current-Profile).Standing=Convert-CountsToCurve @(@(0,0,0),@(100,10,20),@(200,-4,10)) $c
  (Current-Profile).Crouching=Convert-CountsToCurve @(@(0,0,0),@(100,2,4)) $c
  Assert (Test-RecoilOutputAllowed) 'output allowed in profile tab when app is not foreground'
  $scopeGame=Current-Game
  $scopeGame.UseSecondScope=$true
  $scopeGame.ScopeSwitchKey='F6'
  Sync-GameScope $scopeGame
  $scopeProfile=Current-Profile
  $scopeBefore=$scopeProfile.Standing | ConvertTo-Json -Compress
  Assert ($Scope1CurveButton.IsChecked -and $Scope2CurveButton.Visibility -eq 'Visible' -and $SideCurveButton.Visibility -eq 'Collapsed') 'scope buttons show available curve sets and highlight the current one'
  Assert ($Scope1CurveButton.Content -eq 'Scope' -and $Scope2CurveButton.Content -eq 'Scope V2') 'scope buttons use the requested names'
  Click $Scope2CurveButton
  Assert ($Scope2CurveButton.IsChecked -and !$Scope1CurveButton.IsChecked -and (Get-ActiveScope) -eq 1) 'choosing curves highlights the button independently of the runtime scope'
  Assert ($script:stanceEditors[0].CurveProperty -eq 'Scope2Standing' -and $curveRows[0].Speed -eq 0) 'scope 2 starts with an independent editable placeholder'
  $curveRows[0].Speed=9
  $script:stanceEditors[1].Rows[0].Speed=12
  Save-CurveTable -SkipCommit -Editor $script:stanceEditors[0]
  Save-CurveTable -SkipCommit -Editor $script:stanceEditors[1]
  Assert ($scopeProfile.Scope2Standing[0].Speed -eq 9 -and $scopeProfile.Scope2Crouching[0].Speed -eq 12 -and ($scopeProfile.Standing | ConvertTo-Json -Compress) -eq $scopeBefore) 'editing scope 2 saves both stances independently of scope 1'
  Update-ScopeHotkey @(117) $true $false
  Update-Recoil $false $true ([IntPtr]123) 0
  Update-Recoil $true $true ([IntPtr]123) 0
  $previousOverlayOutput=$script:lastRecoilOutput
  Assert ($script:recoilRun.Point -eq 0 -and $null -eq $script:recoilRun.Speed) 'disabled recoil overlay skips sampling display values'
  $scopeTargets=New-RecoilPlayback (Convert-CurveToCounts $scopeProfile.Scope2Standing $c)
  Assert ($script:recoilRun.Scope -eq 2 -and ($script:recoilRun.Playback.Targets | ConvertTo-Json -Compress) -eq ($scopeTargets.Targets | ConvertTo-Json -Compress)) 'playback uses the curve for the active scope and stance'
  Update-ScopeHotkey @(117) $true $false
  Assert (!$script:recoilRun -and $script:recoilLatched) 'scope switch stops ongoing playback until the buttons are released'
  Assert ([object]::ReferenceEquals($previousOverlayOutput,$script:lastRecoilOutput)) 'a run with the overlay off leaves previous readings unchanged'
  $RecoilOverlayEnabled.IsChecked=$true
  $scopeGame.UseSecondScope=$false
  $scopeGame | Add-Member UseSideScope $true -Force
  $scopeGame | Add-Member SideScopeSwitchKey 'F7' -Force
  Sync-GameScope $scopeGame
  Assert ($Scope1CurveButton.IsChecked -and $Scope2CurveButton.Visibility -eq 'Collapsed' -and $SideCurveButton.Visibility -eq 'Visible') 'side scope can be enabled independently of scope 2'
  Click $SideCurveButton
  Assert ($SideCurveButton.IsChecked -and $script:stanceEditors[0].CurveProperty -eq 'SideStanding' -and $curveRows[0].Speed -eq 0) 'side scope has an independent placeholder'
  Update-ScopeHotkey @(118) $true $false
  Update-Recoil $false $true ([IntPtr]123) 0
  Update-Recoil $true $true ([IntPtr]123) 0
  Assert (!$script:recoilRun) 'empty side curve never starts playback'
  $curveRows[0].Speed=17
  $script:stanceEditors[1].Rows[0].Speed=23
  Save-CurveTable -SkipCommit -Editor $script:stanceEditors[0]
  Save-CurveTable -SkipCommit -Editor $script:stanceEditors[1]
  Assert ($scopeProfile.SideStanding[0].Speed -eq 17 -and $scopeProfile.SideCrouching[0].Speed -eq 23 -and $scopeProfile.Scope2Standing[0].Speed -eq 9 -and ($scopeProfile.Standing | ConvertTo-Json -Compress) -eq $scopeBefore) 'editing side scope keeps both primary curves unchanged'
  Update-Recoil $false $true ([IntPtr]123) 0
  Update-Recoil $true $true ([IntPtr]123) 0
  $sideTargets=New-RecoilPlayback (Convert-CurveToCounts $scopeProfile.SideStanding $c)
  Assert ($script:recoilRun.Scope -eq 3 -and ($script:recoilRun.Playback.Targets | ConvertTo-Json -Compress) -eq ($sideTargets.Targets | ConvertTo-Json -Compress)) 'side shortcut selects side recoil playback'
  Update-ScopeHotkey @(118) $true $false
  $scopeGame.UseSideScope=$false
  Sync-GameScope $scopeGame
  Refresh-Profile
  Update-Recoil $false $true ([IntPtr]123) 0
  $script:recordedMoves.Clear()
  Update-Recoil $false $true ([IntPtr]123) 0
  Update-Recoil $true $true ([IntPtr]123) 0
  Assert ($null -ne $script:recoilRun) 'both buttons start playback'
  Update-Recoil $true $true ([IntPtr]123) 50
  Assert ($recordedMoves.Count -eq 1 -and $recordedMoves[0][0] -eq 5 -and $recordedMoves[0][1] -eq 10) 'playback emits interpolated relative movement'
  Update-Recoil $false $true ([IntPtr]123) 60
  Update-Recoil $false $true ([IntPtr]123) 100
  Assert ($null -eq $script:recoilRun -and $recordedMoves.Count -eq 1) 'releasing either button stops without more movement'
  Assert ($script:lastRecoilOutput.ElapsedMs -eq 60) 'early stop freezes elapsed time at release'
  Update-Recoil $true $true ([IntPtr]123) 200
  Assert ($script:recoilRun.Point -eq 1 -and $script:recoilRun.Speed -eq (Current-Profile).Standing[0].Speed) 'recoil starts with the speed of the first sampled row'
  Update-Recoil $true $true ([IntPtr]123) 300
  Assert ($script:recoilRun.Point -eq 2 -and $script:recoilRun.Speed -eq (Current-Profile).Standing[1].Speed) 'live speed changes at the active segment boundary'
  Update-Recoil $true $true ([IntPtr]123) 401
  $completedCount=$recordedMoves.Count
  Update-Recoil $true $true ([IntPtr]123) 800
  Assert ($null -eq $script:recoilRun -and $recordedMoves.Count -eq $completedCount) 'completed curve does not loop while buttons remain held'
  Assert ($script:lastRecoilOutput.Point -eq 2 -and $script:lastRecoilOutput.ElapsedMs -eq 200) 'completed curve retains final point and full duration without tick overshoot'
  Update-Recoil $false $true ([IntPtr]123) 900
  $script:stance='Crouching'
  Update-Recoil $true $true ([IntPtr]123) 1000
  Update-Recoil $true $true ([IntPtr]123) 1100
  Assert ($recordedMoves[-1][0] -eq 2 -and $recordedMoves[-1][1] -eq 4) 'next trigger uses active crouching curve'
  Update-Recoil $false $true ([IntPtr]123) 1200
  Update-Recoil $true $true ([IntPtr]123) 1300
  Update-Recoil $true $true ([IntPtr]456) 1350
  Assert ($null -eq $script:recoilRun) 'foreground window change stops playback'
  Update-Recoil $true $true ([IntPtr]456) 1400
  Assert ($null -eq $script:recoilRun) 'held buttons do not restart playback after interruption'
  Update-Recoil $false $true ([IntPtr]123) 1500
  Update-Recoil $true $true ([IntPtr]123) 1600
  $script:stance='Standing'
  Update-Recoil $true $true ([IntPtr]123) 1650
  Assert ($null -eq $script:recoilRun) 'stance change stops current curve'
  Update-Recoil $false $true ([IntPtr]123) 1700
  Update-Recoil $true $true ([IntPtr]123) 1800
  $RecoilEnabled.IsChecked=$false
  Assert ($null -eq $script:recoilRun -and !(Test-RecoilOutputAllowed)) 'disable switch immediately stops mouse output'
  $RecoilEnabled.IsChecked=$true
  Update-Recoil $true $true ([IntPtr]123) 1850
  Assert ($null -eq $script:recoilRun) 're-enabling while buttons held requires release'
  Update-Recoil $false $true ([IntPtr]123) 1900
  Update-Recoil $true $false ([IntPtr]123) 2000
  Assert ($null -eq $script:recoilRun) 'disallowed output never starts playback'
  Update-Recoil $false $true ([IntPtr]123) 2100
  Update-Recoil $true $true ([IntPtr]123) 2200
  $GameTabs.SelectedItem=$CalibrationTab
  Assert ($null -eq $script:recoilRun -and !(Test-RecoilOutputAllowed)) 'calibration tab stops and blocks mouse output'
  $MainTabs.SelectedIndex=1
  Assert (!(Test-RecoilOutputAllowed)) 'stance settings block mouse output'
  $MainTabs.SelectedItem=$ProfilesTab; $GameTabs.SelectedItem=$RecoilTab; $GameTabs.SelectedItem=$RecoilTab
  $script:measuring=$true
  Assert (!(Test-RecoilOutputAllowed)) 'measurement blocks mouse output'
  $script:measuring=$false
  Update-Recoil $false $true ([IntPtr]123) 2300
  Update-Recoil $true $true ([IntPtr]123) 2400
  $ProfileList.SelectedIndex=1
  Assert ($null -eq $script:recoilRun) 'changing profile immediately stops current playback'
  Assert ([Runtime.InteropServices.Marshal]::SizeOf([type][MouseNative+Input]) -eq $(if ([IntPtr]::Size -eq 8) { 40 } else { 28 })) 'native INPUT structure uses correct platform layout'
  Set-Item Function:Get-RandomizedCurve $originalSampler
  $p=Current-Profile; Initialize-Randomization $p
  $script:stance='Standing'
  $base=Convert-CurveToCounts $p.Standing (Current-Calibration)
  $p.Randomization.Speed=2
  Update-Recoil $false $true ([IntPtr]123) 3000
  Update-Recoil $true $true ([IntPtr]123) 3001
  Assert (($script:recoilRun.Playback.Targets | ConvertTo-Json -Compress) -ne ((New-RecoilPlayback $base).Targets | ConvertTo-Json -Compress)) 'real controller builds randomized playback snapshot'
  $p.Randomization.Speed=0.1

 } finally { Set-Item Function:Get-RandomizedCurve $originalSampler; Set-Item -Path Function:Send-RecoilMovement -Value $originalSender; Stop-Recoil; $RecoilOverlayEnabled.IsChecked=$false }
 Assert ($null -eq $window.FindName('AnalysisTab') -and $null -eq $window.FindName('CurveEditor')) 'analysis and old text editor are removed'
 Assert ($CurveTable.Columns.Count -eq 3) 'curve table exposes speed, direction and duration'
 foreach ($name in @('Preview','SaveCurve','MoveCurvePointUp','MoveCurvePointDown')) { Assert ($null -eq $window.FindName($name)) ('removed editor button: '+$name) }
 $script:editing='Standing'; Refresh-Profile
 $originalCurve=(Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress
 $script:curveRows.Clear()
 $script:curveRows.Add([pscustomobject]@{ Speed='10,0'; Angle='180'; DurationMs='100' })
 $script:curveRows.Add([pscustomobject]@{ Speed='20'; Angle='90'; DurationMs='50' })
 Assert (((Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress) -eq $originalCurve) 'draft table changes do not mutate saved profile'
 Save-CurveTable
 Assert ((Current-Profile).Standing.Count -eq 2 -and (Current-Profile).Standing[0].Speed -eq 10 -and (Current-Profile).Standing[1].DurationMs -eq 50) 'table saves named numeric fields in row order'
 # Exercise a real WPF editing element, including the binding commit on Save.
 $root=$window.Content
 $root.Measure([Windows.Size]::new(1180,1300)); $root.Arrange([Windows.Rect]::new(0,0,1180,1300)); $root.UpdateLayout()
 $CurveTable.SelectedIndex=0
 $CurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CurveTable.Items[0],$CurveTable.Columns[0])
 $editingStarted=$CurveTable.BeginEdit()
 Assert $editingStarted 'table cell enters edit mode'
 $cellEditor=$CurveTable.Columns[0].GetCellContent($CurveTable.Items[0])
 Assert ($cellEditor -is [Windows.Controls.TextBox]) 'table provides editable text cell'
 $cellEditor.Text='12,5'
 Commit-CurveTable
 Assert ((Current-Profile).Standing[0].Speed -eq 12.5) 'cell commit automatically applies decimal comma input without save button'
 $disk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert (@($disk.Profiles | Where-Object Id -eq $state.ActiveId)[0].Standing[0].Speed -eq 12.5) 'cell commit automatically persists edited value to disk'
 $CurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CurveTable.Items[0],$CurveTable.Columns[0]); $null=$CurveTable.BeginEdit()
 $CurveTable.Columns[0].GetCellContent($CurveTable.Items[0]).Text='bad'; Commit-CurveTable
 Assert ($script:curveInputInvalid -and (Current-Profile).Standing[0].Speed -eq 12.5 -and $CurveInputStatus.Text -like 'Nicht gespeichert:*') 'invalid input reports inline error and preserves saved values'
 Assert (!(Test-RecoilOutputAllowed)) 'invalid draft blocks mouse output'
 $CurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CurveTable.Items[0],$CurveTable.Columns[0]); $null=$CurveTable.BeginEdit()
 $CurveTable.Columns[0].GetCellContent($CurveTable.Items[0]).Text='14'; Commit-CurveTable
 Assert (!$script:curveInputInvalid -and (Current-Profile).Standing[0].Speed -eq 14) 'corrected input automatically saves and clears error'
 $oldId=$state.ActiveId; $oldIndex=$ProfileList.SelectedIndex
 $CurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CurveTable.Items[0],$CurveTable.Columns[0]); $null=$CurveTable.BeginEdit()
 $CurveTable.Columns[0].GetCellContent($CurveTable.Items[0]).Text='15,5'
 $ProfileList.SelectedIndex=1-$oldIndex
 Assert (@($state.Profiles | Where-Object Id -eq $oldId)[0].Standing[0].Speed -eq 15.5) 'weapon switch commits pending input to the original weapon'
 Assert ((Current-Profile).Id -ne $oldId -and (Current-Profile).Standing[0].Speed -ne 15.5) 'pending edit never changes the newly selected weapon'
 $ProfileList.SelectedIndex=$oldIndex
 Click $AddCurvePoint
 Assert ($script:curveRows.Count -eq 3 -and $CurveTable.SelectedIndex -eq 2) 'add point appends and selects table row'
 Assert ((Current-Profile).Standing.Count -eq 3) 'adding a point immediately persists it'
 Click $DeleteCurvePoint
 Assert ($script:curveRows.Count -eq 2) 'remove point deletes selected row'
 Assert ((Current-Profile).Standing.Count -eq 2) 'removing a point immediately persists it'
 $standingSnapshot=(Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress
 function Write-CurveClipboard([string]$text) { $script:testCurveClipboard=$text }
 function Read-CurveClipboard { return $script:testCurveClipboard }
 Click $CopyCurve
 $copiedCurve=$script:testCurveClipboard
 $crouchingEditor=$script:stanceEditors[1]
 Click $CrouchingPasteCurve
 Assert (((Current-Profile).Crouching | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot) 'paste replaces the complete edited stance with copied curve'
 Assert (((Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot) 'paste leaves source stance unchanged'
 $diskState=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 $diskProfile=@($diskState.Profiles | Where-Object Id -eq $script:state.ActiveId)[0]
 Assert (($diskProfile.Crouching | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot) 'pasted table is immediately persisted'
 $script:testCurveClipboard="1`t180`t10`n2`t180`t-5"
 Click $CrouchingPasteCurve
 Assert (((Current-Profile).Crouching | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot -and $crouchingEditor.Rows.Count -eq 2) 'invalid clipboard preserves current table and saved curve'
 Assert ($CrouchingCurveInputStatus.Text -like 'Nicht eingefügt:*') 'invalid clipboard displays inline error'
 $crouchingEditor.Rows[0].Speed='bad'; $crouchingEditor.Invalid=$true;Update-CurveValidity
 $script:testCurveClipboard=$copiedCurve
 Click $CrouchingPasteCurve
 Assert (!$script:curveInputInvalid -and $crouchingEditor.Rows[0].Speed -ne 'bad') 'valid paste replaces invalid draft and restores output validity'
 $crouchingEditor.Rows.Clear(); $crouchingEditor.Rows.Add([pscustomobject]@{ Speed=8; Angle=180; DurationMs=250 })
 Save-CurveTable -Editor $crouchingEditor
 Assert ((Current-Profile).Crouching.Count -eq 1 -and (Current-Profile).Crouching[0].DurationMs -eq 250 -and ((Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot) 'one-point curve saves only edited stance'
 $crouchingEditor.Rows[0].Speed='bad'
 Assert-Throws { Save-CurveTable -Editor $crouchingEditor } 'invalid table cell blocks save'
 Assert ((Current-Profile).Crouching[0].Speed -eq 8) 'invalid draft does not overwrite saved curve'
 Refresh-Profile
 # Editing the second visible table uses the same real WPF binding path.
 $stanceBefore=$script:stance
 $root.Measure([Windows.Size]::new(1440,1180));$root.Arrange([Windows.Rect]::new(0,0,1440,1180));$root.UpdateLayout()
 $CrouchingCurveTable.SelectedIndex=0
 $CrouchingCurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CrouchingCurveTable.Items[0],$CrouchingCurveTable.Columns[0])
 Assert ($CrouchingCurveTable.BeginEdit()) 'crouching table enters edit mode independently'
 $CrouchingCurveTable.Columns[0].GetCellContent($CrouchingCurveTable.Items[0]).Text='9,25'
 Commit-CurveTable
 Assert ((Current-Profile).Crouching[0].Speed -eq 9.25 -and ((Current-Profile).Standing | ConvertTo-Json -Depth 8 -Compress) -eq $standingSnapshot) 'crouching cell auto-save preserves standing values'
 Click $CrouchingAddCurvePoint
 Assert ((Current-Profile).Crouching.Count -eq 2 -and (Current-Profile).Standing.Count -eq 2) 'crouching add button targets only its own table'
 Click $CrouchingDeleteCurvePoint
 Assert ((Current-Profile).Crouching.Count -eq 1 -and $script:stance -eq $stanceBefore) 'crouching remove button preserves active playback stance'
 $script:stanceEditors[0].Rows[0].Speed='bad';$crouchingEditor.Rows[0].Speed='bad'
 Assert-Throws {Save-CurveTable} 'invalid standing draft rejected'
 Assert-Throws {Save-CurveTable -Editor $crouchingEditor} 'invalid crouching draft rejected'
 $crouchingEditor.Rows[0].Speed=9.25;Save-CurveTable -Editor $crouchingEditor
 Assert ($script:curveInputInvalid) 'validating crouching does not clear standing validation errors'
 Refresh-Profile
 $oldWeaponId=$state.ActiveId;$oldWeaponIndex=$ProfileList.SelectedIndex
 $root.UpdateLayout();$CrouchingCurveTable.SelectedIndex=0
 $CrouchingCurveTable.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($CrouchingCurveTable.Items[0],$CrouchingCurveTable.Columns[0])
 Assert ($CrouchingCurveTable.BeginEdit()) 'crouching table can edit again after profile refresh'
 $CrouchingCurveTable.Columns[0].GetCellContent($CrouchingCurveTable.Items[0]).Text='11,5'
 $ProfileList.SelectedIndex=1-$oldWeaponIndex
 Assert (@($state.Profiles | Where-Object Id -eq $oldWeaponId)[0].Crouching[0].Speed -eq 11.5) 'weapon switch commits crouching edit to original weapon'
 Assert ((Current-Profile).Crouching[0].Speed -ne 11.5 -and $script:stanceEditors[0].OwnerId -eq $state.ActiveId -and $crouchingEditor.OwnerId -eq $state.ActiveId) 'both visible tables follow new weapon without cross-profile saves'
 $ProfileList.SelectedIndex=$oldWeaponIndex
 foreach($width in @(1000,1180,1500)){
  $root.Measure([Windows.Size]::new($width,1180));$root.Arrange([Windows.Rect]::new(0,0,$width,1180));$root.UpdateLayout()
  $standingRight=$StandingSection.TranslatePoint([Windows.Point]::new($StandingSection.ActualWidth,0),$root)
  $crouchingLeft=$CrouchingSection.TranslatePoint([Windows.Point]::new(0,0),$root)
  Assert ([math]::Abs($crouchingLeft.X-$standingRight.X-16) -lt 1 -and [math]::Abs($crouchingLeft.Y-$standingRight.Y) -lt 1) ('stance sections stay side by side with small gap at '+$width)
  foreach($item in $script:stanceEditors){
   $sum=($item.Table.Columns | Measure-Object ActualWidth -Sum).Sum
   Assert ($sum -le $item.Table.ActualWidth+1 -and $sum -ge $item.Table.ActualWidth*0.9) ('all three value columns fill and fit inside '+$item.Stance+' table at '+$width)
   Draw-Curve $item
   Assert (@($item.Canvas.Children | Where-Object {$_ -is [Windows.Shapes.Polyline]}).Count -eq 1 -and @($item.Canvas.Children | Where-Object {$_ -is [Windows.Shapes.Ellipse]}).Count -eq $item.Rows.Count) ('each stance has its own single curve and endpoints at '+$width)
  }
 }
 $root.Measure([Windows.Size]::new(1180,900)); $root.Arrange([Windows.Rect]::new(0,0,1180,900)); $root.UpdateLayout()
 Assert ($FireRateInput.Text -eq '' -and $ShotIntervalOutput.Text -eq '—') 'existing weapons start with unspecified fire rate'
 $FireRateInput.Text='900'
 Assert ($ShotIntervalOutput.Text -eq '67' -and (Current-Profile).FireRateRpm -eq 900) 'RPM immediately updates integer millisecond output and weapon data'
 $rpmDisk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert (@($rpmDisk.Profiles | Where-Object Id -eq $state.ActiveId)[0].FireRateRpm -eq 900) 'RPM persists per weapon'
 $FireRateInput.Text='0'
 Assert ($ShotIntervalOutput.Text -eq '—' -and (Current-Profile).FireRateRpm -eq 900 -and $FireRateStatus.Text -like 'Nicht gespeichert:*') 'invalid RPM does not overwrite stored value'
 Refresh-Profile
 Assert ($FireRateInput.Text -eq '900' -and $ShotIntervalOutput.Text -eq '67') 'refresh restores stored RPM and integer output'
 $rpmWeaponId=$state.ActiveId
 $rpmOtherId=@($state.Profiles | Where-Object { $_.GameId -eq $state.ActiveGameId -and $_.Id -ne $rpmWeaponId })[0].Id
 Set-ActiveWeapon $rpmOtherId
 Assert ($FireRateInput.Text -eq '' -and $ShotIntervalOutput.Text -eq '—') 'other weapon has independent RPM'
 Set-ActiveWeapon $rpmWeaponId
 $FireRateInput.Text=''
 Assert ($null -eq (Current-Profile).FireRateRpm -and $ShotIntervalOutput.Text -eq '—') 'clearing RPM removes saved value'
 $FireRateInput.Text='900'
 Draw-Curve
 $presentationProfile=Current-Profile
 $behaviorBefore=@{Standing=$presentationProfile.Standing;Crouching=$presentationProfile.Crouching;Rpm=$presentationProfile.FireRateRpm;Calibration=$library} | ConvertTo-Json -Depth 12 -Compress
 $catalog=@(Get-AttachmentCatalog)
 Assert ((Test-Path -LiteralPath (Join-Path $testRoot 'data\Wardogs\attachments')) -and (Test-Path -LiteralPath (Join-Path $testRoot 'data\Wardogs\weapons'))) 'game initialization creates named parent and both library folders'
 Assert (!(Test-Path -LiteralPath (Join-Path $testRoot 'data\attachments'))) 'legacy global attachments move into Wardogs folder without duplicate library'
 Assert ((Get-GameFolderName 'A/B:Test') -eq 'A_B_Test' -and (Get-GameFolderName 'icons') -eq '_icons') 'game folder names sanitize invalid characters and protect shared directories'
 $weaponsCatalog=@(Get-GameAssetCatalog 'weapons')
 Assert ($weaponsCatalog.Count -eq 38 -and @($weaponsCatalog | Where-Object { $null -ne $_.Image }).Count -eq 38) 'all 38 downloaded weapons have local previews'
 $weaponPicker=New-AttachmentPicker 'weapons'
 Assert ($weaponPicker.FindName('Choices').Items.Count -eq 38 -and $weaponPicker.FindName('Choices').SelectionMode -eq 'Single') 'weapon picker uses active game library and single selection'
 $weaponPicker.Close()
 Set-OverviewWeaponImage 'm4'
 Assert ((Current-Profile).WeaponImage -eq 'Wardogs/weapons/previews/m4.png' -and $null -ne $WeaponOverviewImage.Source) 'downloaded weapon image can be selected and saved'
 $originalGameId=$state.ActiveGameId
 $originalWeaponId=$state.ActiveId
 Select-Game 'other-game'
 Assert (@(Get-AttachmentCatalog).Count -eq 0 -and @(Get-GameAssetCatalog 'weapons').Count -eq 0) 'another game cannot select Wardogs attachments or weapons'
 Assert-Throws { Set-OverviewWeaponImage 'm4' } 'cross-game weapon image selection rejected'
 Assert-Throws { Add-OverviewAttachments @($catalog[0].Id) } 'cross-game attachment selection rejected'
 $renameGame=Current-Game; $previousFolder=$renameGame.AssetFolder
 Copy-Item -LiteralPath $iconFile -Destination (Join-Path $testRoot 'data\Other\weapons\custom.png')
 $renameProfile=Current-Profile
 Save-WeaponOverview $renameProfile @() 'Other/weapons/custom.png'
 Assert (@(Get-GameAssetCatalog 'weapons').Count -eq 1) 'locally added image appears only in its game library'
 $renameGame.Name='Other renamed'; $null=Initialize-GameFolders $renameGame
 Assert ((Test-Path -LiteralPath (Join-Path $testRoot 'data\Other renamed\weapons')) -and !(Test-Path -LiteralPath (Join-Path (Join-Path $testRoot 'data') $previousFolder))) 'renaming game moves its folders without duplicate old directory'
 Assert ($renameProfile.WeaponImage -eq 'Other renamed/weapons/custom.png' -and $null -ne (Get-OverviewImage $renameProfile.WeaponImage)) 'rename updates existing weapon image references'
 $renameGame.Name='Other'; $null=Initialize-GameFolders $renameGame
 Select-Game $originalGameId
 Set-ActiveWeapon $originalWeaponId
 $behaviorBefore=@{Standing=$presentationProfile.Standing;Crouching=$presentationProfile.Crouching;Rpm=$presentationProfile.FireRateRpm;Calibration=$library} | ConvertTo-Json -Depth 12 -Compress
 Assert ($catalog.Count -eq 138 -and @($catalog | Where-Object { $null -ne $_.Image }).Count -eq 138) ('all downloaded attachments have offline WPF-compatible previews: catalog='+$catalog.Count+' images='+@($catalog | Where-Object { $null -ne $_.Image }).Count)
 Add-OverviewAttachments @($catalog[0].Id,$catalog[1].Id,$catalog[2].Id)
 Assert ($WeaponAttachmentList.Items.Count -eq 3 -and (Current-Profile).Attachments[0] -eq $catalog[0].Id) 'attachments added to weapon in selected order'
 Assert ((($WeaponAttachmentList.Items | ForEach-Object Position) -join ',') -eq '01,02,03') 'weapon card numbers attachments in display order'
 $workbenchProfile=Current-Profile;$savedAttachments=@($workbenchProfile.Attachments)
 try{
  foreach($width in @(1000,1440,1800)){
   $emptyHeight=0
   foreach($count in @(0,3,12)){
    $workbenchProfile.Attachments=@($catalog | Select-Object -First $count | ForEach-Object Id)
    Refresh-WeaponOverview
    $root.Measure([Windows.Size]::new($width,1180));$root.Arrange([Windows.Rect]::new(0,0,$width,1180));$root.UpdateLayout()
    $listScroll=@(Find-Visual $WeaponAttachmentList ([Windows.Controls.ScrollViewer]))[0]
    Assert ($listScroll.ScrollableHeight -le 1) ('all attachments fit without inner scrolling: '+$count+' at '+$width)
    if($count -eq 0){$emptyHeight=$WeaponCard.ActualHeight;continue}
    $last=$WeaponAttachmentList.ItemContainerGenerator.ContainerFromIndex($count-1)
    Assert ($null -ne $last -and $last.TranslatePoint([Windows.Point]::new(0,$last.ActualHeight),$WeaponCard).Y -le $WeaponCard.ActualHeight) ('last attachment lies inside growing card: '+$count+' at '+$width)
    if($count -eq 12){Assert ($WeaponCard.ActualHeight -gt $emptyHeight+100) ('card expands for long attachment lists at '+$width)}
   }
  }
 }finally{$workbenchProfile.Attachments=$savedAttachments;Refresh-WeaponOverview}
 $WeaponAttachmentList.SelectedIndex=2; Click $AttachmentLeft
 Assert ((Current-Profile).Attachments[1] -eq $catalog[2].Id -and $WeaponAttachmentList.SelectedIndex -eq 1) 'left button changes order and keeps selected attachment'
 Click $AttachmentRight
 Assert ((Current-Profile).Attachments[2] -eq $catalog[2].Id) 'right button changes order'
 Click $RemoveWeaponAttachment
 Assert ($WeaponAttachmentList.Items.Count -eq 2) 'remove button deletes only selected attachment'
 $presentationDisk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 $savedPresentation=@($presentationDisk.Profiles | Where-Object Id -eq $presentationProfile.Id)[0]
 Assert ($savedPresentation.Attachments.Count -eq 2 -and $savedPresentation.Attachments[1] -eq $catalog[1].Id) 'attachment order persists in weapon profile'
 $behaviorAfter=@{Standing=$presentationProfile.Standing;Crouching=$presentationProfile.Crouching;Rpm=$presentationProfile.FireRateRpm;Calibration=$library} | ConvertTo-Json -Depth 12 -Compress
 Assert ($behaviorBefore -eq $behaviorAfter) 'presentation changes preserve recoil, calibration and RPM'
 Set-ActiveWeapon $rpmOtherId
 Assert ($WeaponAttachmentList.Items.Count -eq 0) 'other weapon has independent attachment overview'
 Set-ActiveWeapon $presentationProfile.Id
 Assert ($WeaponAttachmentList.Items.Count -eq 2) 'returning to weapon restores overview'
 $activeForDraftTest=$state.ActiveId
 $savedWeaponPicker=(Get-Item Function:New-AttachmentPicker).ScriptBlock
 $originalConfirmWeaponDeletion=(Get-Item Function:Confirm-WeaponProfileDeletion).ScriptBlock
 function Invoke-WeaponTileMenu([string]$id,[string]$action) {
  $root=$window.Content
  $root.Measure([Windows.Size]::new(1180,1000));$root.Arrange([Windows.Rect]::new(0,0,1180,1000));$root.UpdateLayout()
  $item=@($ProfileList.Items | Where-Object Id -eq $id)[0]
  $tile=$ProfileList.ItemContainerGenerator.ContainerFromItem($item)
  Assert ($tile -and $tile.ContextMenu -eq $script:weaponTileMenu) 'weapon tile exposes its context menu'
  $script:weaponTileMenu.PlacementTarget=$tile
  $script:weaponTileMenu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
  $script:weaponTileMenu.PlacementTarget=$null
  $entry=@($script:weaponTileMenu.Items | Where-Object Tag -eq $action)[0]
  $entry.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
 }
 try {
  function New-AttachmentPicker([string]$kind='attachments') {
   $picker=& $savedWeaponPicker $kind
   $picker.Add_Loaded({
    $choices=$this.FindName('Choices')
    if (!$choices.Items.Count) { $this.Close(); return }
    $choices.SelectedIndex=0
    Click ($this.FindName('Accept'))
   })
   return $picker
  }
  Click $AddProfile
  $NewProfileName.Text='Test Werkbank'
  Click $CreateProfile
  $temporaryProfile=(Current-Profile).Id
  Assert ((Current-Profile).Name -eq 'Test Werkbank') 'new weapon profile created from the card'
  Click $AddWeaponAttachment
  Assert ($NewWeaponForm.Visibility -eq 'Collapsed' -and (Current-Profile).Attachments.Count -eq 1) 'attachment picker saves directly without opening the profile form'
  $FireRateInput.Text='800'
  Assert ((Current-Profile).FireRateRpm -eq 800 -and $ShotIntervalOutput.Text -eq '75') 'fire rate still saves and calculates from the card'
  Invoke-WeaponTileMenu $temporaryProfile 'Edit'
  Assert ($null -eq $window.FindName('DraftFireRate') -and $null -eq $window.FindName('DraftWeaponAttachments')) 'profile form has no fire rate or attachment controls'
  $NewProfileName.Text='Ungespeichert'
  $FireRateInput.Text='750'
  Click $CancelProfile
  Assert ((Current-Profile).Name -eq 'Test Werkbank' -and (Current-Profile).FireRateRpm -eq 750) 'cancel discards the profile draft but leaves independently saved fire rate'
  $curveBefore=(Current-Profile).Standing | ConvertTo-Json -Compress
  $attachmentsBefore=(Current-Profile).Attachments -join ','
  Invoke-WeaponTileMenu $temporaryProfile 'Edit'
  $NewProfileName.Text='Werkbank geändert'
  Click $DraftWeaponImage
  $chosenImage=$script:weaponDraft.Image.RelativePath
  Assert ($chosenImage -and !(Current-Profile).WeaponImage) 'weapon image is selected in profile editor and staged until save'
  Click $CreateProfile
  Assert ((Current-Profile).Id -eq $temporaryProfile -and (Current-Profile).Name -eq 'Werkbank geändert' -and (Current-Profile).WeaponImage -eq $chosenImage) 'editor changes name and image on the existing profile'
  Assert ($ProfileList.SelectedItem.Name -eq 'Werkbank geändert' -and $ProfileList.SelectedItem.Image -and $ProfileList.SelectedValue -eq $temporaryProfile) 'active tile updates its thumbnail and name after editing'
  Assert ((Current-Profile).FireRateRpm -eq 750 -and ((Current-Profile).Attachments -join ',') -eq $attachmentsBefore) 'profile save preserves separately edited attachments and RPM'
  Assert (((Current-Profile).Standing | ConvertTo-Json -Compress) -eq $curveBefore) 'editing profile does not change recoil curves'
  $ProfileList.SelectedValue=$activeForDraftTest
  Invoke-WeaponTileMenu $temporaryProfile 'Edit'
  Assert ($script:weaponDraft.ProfileId -eq $temporaryProfile -and $NewProfileName.Text -eq 'Werkbank geändert') 'editing targets the right-clicked tile even when a different profile is active'
  Assert ($RecoilTab.IsSelected -and $WeaponCard.Visibility -eq 'Visible' -and $WeaponManagement.Content -eq $NewWeaponForm) 'editing an existing profile remains inline in the card'
  $NewProfileName.Text='Werkbank umbenannt'
  Click $CreateProfile
  Assert ($state.ActiveId -eq $activeForDraftTest -and (@($state.Profiles | Where-Object Id -eq $temporaryProfile)[0]).Name -eq 'Werkbank umbenannt') 'editing another tile leaves the active profile selected'
  function Confirm-WeaponProfileDeletion($profile) {
   $script:testConfirmedWeaponId=$profile.Id
   return $script:testAcceptWeaponDeletion
  }
  $script:testAcceptWeaponDeletion=$false
  Invoke-WeaponTileMenu $temporaryProfile 'Delete'
  Assert ($script:testConfirmedWeaponId -eq $temporaryProfile -and $temporaryProfile -in $state.Profiles.Id) 'delete confirmation targets the clicked profile and cancel preserves it'
  $script:testAcceptWeaponDeletion=$true
  Invoke-WeaponTileMenu $temporaryProfile 'Delete'
  Assert ($temporaryProfile -notin $state.Profiles.Id -and $state.ActiveId -eq $activeForDraftTest) 'confirm removes the clicked profile and keeps the other selection'
  Assert (!$window.FindName('EditProfile') -and !$window.FindName('DeleteProfile')) 'separate edit and delete buttons were removed'
 } finally {
  Set-Item Function:New-AttachmentPicker $savedWeaponPicker
  Set-Item Function:Confirm-WeaponProfileDeletion $originalConfirmWeaponDeletion
  $ProfileList.SelectedItem=@($ProfileList.Items | Where-Object Id -eq $activeForDraftTest)[0]
  Close-NewWeaponForm
 }
 $attachmentPicker=New-AttachmentPicker
 Assert ($attachmentPicker.FindName('Choices').Items.Count -eq 138) 'picker lists full attachment catalog'
 $attachmentPicker.FindName('Search').Text='holographic'
 Assert ($attachmentPicker.FindName('Choices').Items.Count -eq 1) 'attachment search filters names'
 $attachmentPicker.Close()
 $overviewImagePath=Join-Path $testRoot 'data\overview-sample.png'
 Copy-Item -LiteralPath $iconFile -Destination $overviewImagePath
 Save-WeaponOverview (Current-Profile) @((Current-Profile).Attachments) 'overview-sample.png'
 Assert ($null -ne $WeaponOverviewImage.Source -and $WeaponImagePlaceholder.Visibility -eq [Windows.Visibility]::Collapsed) 'weapon image loads from portable profile reference'
 Save-WeaponOverview (Current-Profile) @((Current-Profile).Attachments) ''
 Assert (@($CurveCanvas.Children | Where-Object { $_ -is [Windows.Shapes.Polyline] }).Count -eq 1) 'spatial plot displays exactly one curve'
 Assert (@($CurveCanvas.Children | Where-Object { $_ -is [Windows.Shapes.Ellipse] }).Count -eq $script:curveRows.Count) 'plot shows only one endpoint per table row without origin marker'
 Assert (@($CurveCanvas.Children | Where-Object { $_ -is [Windows.Controls.TextBlock] -and $_.Text -like '*Vertikal (°)*' }).Count -eq 1 -and @($CurveCanvas.Children | Where-Object { $_ -is [Windows.Controls.TextBlock] -and $_.Text -like '*Horizontal (°)*' }).Count -eq 1) 'both spatial axes show degree units'
 foreach ($width in @(1000,1180,1500)) {
  $c.Vertical=$null; Refresh-Calibration
  $root.Measure([Windows.Size]::new($width,900)); $root.Arrange([Windows.Rect]::new(0,0,$width,900)); $root.UpdateLayout()
  $location=$CalibrationWarning.TranslatePoint([Windows.Point]::new($CalibrationWarning.ActualWidth/2,0),$root)
  $workspaceCenter=$ProfilesLayout.TranslatePoint([Windows.Point]::new($ProfilesLayout.ActualWidth/2,0),$root).X
  Assert ([Math]::Abs($location.X-$workspaceCenter) -lt 1) ('warning centered in workspace beside navigation at width '+$width)
  Assert ([object]::ReferenceEquals([Windows.LogicalTreeHelper]::GetParent($CalibrationWarning),$ProfilesLayout)) 'warning belongs to game profile layout'
  $withinProfile=$CalibrationWarning.TranslatePoint([Windows.Point]::new(0,0),$ProfilesLayout)
  Assert ($withinProfile.Y -ge 0 -and $withinProfile.Y+$CalibrationWarning.ActualHeight -le $ProfilesLayout.ActualHeight) ('warning stays inside profile area at width '+$width)
  $oldTitle=$GameTitle.Text; $oldActive=$ActiveWeapon.Text
  $GameTitle.Text='Ein sehr langer Spielname mit mehreren Wörtern'; $ActiveWeapon.Text='Aktiv: Ein sehr langer Spielname / Eine lange Waffenbezeichnung'
  $root.UpdateLayout()
  $identityRight=$GameIdentity.TranslatePoint([Windows.Point]::new($GameIdentity.ActualWidth,0),$root).X
  $actionsLeft=$GameActions.TranslatePoint([Windows.Point]::new(0,0),$root).X
  Assert ($identityRight -le $actionsLeft) ('long game heading does not overlap buttons at width '+$width)
  $identityBottom=$GameIdentity.TranslatePoint([Windows.Point]::new(0,$GameIdentity.ActualHeight),$GameHeader).Y
  $cardTop=$WeaponCard.TranslatePoint([Windows.Point]::new(0,0),$GameHeader).Y
  Assert ($cardTop -ge $identityBottom -and ($GameActions.Children | Where-Object { $_ -is [Windows.Controls.Button] }) -eq $OpenMapping) ('weapon card sits below the description and mappings button at width '+$width)
  $cardRight=$WeaponCard.TranslatePoint([Windows.Point]::new($WeaponCard.ActualWidth,0),$GameHeader).X
  Assert ($cardRight -le $GameHeader.ActualWidth+1 -and $FireRatePanel.ActualWidth -le $CardFireRateHost.ActualWidth+1) ('workbench and fire rate fit header at width '+$width)
  Assert ([Windows.Controls.Grid]::GetColumn($WeaponDetailPanel) -eq 2 -and [Windows.Controls.Grid]::GetColumnSpan($WeaponRack) -eq 1) ('weapon tiles sit beside the details at width '+$width)
  $rackListBottom=$ProfileList.TranslatePoint([Windows.Point]::new(0,$ProfileList.ActualHeight),$WeaponRack).Y
  $rackAddTop=$AddProfile.TranslatePoint([Windows.Point]::new(0,0),$WeaponRack).Y
  Assert ($rackAddTop -ge $rackListBottom -and $AddProfile.Content -is [Windows.Shapes.Path]) ('add icon is below the weapon list at width '+$width)
  $GameTitle.Text=$oldTitle; $ActiveWeapon.Text=$oldActive
 }

 if ($PreviewDirectory) {
  [IO.Directory]::CreateDirectory($PreviewDirectory) | Out-Null
  $mappingSurface=$MappingTab.Content
  $mappingSurface.Measure([Windows.Size]::new(850,800));$mappingSurface.Arrange([Windows.Rect]::new(0,0,850,800));$mappingSurface.UpdateLayout()
  $mappingBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(850,800,96,96,[Windows.Media.PixelFormats]::Pbgra32);$mappingBitmap.Render($mappingSurface)
  $mappingEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$mappingEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($mappingBitmap))
  $mappingStream=[IO.File]::Create((Join-Path $PreviewDirectory 'mapping-settings.png'));try{$mappingEncoder.Save($mappingStream)}finally{$mappingStream.Dispose()}
  $previewProfile=Current-Profile;$previewImage=$previewProfile.WeaponImage
  $previewProfile.WeaponImage='Wardogs/weapons/previews/m4.png';Refresh-WeaponOverview
  $root.Background=$window.Background;$ProfileDetailsScroll.ScrollToTop()
  $root.Measure([Windows.Size]::new(1800,1180));$root.Arrange([Windows.Rect]::new(0,0,1800,1180));$root.UpdateLayout()
  $cardBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1800,1180,96,96,[Windows.Media.PixelFormats]::Pbgra32);$cardBitmap.Render($root)
  $cardEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$cardEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($cardBitmap))
  $cardStream=[IO.File]::Create((Join-Path $PreviewDirectory 'weapon-workbench.png'));try{$cardEncoder.Save($cardStream)}finally{$cardStream.Dispose()}
  $previewProfile.WeaponImage=$previewImage;Refresh-WeaponOverview
  $root.Background=$window.Background
  $root.Measure([Windows.Size]::new(1440,1180));$root.Arrange([Windows.Rect]::new(0,0,1440,1180));$root.UpdateLayout()
  $sectionPoint=$StanceColumns.TranslatePoint([Windows.Point]::new(0,0),$ProfileDetailsScroll)
  $ProfileDetailsScroll.ScrollToVerticalOffset($ProfileDetailsScroll.VerticalOffset+$sectionPoint.Y)
  $root.UpdateLayout()
  $dualBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1440,1180,96,96,[Windows.Media.PixelFormats]::Pbgra32);$dualBitmap.Render($root)
  $dualEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$dualEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($dualBitmap))
  $dualStream=[IO.File]::Create((Join-Path $PreviewDirectory 'dual-stance.png'));try{$dualEncoder.Save($dualStream)}finally{$dualStream.Dispose()}
  $MainTabs.SelectedItem=$HotkeysTab
  $root.Background=$window.Background; $root.Measure([Windows.Size]::new(1180,900)); $root.Arrange([Windows.Rect]::new(0,0,1180,900)); $root.UpdateLayout()
  $hotkeysBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,900,96,96,[Windows.Media.PixelFormats]::Pbgra32); $hotkeysBitmap.Render($root)
  $hotkeysEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $hotkeysEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($hotkeysBitmap))
  $hotkeysStream=[IO.File]::Create((Join-Path $PreviewDirectory 'hotkeys.png')); try { $hotkeysEncoder.Save($hotkeysStream) } finally { $hotkeysStream.Dispose() }
  $MainTabs.SelectedItem=$ProfilesTab; $root.UpdateLayout()
  $weaponPreview=New-AttachmentPicker 'weapons'
  $weaponPreview.Content.Background=$weaponPreview.Background
  $weaponPreview.Content.Measure([Windows.Size]::new(720,560)); $weaponPreview.Content.Arrange([Windows.Rect]::new(0,0,720,560)); $weaponPreview.Content.UpdateLayout()
  $weaponBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(720,560,96,96,[Windows.Media.PixelFormats]::Pbgra32); $weaponBitmap.Render($weaponPreview.Content)
  $weaponEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $weaponEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($weaponBitmap))
  $weaponStream=[IO.File]::Create((Join-Path $PreviewDirectory 'weapons-library.png')); try { $weaponEncoder.Save($weaponStream) } finally { $weaponStream.Dispose() }
  $weaponPreview.Close()
  Draw-Curve
  $CurveCanvas.UpdateLayout()
  $chartBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$CurveCanvas.ActualWidth,[int]$CurveCanvas.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
  $chartBitmap.Render($CurveCanvas)
  $chartEncoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $chartEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($chartBitmap))
  $chartStream=[IO.File]::Create((Join-Path $PreviewDirectory 'curve-editor.png')); try { $chartEncoder.Save($chartStream) } finally { $chartStream.Dispose() }
  $root=$window.Content; $root.Background=$window.Background; $MainTabs.SelectedItem=$ProfilesTab
  foreach ($view in @('recoil','calibration','mapping')) {
   $GameTabs.SelectedItem=switch ($view) { 'recoil' { $RecoilTab }; 'calibration' { $CalibrationTab }; 'mapping' { $MappingTab } }
   $ProfileDetailsScroll.ScrollToTop()
   $root.Measure([Windows.Size]::new(1180,900)); $root.Arrange([Windows.Rect]::new(0,0,1180,900)); $root.UpdateLayout()
   [Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ContextIdle)
   $root.UpdateLayout()
   $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,900,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($root)
   $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
   $stream=[IO.File]::Create((Join-Path $PreviewDirectory ($view+'.png'))); try { $encoder.Save($stream) } finally { $stream.Dispose() }
   if ($view -eq 'recoil') {
    $scroll=$ProfileDetailsScroll; $scroll.ScrollToBottom(); $root.UpdateLayout()
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,900,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($root)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'recoil-table.png')); try { $encoder.Save($stream) } finally { $stream.Dispose() }
    $scroll.ScrollToTop(); $c.Vertical=$null; Refresh-Calibration; $root.UpdateLayout()
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1180,900,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($root)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'recoil-warning.png')); try { $encoder.Save($stream) } finally { $stream.Dispose() }
   }
  }
  $MainTabs.SelectedItem=$ProfilesTab; $GameTabs.SelectedItem=$RecoilTab; Click $AddProfile
  $root.Measure([Windows.Size]::new(1000,900)); $root.Arrange([Windows.Rect]::new(0,0,1000,900)); $root.UpdateLayout()
  $fieldBottom=$NewProfileName.TranslatePoint([Windows.Point]::new(0,$NewProfileName.ActualHeight),$root).Y
  $createTop=$CreateProfile.TranslatePoint([Windows.Point]::new(0,0),$root).Y
  Assert ($fieldBottom -le $createTop) 'new weapon name field and actions do not overlap at minimum window width'
  $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(1000,900,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($root)
  $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
  $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'new-weapon.png')); try { $encoder.Save($stream) } finally { $stream.Dispose() }
  Click $CancelProfile
  $editDialog=New-GameEditorWindow (Current-Game)
  $dialogRoot=$editDialog.Content; $dialogRoot.Background=$editDialog.Background
  $dialogRoot.Measure([Windows.Size]::new(460,540)); $dialogRoot.Arrange([Windows.Rect]::new(0,0,460,540)); $dialogRoot.UpdateLayout()
  $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(460,540,96,96,[Windows.Media.PixelFormats]::Pbgra32); $bitmap.Render($dialogRoot)
  $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
  $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'game-editor.png')); try { $encoder.Save($stream) } finally { $stream.Dispose() }
  $editDialog.Close()
 }
 # Delete an isolated game with both shared and private presentation resources.
 $deletionGame=Current-Game; $deletionId=$deletionGame.Id
 $otherGame=@($state.Games | Where-Object Id -ne $deletionId)[0]
 $deleteIcon=Import-GameIcon $iconFile; $deletionGame.Icon=$deleteIcon
 $weaponDir=Join-Path $testRoot 'data\weapon-images'; [IO.Directory]::CreateDirectory($weaponDir) | Out-Null
 foreach ($file in @('private.png','shared.png','orphan.png')) { Copy-Item -LiteralPath $iconFile -Destination (Join-Path $weaponDir $file) }
 $deletedWeapons=@($state.Profiles | Where-Object GameId -eq $deletionId)
 $deletedWeapons[0] | Add-Member -NotePropertyName WeaponImage -NotePropertyValue 'weapon-images/private.png' -Force
 $deletedWeapons[1] | Add-Member -NotePropertyName WeaponImage -NotePropertyValue 'weapon-images/shared.png' -Force
 $survivingWeapon=@($state.Profiles | Where-Object GameId -eq $otherGame.Id)[0]
 $survivingWeapon | Add-Member -NotePropertyName WeaponImage -NotePropertyValue 'weapon-images/shared.png' -Force
 $survivingWeapon.CalibrationId=$deletionGame.CalibrationId
 $sharedCalibration=$deletionGame.CalibrationId
 $privateCalibration=New-Calibration 'Private deleted weapon'
 $library.Calibrations+=@($privateCalibration); $deletedWeapons[1].CalibrationId=$privateCalibration.Id
 $originalSaveState=${function:Save-State}
 function Save-State { throw 'Simulated write failure' }
 try {
  Assert-Throws { Remove-GameData $deletionId } 'failed save aborts game deletion'
  Assert (@($state.Games | Where-Object Id -eq $deletionId).Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $weaponDir 'private.png'))) 'failed deletion preserves model and image files'
 } finally { ${function:Save-State}=$originalSaveState }
 $originalConfirmGameDeletion=(Get-Item Function:Confirm-GameProfileDeletion).ScriptBlock
 try {
  function Confirm-GameProfileDeletion($game) {
   $script:testGameDeleteId=$game.Id
   return $script:testAcceptGameDeletion
  }
  $script:testAcceptGameDeletion=$false
  Invoke-GameProfileMenu $otherGame.Id
  Assert ($script:testGameDeleteId -eq $otherGame.Id -and $otherGame.Id -in $state.Games.Id) 'right-click delete confirmation addresses the clicked game and cancel preserves it'
  $script:testAcceptGameDeletion=$true
  Invoke-GameProfileMenu $deletionId
  Assert ($script:testGameDeleteId -eq $deletionId) 'confirmed context action deletes the intended game'
 } finally { Set-Item Function:Confirm-GameProfileDeletion $originalConfirmGameDeletion }
 Invoke-GameProfileMenu $otherGame.Id -OpenOnly
 Assert (!$script:gameMenuDelete.IsEnabled -and !$window.FindName('DeleteGame')) 'last game cannot be deleted and the separate delete button is gone'
 Assert (@($state.Games | Where-Object Id -eq $deletionId).Count -eq 0 -and @($state.Profiles | Where-Object GameId -eq $deletionId).Count -eq 0) 'deletion removes game and all associated weapons'
 Assert (@($library.Calibrations | Where-Object Id -eq $privateCalibration.Id).Count -eq 0 -and @($library.Calibrations | Where-Object Id -eq $sharedCalibration).Count -eq 1) 'unused calibrations deleted while shared references survive'
 Assert ((Test-Path -LiteralPath (Join-Path (Join-Path $testRoot 'data') $deleteIcon)) -and !(Test-Path -LiteralPath (Join-Path $weaponDir 'private.png')) -and !(Test-Path -LiteralPath (Join-Path $weaponDir 'orphan.png'))) 'game icon remains reusable while unreferenced weapon images are removed'
 Assert ((Test-Path -LiteralPath (Join-Path $weaponDir 'shared.png')) -and (Test-Path -LiteralPath (Join-Path $testRoot 'data\Wardogs\attachments\sources.json'))) 'shared weapon image and common attachment library retained'
 $deletedDisk=Get-Content -LiteralPath $storage -Raw -Encoding UTF8 | ConvertFrom-Json
 $calibrationDisk=Get-Content -LiteralPath $calibrationStorage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert (@($deletedDisk.Games | Where-Object Id -eq $deletionId).Count -eq 0 -and @($deletedDisk.Profiles | Where-Object GameId -eq $deletionId).Count -eq 0 -and @($calibrationDisk.Calibrations | Where-Object Id -eq $privateCalibration.Id).Count -eq 0) 'configuration files persist complete game deletion'
 Assert ($state.ActiveGameId -eq $otherGame.Id -and (Current-Profile).GameId -eq $otherGame.Id) 'deletion selects remaining game and valid active weapon'
 Assert-Throws { Remove-GameData $otherGame.Id } 'last game remains protected'
 $reusedIconDialog=New-GameEditorWindow $null
 Assert (@($reusedIconDialog.FindName('ExistingIcons').Items | Where-Object Icon -eq $deleteIcon).Count -eq 0) 'deleted game icon is not shared with new games'
 $reusedIconDialog.Close()
 # Recording uses routed WPF events and a pure mouse decoder, never SendInput.
 $savedStanding=@($state.StandingKeys);$savedCrouching=@($state.CrouchingKeys)
 $savedStance=$script:stance;$savedStanceLabel=$ActiveStance.Text
 $script:testGameForeground=$false
 [MouseNative]::TrackKeyboardKey(32,$false);$null=[MouseNative]::DrainInputEvents()
 [MouseNative]::TrackKeyboardKey(32,$true,$false)
 Assert ([MouseNative]::DrainInputEvents().Count -eq 0) 'key pressed outside game is never queued for delayed stance execution'
 [MouseNative]::TrackKeyboardKey(32,$false)
 $state.StandingKeys=@('Space');$script:stance='Crouching'
 Update-StanceHotkeys @{32=$true} $false
 Assert ($script:stance -eq 'Crouching' -and !(Test-RecoilOutputAllowed)) 'outside game both global stance hotkeys and recoil are blocked'
 Invoke-GameProfileMenu $state.ActiveGameId 'Calibrate';Toggle-Measurement
 Assert (!$script:measuring) 'F8 cannot begin calibration outside assigned game'
 $GameTabs.SelectedItem=$RecoilTab;$script:testGameForeground=$true
 $state.StandingKeys=$savedStanding;$script:stance=$savedStance
 $savedMappings=ConvertTo-Json -InputObject @((Current-Game).Mappings) -Depth 12
 try {
  Assert ($AddStandingHotkey -and $AddCrouchingHotkey) 'both global stances offer recording buttons'
  $state.StandingKeys=@('Shift');$state.CrouchingKeys=@('C')
  $script:stance='Crouching';[MouseNative]::TrackButton(2,$true)
  Update-StanceHotkeys @{16=$true} $false
  Assert ($script:stance -eq 'Crouching') 'right mouse blocks Shift assigned to standing'
  $script:stance='Standing';Update-StanceHotkeys @{16=$true;67=$true} $false
  Assert ($script:stance -eq 'Crouching') 'other stance hotkeys still work while right mouse is held'
  $state.StandingKeys=@('Space');$state.CrouchingKeys=@('Shift');$script:stance='Standing'
  Update-StanceHotkeys @{16=$true} $false
  Assert ($script:stance -eq 'Standing') 'right mouse also blocks Shift assigned to crouching'
  [MouseNative]::TrackButton(2,$false);Update-StanceHotkeys @{16=$true} $false
  Assert ($script:stance -eq 'Crouching') 'Shift selects its stance normally when right mouse is released'
  foreach($side in @(160,161)){
   [MouseNative]::DrainInputEvents()|Out-Null;$script:stance='Standing'
   [MouseNative]::TrackButton(2,$true);[MouseNative]::TrackKeyboardKey($side,$true)
   [MouseNative]::TrackButton(2,$false)
   $press=@{};foreach($code in [MouseNative]::DrainInputEvents()){$press[$code]=$true}
   Update-StanceHotkeys $press $false
   Assert ($script:stance -eq 'Standing' -and !$press[16]) ('Shift pressed with RMB is not applied later when RMB is released: '+$side)
   [MouseNative]::TrackKeyboardKey($side,$true)
   Assert (@([MouseNative]::DrainInputEvents()).Count -eq 0) ('holding blocked Shift cannot retrigger via repeat: '+$side)
   [MouseNative]::TrackKeyboardKey($side,$false);[MouseNative]::TrackKeyboardKey($side,$true)
   $press=@{};foreach($code in [MouseNative]::DrainInputEvents()){$press[$code]=$true};Update-StanceHotkeys $press $false
   Assert ($script:stance -eq 'Crouching') ('fresh Shift press without RMB works: '+$side)
   [MouseNative]::TrackKeyboardKey($side,$false)
  }
  [MouseNative]::TrackButton(2,$true);[MouseNative]::TrackKeyboardKey(160,$true);[MouseNative]::TrackKeyboardKey(161,$true)
  [MouseNative]::TrackKeyboardKey(161,$false);[MouseNative]::TrackButton(2,$false);[MouseNative]::TrackKeyboardKey(160,$true)
  $press=@{};foreach($code in [MouseNative]::DrainInputEvents()){$press[$code]=$true}
  Assert (!$press[16]) 'releasing one of two Shift keys does not rearm blocked Shift'
  [MouseNative]::TrackKeyboardKey(160,$false)
  $state.StandingKeys=$savedStanding;$state.CrouchingKeys=$savedCrouching
  $script:stance=$savedStance;$ActiveStance.Text=$savedStanceLabel
  Assert ((Get-CapturedKeyName 160) -eq 'Shift' -and (Get-CapturedKeyName 163) -eq 'Ctrl') 'recorded modifiers keep existing generic semantics'
  Assert-Throws {Get-CapturedKeyName 119} 'recording rejects reserved F8'
  Add-CapturedHotkey 'Standing' 'MouseX1'
  Add-CapturedHotkey 'Standing' 'MouseX1'
  $diskKeys=Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert (@($diskKeys.StandingKeys | Where-Object {$_ -eq 'MouseX1'}).Count -eq 1) 'recorded mouse hotkey saves globally without duplication'
  Assert-Throws {Add-CapturedHotkey 'Crouching' 'MouseX1'} 'same input cannot select both stances'
  $script:stance='Crouching';[MouseNative]::TrackButton(5,$true)
  $press=@{};foreach($code in [MouseNative]::DrainInputEvents()){$press[$code]=$true}
  Update-StanceHotkeys $press $false
  Assert ($script:stance -eq 'Standing') 'global mouse button selects its configured stance'
  [MouseNative]::TrackButton(5,$true)
  Assert (@([MouseNative]::DrainInputEvents()).Count -eq 0) 'held mouse button does not repeat'
  [MouseNative]::TrackButton(5,$false)
  $script:capturingHotkey=$true;$script:stance='Crouching'
  Update-StanceHotkeys @{5=$true} $false
  Assert ($script:stance -eq 'Crouching' -and !(Test-RecoilOutputAllowed)) 'recording blocks stance changes and recoil output'
  $script:capturingHotkey=$false
  foreach($case in @(@(513,514,0,1),@(516,517,0,2),@(519,520,0,4),@(523,524,65536,5),@(523,524,131072,6))) {
   $down=$false;$key=[MouseNative]::MouseButton($case[0],$case[2],[ref]$down)
   Assert ($key -eq $case[3] -and $down) 'native mouse press decoder handles every mouse button'
   $key=[MouseNative]::MouseButton($case[1],$case[2],[ref]$down)
   Assert ($key -eq $case[3] -and !$down) 'native mouse release decoder handles every mouse button'
  }
  $draft=[pscustomobject]@{Mode='Global';Stance='Standing';Key='';Armed=$false;Recording=$true;Timer=$null}
  $capture=New-KeyCaptureWindow $draft
  Set-CaptureCandidate $capture 120
  Assert ($draft.Key -eq '') 'recording waits for opener keys to be released'
  $draft.Armed=$true;Set-CaptureCandidate $capture 119
  Assert ($draft.Key -eq '' -and $draft.Recording -and $capture.FindName('CaptureHint').Text -match 'F8') 'reserved key remains unaccepted and recording stays open'
  Assert ($null -eq $capture.FindName('CaptureAccept') -and $null -eq $capture.FindName('CaptureRetry')) 'recording has no confirmation or retry step'
  if($PreviewDirectory) {
   $captureRoot=$capture.Content;$captureRoot.Background=$capture.Background
   $captureRoot.Measure([Windows.Size]::new(500,310));$captureRoot.Arrange([Windows.Rect]::new(0,0,500,310));$captureRoot.UpdateLayout()
   $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(500,310,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bitmap.Render($captureRoot)
   $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
   $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'key-capture.png'));try{$encoder.Save($stream)}finally{$stream.Dispose()}
  }
  Click ($capture.FindName('CaptureCancel'))
  Assert (!$draft.Timer.IsEnabled) 'cancel stops recording timer'
  $row=New-MappingRow 'G' 'H' $true $false;$script:mappingRows.Add($row)
  Set-CapturedMapping $row 'Input' 'MouseX2'
  Set-CapturedMapping $row 'Output' 'MouseRight'
  Assert ((Current-Game).Mappings[-1].Input -eq 'MouseX2' -and (Current-Game).Mappings[-1].Output -eq 'MouseRight') 'recorded mapping input and output both support mouse buttons'
  Assert-Throws {Set-CapturedMapping $row 'Output' 'MouseX2'} 'capture rejects identical mapping input and output'
  Assert ($row.Output -eq 'MouseRight') 'rejected mapping preserves saved output'
  $script:originalCaptureFactory=(Get-Item Function:New-KeyCaptureWindow).ScriptBlock
  try {
   function New-KeyCaptureWindow($draft) {
    $dialog=& $script:originalCaptureFactory $draft
    $dialog.Add_Loaded({
     $this.Tag.Armed=$true
     if($script:testCaptureMouse) {
      $args=[Windows.Input.MouseButtonEventArgs]::new([Windows.Input.Mouse]::PrimaryDevice,0,[Windows.Input.MouseButton]::Middle)
      $args.RoutedEvent=[Windows.Input.Mouse]::PreviewMouseDownEvent
     } else {
      $args=[Windows.Input.KeyEventArgs]::new([Windows.Input.Keyboard]::PrimaryDevice,[Windows.PresentationSource]::FromVisual($this),0,[Windows.Input.Key]::F9)
      $args.RoutedEvent=[Windows.Input.Keyboard]::PreviewKeyDownEvent
     }
     if ($script:testCaptureCombination) {
      Set-CaptureCandidate $this (Get-MouseCaptureCode ([Windows.Input.MouseButton]::Left)) ([Windows.Input.ModifierKeys]::Control)
     } else { $this.RaiseEvent($args) }
     $script:lastCaptureHint=$this.FindName('CaptureHint').Text
     $script:captureWasPaused=$script:capturingHotkey -and !(Test-RecoilOutputAllowed)
     $script:captureAutoClosed=![bool]$this.IsVisible
     if($this.IsVisible) {$this.Close()}
    })
    return $dialog
   }
   $script:testCaptureMouse=$false;$key=Show-KeyCapture 'Global' 'Standing'
   $diskKeys=Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($key -eq 'F9' -and $script:captureAutoClosed -and $script:captureWasPaused -and !$script:capturingHotkey -and 'F9' -in $diskKeys.StandingKeys) 'keyboard press saves global hotkey and closes modal recorder automatically'
   $script:testCaptureMouse=$true;$key=Show-KeyCapture 'Mapping' '' $row 'Input'
   $diskGame=(Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games | Where-Object Id -eq (Current-Game).Id
   Assert ($key -eq 'MouseMiddle' -and $script:captureAutoClosed -and !$script:capturingHotkey -and $diskGame.Mappings[-1].Input -eq 'MouseMiddle') 'mouse press saves mapping and closes modal recorder automatically'
   $script:testCaptureMouse=$false;$key=Show-KeyCapture 'Mapping' '' $row 'Output'
   Assert ($key -eq 'F9' -and $script:captureAutoClosed -and (Current-Game).Mappings[-1].Output -eq 'F9') 'mapping output is accepted automatically too'
   $script:testCaptureCombination=$true
   try { $key=Show-KeyCapture 'Mapping' '' $row 'Output' }
   finally { $script:testCaptureCombination=$false }
   $diskGame=(Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Games | Where-Object Id -eq (Current-Game).Id
   Assert ($key -eq 'Ctrl+MouseLeft' -and $script:captureAutoClosed -and $diskGame.Mappings[-1].Output -eq $key) 'captured shortcut closes the recorder and persists in the game profile'
   Assert (@($row.OutputChoices | Where-Object Key -eq 'Ctrl+MouseLeft')[0].Label -eq ('Strg + '+(Get-KeyDisplayName 'MouseLeft'))) 'shortcut is available as a readable game mapping output'
   $script:testCaptureMouse=$true;$key=Show-KeyCapture 'Autoclicker'
   $diskKeys=Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($key -eq 'MouseMiddle' -and $script:captureAutoClosed -and $diskKeys.AutoclickerKey -eq 'MouseMiddle') 'autoclicker captures and persists a mouse hotkey'
   $script:testCaptureMouse=$false;$key=Show-KeyCapture 'AnalogMovement'
   Assert ($key -eq 'F9' -and $script:captureAutoClosed -and 'F9' -in $state.AnalogMovement.SneakKeys -and 'Ctrl' -in $state.AnalogMovement.SneakKeys) 'analog capture adds the pressed key without replacing another assigned key'
   $scopeKey=Show-KeyCapture 'ScopeSwitch'
   Assert ($scopeKey -eq 'F9' -and $script:captureAutoClosed) 'scope recording accepts a physical key and closes immediately'
   $script:testCaptureMouse=$true
   Click $CaptureRecoilOverlayToggleKey
   $saved=Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json
   Assert ($script:captureAutoClosed -and $saved.RecoilOverlayToggleKey -eq 'MouseMiddle') 'new recoil overlay row records and saves a mouse hotkey'
   $script:testCaptureMouse=$false
   $originalSaveState=(Get-Item Function:Save-State).ScriptBlock
   try {
    function Save-State {throw 'Test: Speichern nicht möglich'}
    $key=Show-KeyCapture 'Global' 'Standing'
    Assert (!$key -and !$script:captureAutoClosed -and !$script:capturingHotkey -and $script:lastCaptureHint -like 'Test:*') 'failed save keeps recorder open with error instead of accepting input'
   } finally {Set-Item Function:Save-State $originalSaveState}
  } finally {Set-Item Function:New-KeyCaptureWindow $script:originalCaptureFactory}
 } finally {
  $script:capturingHotkey=$false;$state.StandingKeys=$savedStanding;$state.CrouchingKeys=$savedCrouching
  $StandingKeys.Text=Format-StanceKeyText $savedStanding
  $CrouchingKeys.Text=Format-StanceKeyText $savedCrouching
  $script:stance=$savedStance;$ActiveStance.Text=$savedStanceLabel
  (Current-Game).Mappings=@($savedMappings | ConvertFrom-Json);Refresh-Mapping;Save-State
 }

 $originalSendAutoclicker=(Get-Item Function:Send-AutoclickerButton).ScriptBlock
 $originalLeftAvailable=(Get-Item Function:Test-AutoclickerLeftAvailable).ScriptBlock
 $originalGameForeground=(Get-Item Function:Test-GameProcessForeground).ScriptBlock
 try {
  function Send-AutoclickerButton([bool]$down) {
   $script:autoclickerEvents.Add($down)
   $script:autoclickerDown=$down
   return $true
  }
  function Test-AutoclickerLeftAvailable { return $true }
  function Test-GameProcessForeground { return $true }
  $script:autoclickerEvents=[Collections.Generic.List[bool]]::new()
  $foreground=[IntPtr]123
  Set-AutoclickerKey 'F9'
  Assert-Throws { Set-AutoclickerKey 'MouseLeft' } 'autoclicker reserves its own output button'
  Update-Autoclicker @{120=$true} $false $foreground
  Assert ($script:autoclickerEvents.Count -eq 0) 'autoclicker ignores hotkey outside the configured game'
  [MouseNative]::TrackButton(120,$true,$false)
  Update-Autoclicker @{120=$true} $true $foreground
  Assert ($script:autoclickerDown -and $AutoclickerState.Text -eq 'Ein' -and $script:autoclickerTimer.Interval.TotalMilliseconds -eq 50 -and $script:autoclickerTimer.IsEnabled) 'first press switches autoclicker on and starts a 50 ms down phase'
  [MouseNative]::TrackButton(120,$false,$false)
  Update-Autoclicker @{} $true $foreground
  Invoke-AutoclickerPhase $foreground
  Assert (!$script:autoclickerDown -and $script:autoclickerTimer.IsEnabled) 'releasing the hotkey allows click up and leaves autoclicker enabled'
  Invoke-AutoclickerPhase $foreground
  Assert (($script:autoclickerEvents -join ',') -eq 'True,False,True') 'autoclicker repeats after 50 ms pause with no key held'
  Update-Autoclicker @{120=$true} $true $foreground
  Assert (($script:autoclickerEvents -join ',') -eq 'True,False,True,False' -and !$script:autoclickerTimer.IsEnabled -and $AutoclickerState.Text -eq 'Aus') 'second press switches off and releases any current click'
  Update-Autoclicker @{120=$true} $true $foreground
  Update-Autoclicker @{} $false ([IntPtr]456)
  Update-Autoclicker @{} $true $foreground
  Assert (($script:autoclickerEvents -join ',') -eq 'True,False,True,False,True,False' -and !$script:autoclickerTimer.IsEnabled -and $AutoclickerState.Text -eq 'Aus') 'focus loss releases the click and returning requires a new toggle'
  [MouseNative]::TrackButton(2,$true,$false)
  [MouseNative]::TrackButton(16,$true)
  $aimingEvents=[MouseNative]::DrainInputEvents()
  Assert (16 -notin $aimingEvents -and [MouseNative]::ShiftPressedWhileAiming -in $aimingEvents) 'Shift while aiming is available for the autoclicker but remains ignored by stance hotkeys'
  [MouseNative]::TrackButton(16,$false,$false)
  [MouseNative]::TrackButton(2,$false,$false)
  Update-Autoclicker @{120=$true} $true $foreground
  Click $RemoveAutoclickerKey
  Assert (!$state.AutoclickerKey -and !$RemoveAutoclickerKey.IsEnabled) 'autoclicker can be turned off by removing the key'
 } finally {
  [MouseNative]::TrackButton(2,$false,$false)
  [MouseNative]::TrackButton(16,$false,$false)
  [MouseNative]::TrackButton(120,$false,$false)
  Stop-Autoclicker
  Set-Item Function:Send-AutoclickerButton $originalSendAutoclicker
  Set-Item Function:Test-AutoclickerLeftAvailable $originalLeftAvailable
  Set-Item Function:Test-GameProcessForeground $originalGameForeground
 }

 Assert ($null -eq $window.FindName('SelectStanding') -and $null -eq $window.FindName('SelectCrouching')) 'stance edit buttons removed'
 Assert ($StandingSection.Visibility -eq 'Visible' -and $CrouchingSection.Visibility -eq 'Visible') 'both stance sections are visible together'
 Assert (([Windows.Controls.Panel]$RandomSpeedInput.Parent.Parent).TranslatePoint([Windows.Point]::new(0,0),$root).Y -le $StanceColumns.TranslatePoint([Windows.Point]::new(0,0),$root).Y) 'shared randomization remains above both stance sections'
 $baseTable=(Current-Profile).Standing | ConvertTo-Json -Depth 10 -Compress
 $RandomSpeedInput.Text='3'; $RandomAngleInput.Text='2'; $RandomDurationInput.Text='10'
 $savedRandom=(Get-Content $storage -Raw -Encoding UTF8 | ConvertFrom-Json).Profiles | Where-Object Id -eq $state.ActiveId
 Assert ($savedRandom.Randomization.Speed -eq 3 -and $savedRandom.Randomization.Angle -eq 2 -and $savedRandom.Randomization.DurationMs -eq 10) 'three shared randomization columns saved for weapon'

 Assert ($RandomSpeedInput.Text -eq '3') 'randomization is shared between stances'

 Assert ($RandomSpeedInput.Text -eq '3' -and ((Current-Profile).Standing | ConvertTo-Json -Depth 10 -Compress) -eq $baseTable) 'changing stance restores randomization and preserves basis table'
 $RandomSpeedInput.Text='0,05'
 Assert ($script:randomInputInvalid -and !(Test-RecoilOutputAllowed) -and (Current-Profile).Randomization.Speed -eq 3) 'invalid ranges block playback and retain saved values'
 $RandomSpeedInput.Text='0,1'; $RandomAngleInput.Text='0,1'; $RandomDurationInput.Text='10'
 $notes=Get-ReleaseNotes
 Assert ($script:appVersion -eq $notes.Version -and $BrandLogoButton.ToolTip -match [regex]::Escape($notes.Version)) 'installed version shown on logo tooltip'
 $changelog=New-ChangelogWindow
 Assert ($changelog.FindName('CurrentVersion').Text -eq ('Installierte Version: '+$notes.Version) -and $changelog.FindName('Releases').Children.Count -eq $notes.Releases.Count) 'changelog displays current version and all releases'
 Assert ($changelog.FindName('Releases').Children[0].Children.Count -eq ($notes.Releases[0].Changes.Count+1)) 'changelog includes each release change'
 $updateButton=$changelog.FindName('OpenAutoUpdate')
 Assert ($null -eq $window.FindName('OpenAutoUpdate') -and $updateButton.IsEnabled) 'update button is available in the changelog instead of the main window'
 $AutoUpdateStatus.Text='Test: Update-Prüfung läuft'
 Assert ($changelog.FindName('ChangelogUpdateStatus').Text -eq $AutoUpdateStatus.Text) 'changelog mirrors the live update status'
 $originalAutoUpdateOptions=(Get-Item Function:Show-AutoUpdateOptions).ScriptBlock
 try {
  function Show-AutoUpdateOptions($owner) { $script:updateDialogOwner=$owner }
  Click $updateButton
  Assert ($script:updateDialogOwner -eq $changelog) 'the moved button starts the update action from the changelog'
 } finally { Set-Item Function:Show-AutoUpdateOptions $originalAutoUpdateOptions }
 Click ($changelog.FindName('CloseChangelog'))
 Assert (!$script:changelogUpdateButton) 'closing the changelog releases the update button reference'
 $script:changelogOpen=$true
 Assert (!(Test-RecoilOutputAllowed)) 'changelog blocks mouse output'
 $script:changelogOpen=$false
 $originalShowChangelog=(Get-Item Function:Show-Changelog).ScriptBlock
 try {
  $script:changelogClicked=$false
  function Show-Changelog { $script:changelogClicked=$true }
  Click $BrandLogoButton
  Assert $script:changelogClicked 'logo button opens changelog'
 } finally { Set-Item Function:Show-Changelog $originalShowChangelog }
 $MainTabs.SelectedItem=$ProfilesTab; $GameTabs.SelectedItem=$RecoilTab
 # Route both phases as WPF does for a wheel input over nested controls.
 function Wheel-Over($element,[int]$delta){
  $preview=[Windows.Input.MouseWheelEventArgs]::new([Windows.Input.Mouse]::PrimaryDevice,[Environment]::TickCount,$delta)
  $preview.RoutedEvent=[Windows.Input.Mouse]::PreviewMouseWheelEvent;$element.RaiseEvent($preview)
  if(!$preview.Handled){
   $bubble=[Windows.Input.MouseWheelEventArgs]::new([Windows.Input.Mouse]::PrimaryDevice,[Environment]::TickCount,$delta)
   $bubble.RoutedEvent=[Windows.Input.Mouse]::MouseWheelEvent;$element.RaiseEvent($bubble)
  }
 }
 $scrollRoot=$window.Content
 $scrollRoot.Measure([Windows.Size]::new(1180,900));$scrollRoot.Arrange([Windows.Rect]::new(0,0,1180,900));$scrollRoot.UpdateLayout()
 $ProfileDetailsScroll.ScrollToTop();$scrollRoot.UpdateLayout()
 Wheel-Over $CurveLabel -120;$scrollRoot.UpdateLayout()
 Assert ($ProfileDetailsScroll.VerticalOffset -gt 0) 'wheel over recoil content below weapon card scrolls the entire game page'
 Wheel-Over $CurveLabel 120;$scrollRoot.UpdateLayout()
 Assert ($ProfileDetailsScroll.VerticalOffset -le 1) 'wheel over recoil content scrolls page upwards again'
 foreach($target in @($CurveCanvas,$CrouchingCurveCanvas,$RandomSpeedInput,$AddCurvePoint,$WeaponAttachmentList)){
  $ProfileDetailsScroll.ScrollToTop();$scrollRoot.UpdateLayout()
  Wheel-Over $target -120;$scrollRoot.UpdateLayout()
  Assert ($ProfileDetailsScroll.VerticalOffset -gt 0) ('page wheel works over '+$target.Name)
 }
 foreach($editor in $script:stanceEditors){
  $savedRows=@($editor.Rows)
  try{
   $editor.Rows.Clear();foreach($index in 1..30){$editor.Rows.Add([pscustomobject]@{Speed=5;Angle=180;DurationMs=100})}
   $scrollRoot.UpdateLayout()
   $tableScroll=@(Find-Visual $editor.Table ([Windows.Controls.ScrollViewer]))[0]
   $tableScroll.ScrollToTop();$ProfileDetailsScroll.ScrollToTop();$scrollRoot.UpdateLayout()
   Assert ($tableScroll.ScrollableHeight -gt 0) ($editor.Stance+' fixture has an independently scrollable table')
   $cell=$editor.Table.Columns[0].GetCellContent($editor.Table.Items[0])
   Wheel-Over $cell -120;$scrollRoot.UpdateLayout()
   Assert ($tableScroll.VerticalOffset -gt 0 -and $ProfileDetailsScroll.VerticalOffset -le 1) ($editor.Stance+' table keeps native wheel scrolling while it can move')
   $tableScroll.ScrollToBottom();$scrollRoot.UpdateLayout()
   $cell=$editor.Table.Columns[0].GetCellContent($editor.Table.Items[$editor.Table.Items.Count-1])
   Wheel-Over $cell -120;$scrollRoot.UpdateLayout()
   Assert ($ProfileDetailsScroll.VerticalOffset -gt 0) ($editor.Stance+' table hands wheel to page at bottom edge')
   $tableScroll.ScrollToTop();$ProfileDetailsScroll.ScrollToVerticalOffset(150);$scrollRoot.UpdateLayout()
   $before=$ProfileDetailsScroll.VerticalOffset
   $cell=$editor.Table.Columns[0].GetCellContent($editor.Table.Items[0])
   Wheel-Over $cell 120;$scrollRoot.UpdateLayout()
   Assert ($ProfileDetailsScroll.VerticalOffset -lt $before) ($editor.Stance+' table hands wheel to page at top edge')
  }finally{$editor.Rows.Clear();foreach($row in $savedRows){$editor.Rows.Add($row)}}
 }
 $sizing=Set-InitialWindowSize ([Windows.Rect]::new(0,0,3200,2400))
 Assert ($sizing.FitsWithoutScrolling -and $window.Width -le 3200 -and $window.Height -le 2400 -and [double]::IsPositiveInfinity($CurveTable.MaxHeight)) 'large monitor accommodates full profile content'
 $root=$window.Content
 $root.Measure([Windows.Size]::new($window.Width-16,$window.Height-40))
 $root.Arrange([Windows.Rect]::new(0,0,$window.Width-16,$window.Height-40)); $root.UpdateLayout()
 Assert ($ProfileDetailsScroll.ScrollableHeight -le 1) 'sized profile viewport displays full content without vertical scrolling'
 $sizing=Set-InitialWindowSize ([Windows.Rect]::new(-640,0,640,480))
 Assert (!$sizing.FitsWithoutScrolling -and $window.Width -le 640 -and $window.Height -le 480 -and $window.Left -ge -640 -and $window.Top -ge 0) 'small monitor remains within work area'
 Write-Output "PASS: $assertions assertions (games, migration, exclusive activation, calibration, icons, persistence, table and playback)."
} finally {
 if ($timer) { $timer.Stop() }; if ($window) { $window.Close() }
 $target=[IO.Path]::GetFullPath($testRoot)
 if ($target.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $target -Leaf) -like 'RecoilStudio.Tests-*') { Remove-Item -LiteralPath $target -Recurse -Force }
}
