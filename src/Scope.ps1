$script:activeScope=1
$script:sideScopeActive=$false
$script:scopeGameId=''
$script:scopeEditorIndex=0

function Test-SecondScopeEnabled($game) {
 return (Test-GameRecoilEnabled $game) -and [bool]$game.UseSecondScope
}

function Test-SideScopeEnabled($game) {
 return (Test-GameRecoilEnabled $game) -and [bool]$game.UseSideScope
}

function Get-ScopeCurveProperty([string]$stance,[int]$scope) {
 switch ($scope) {
  2 { return 'Scope2'+$stance }
  3 { return 'Side'+$stance }
  default { return $stance }
 }
}

function Get-ScopeCurve($profile,[string]$stance,[int]$scope) {
 $property=Get-ScopeCurveProperty $stance $scope
 if ($scope -ne 1 -and !$profile.$property) {
  return [pscustomobject]@{ Speed=0.0; Angle=180.0; DurationMs=100.0 }
 }
 return $profile.$property
}

function Get-ActiveScope {
 if ($script:scopeGameId -ne $script:state.ActiveGameId) { return 1 }
 if ($script:sideScopeActive -and (Test-SideScopeEnabled (Current-Game))) { return 3 }
 if ($script:activeScope -eq 2 -and (Test-SecondScopeEnabled (Current-Game))) { return 2 }
 return 1
}

function Get-ScopeOverlayMarker {
 switch (Get-ActiveScope) { 2 { return 'X2' } 3 { return 'Side' } default { return '' } }
}

function Get-OverlayWeaponName {
 $marker=Get-ScopeOverlayMarker
 if ($marker) { return $ProfileTitle.Text+' '+$marker }
 return $ProfileTitle.Text
}

function Refresh-ScopeStatus {
 $name=switch (Get-ActiveScope) { 2 { 'Scope V2' } 3 { 'Sidescope' } default { 'Scope' } }
 $ActiveScopeStatus.Text='Im Spiel aktiv: '+$name
}

function Show-ScopeCurveSelection {
 $script:scopeCurveButtons[$script:scopeEditorIndex].IsChecked=$true
}

function Sync-GameScope($game) {
 $hasSecond=Test-SecondScopeEnabled $game
 $hasSide=Test-SideScopeEnabled $game
 if ($script:scopeGameId -ne $game.Id) {
  $script:scopeGameId=[string]$game.Id
  $script:activeScope=1
  $script:sideScopeActive=$false
  $script:scopeEditorIndex=0
 }
 if (!$hasSecond) { $script:activeScope=1 }
 if (!$hasSide) { $script:sideScopeActive=$false }
 if (($script:scopeEditorIndex -eq 1 -and !$hasSecond) -or ($script:scopeEditorIndex -eq 2 -and !$hasSide)) {
  $script:scopeEditorIndex=0
 }
 $Scope2CurveButton.Visibility=if ($hasSecond) { 'Visible' } else { 'Collapsed' }
 $SideCurveButton.Visibility=if ($hasSide) { 'Visible' } else { 'Collapsed' }
 $ScopeCurveSettings.Visibility=if ($hasSecond -or $hasSide) { 'Visible' } else { 'Collapsed' }
 Show-ScopeCurveSelection
 Refresh-ScopeStatus
}

function Update-ScopeHotkey([int[]]$inputs,[bool]$gameActive,[bool]$typing) {
 if (!$inputs.Count -or !$gameActive -or $typing -or $script:capturingHotkey -or $script:measuring -or $script:changelogOpen) { return }
 $game=Current-Game
 $hasSecond=Test-SecondScopeEnabled $game
 $hasSide=Test-SideScopeEnabled $game
 if (!$hasSecond -and !$hasSide) { return }
 $sideCode=if ($hasSide) { $script:keyMap[[string]$game.SideScopeSwitchKey] }
 $secondCode=if ($hasSecond) { $script:keyMap[[string]$game.ScopeSwitchKey] }
 $aimOnly=$hasSecond -and [bool]$game.ResetScopeOnRightRelease
 $releaseCode=[MouseNative]::RightButtonReleased
 if ($aimOnly) {
  $rightHeld=[MouseNative]::IsButtonHeld(2)
  # Recover the state before the first queued mouse event.
  foreach ($code in $inputs) {
   if ($code -in @(2,$releaseCode)) {
    $rightHeld=$code -eq $releaseCode
    break
   }
  }
 }
 $changed=$false
 foreach ($eventCode in $inputs) {
  $code=if ($eventCode -eq [MouseNative]::ShiftPressedWhileAiming) { 16 } else { $eventCode }
  if ($code -eq 2) { $rightHeld=$true }
  if ($code -eq $releaseCode) {
   $rightHeld=$false
   if (!$aimOnly -or $script:activeScope -ne 2) { continue }
   $script:activeScope=1
  } elseif ($hasSide -and $code -eq $sideCode) {
   $script:sideScopeActive=!$script:sideScopeActive
  } elseif (!$script:sideScopeActive -and $hasSecond -and $code -eq $secondCode) {
   if ($aimOnly -and !$rightHeld) { continue }
   $script:activeScope=if ($script:activeScope -eq 2) { 1 } else { 2 }
  } else { continue }
  $changed=$true
 }
 if (!$changed) { return }
 Stop-Recoil 'Scope gewechselt · Maustaste loslassen'
 $script:recoilLatched=$true
 Refresh-ScopeStatus
}

function Initialize-ScopeUI {
 $script:scopeCurveButtons=@($Scope1CurveButton,$Scope2CurveButton,$SideCurveButton)
 for ($index=0; $index -lt $script:scopeCurveButtons.Count; $index++) {
  $button=$script:scopeCurveButtons[$index]
  $button.Tag=$index
  $button.Add_Click({
   param($sender,$eventArgs)
   if ($sender.Visibility -ne 'Visible' -or $sender.Tag -eq $script:scopeEditorIndex) { return }
   try { Commit-CurveTable } catch {
    Show-ScopeCurveSelection
    Notify-Error $_
    return
   }
   $script:scopeEditorIndex=$sender.Tag
   Show-ScopeCurveSelection
   $script:loadingCurve=$true
   try { Refresh-StanceEditors (Current-Profile) } finally { $script:loadingCurve=$false }
  })
 }
}

$script:gameScopeOptions=@(
 @{Toggle='UseSecondScopeInput'; Setting='UseSecondScope'; Panel='ScopeKeyPanel'; Label='ScopeKeyLabel'; Capture='CaptureScopeKey'; Key='ScopeSwitchKey'},
 @{Toggle='UseSideScopeInput'; Setting='UseSideScope'; Panel='SideScopeKeyPanel'; Label='SideScopeKeyLabel'; Capture='CaptureSideScopeKey'; Key='SideScopeSwitchKey'}
)

function Test-DistinctScopeKeys($dialog,[string]$keyProperty,[string]$value) {
 $other=$script:gameScopeOptions | Where-Object { $_.Key -ne $keyProperty }
 $selected=$script:gameScopeOptions | Where-Object { $_.Key -eq $keyProperty }
 $otherKey=[string]$dialog.Tag.($other.Key)
 if ($value -and $otherKey -and $dialog.FindName('UseRecoilInput').IsChecked -and
     $dialog.FindName($selected.Toggle).IsChecked -and $dialog.FindName($other.Toggle).IsChecked -and
     $script:keyMap[$value] -eq $script:keyMap[$otherKey]) {
  throw 'Scope V2 und Sidescope benötigen unterschiedliche Hotkeys.'
 }
}

function Refresh-GameScopeControls($dialog) {
 $showRecoil=[bool]$dialog.FindName('UseRecoilInput').IsChecked
 foreach ($option in $script:gameScopeOptions) {
  $checkbox=$dialog.FindName($option.Toggle)
  $checkbox.IsEnabled=$showRecoil
  $dialog.FindName($option.Panel).Visibility=if ($showRecoil -and $checkbox.IsChecked) { 'Visible' } else { 'Collapsed' }
  $key=[string]$dialog.Tag.($option.Key)
  $dialog.FindName($option.Label).Text=if ($key -and $script:keyMap.ContainsKey($key)) {
   Get-KeyDisplayName $key
  } else { 'Keine Taste zugewiesen' }
 }
}

function Initialize-GameScopeControls($dialog,$game) {
 $checkboxes=@($dialog.FindName('UseRecoilInput'))
 foreach ($option in $script:gameScopeOptions) {
  $checkbox=$dialog.FindName($option.Toggle)
  $checkbox.IsChecked=[bool]$game.($option.Setting)
  $checkboxes+=@($checkbox)
  $capture=$dialog.FindName($option.Capture)
  $capture.Tag=[pscustomobject]@{ Editor=$dialog; Key=$option.Key }
  $capture.Add_Click({
   param($sender,$eventArgs)
   $editor=$sender.Tag.Editor
   $property=$sender.Tag.Key
   try {
    $key=Show-KeyCapture 'ScopeSwitch' -owner ([Windows.Window]::GetWindow($sender))
    if ($key) {
     Test-DistinctScopeKeys $editor $property $key
     $editor.Tag.$property=$key
     $editor.FindName('ErrorLabel').Text=''
     Refresh-GameScopeControls $editor
    }
   } catch { $editor.FindName('ErrorLabel').Text=$_.Exception.Message }
  })
 }
 foreach ($checkbox in $checkboxes) {
  $checkbox.Tag=$dialog
  $checkbox.Add_Checked({ param($sender,$eventArgs) Refresh-GameScopeControls $sender.Tag })
  $checkbox.Add_Unchecked({ param($sender,$eventArgs) Refresh-GameScopeControls $sender.Tag })
 }
 Refresh-GameScopeControls $dialog
}
