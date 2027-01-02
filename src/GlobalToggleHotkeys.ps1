function Initialize-GlobalToggleHotkeys {
 $script:globalToggleHotkeys=[ordered]@{}
 foreach ($row in @(
  @{ Setting='MouseOutputToggleKey'; Title='Mausausgabe aktiv'; Control=$RecoilEnabled; KeyLabel=$MouseOutputToggleKeyLabel; Capture=$CaptureMouseOutputToggleKey; Remove=$RemoveMouseOutputToggleKey; Default=''; Code=0 }
  @{ Setting='StanceHotkeysToggleKey'; Title='Globale Haltungstasten aktiv'; Control=$HotkeysEnabled; KeyLabel=$StanceToggleKeyLabel; Capture=$CaptureStanceToggleKey; Remove=$RemoveStanceToggleKey; Default=''; Code=0 }
  @{ Setting='WeaponOverlayToggleKey'; Title='Mini-Overlay im Spiel aktiv'; Control=$WeaponOverlayEnabled; KeyLabel=$MiniOverlayToggleKeyLabel; Capture=$CaptureMiniOverlayToggleKey; Remove=$RemoveMiniOverlayToggleKey; Default=''; Code=0 }
  @{ Setting='RecoilOverlayToggleKey'; Title='Recoil-Overlay im Spiel aktiv'; Control=$RecoilOverlayEnabled; KeyLabel=$RecoilOverlayToggleKeyLabel; Capture=$CaptureRecoilOverlayToggleKey; Remove=$RemoveRecoilOverlayToggleKey; Default='F10'; Code=0 }
 )) {
  $setting=$row.Setting
  $saved=$script:state.PSObject.Properties[$setting]
  $key=if ($saved -and $null -ne $saved.Value) { [string]$saved.Value } else { $row.Default }
  if ($key -and (!$script:keyMap.ContainsKey($key))) { $key=$row.Default }
  $script:state | Add-Member -NotePropertyName $setting -NotePropertyValue $key -Force
  $script:globalToggleHotkeys[$setting]=$row
  $row.Capture.Tag=$setting
  $row.Remove.Tag=$setting
  $row.Capture.Add_Click({ try { $null=Show-KeyCapture 'GlobalToggle' -field $this.Tag } catch { Notify-Error $_ } })
  $row.Remove.Add_Click({ try { Set-GlobalToggleHotkey $this.Tag '' } catch { Notify-Error $_ } })
 }
 Refresh-GlobalToggleHotkeys
}

function Refresh-GlobalToggleHotkeys {
 foreach ($row in $script:globalToggleHotkeys.Values) {
  $key=[string]$script:state.($row.Setting)
  $row.Code=[int]$script:keyMap[$key]
  $row.KeyLabel.Text=if ($row.Code) { Get-KeyDisplayName $key } else { 'Kein Hotkey zugewiesen' }
  $row.Remove.IsEnabled=[bool]$row.Code
 }
}

function Set-GlobalToggleHotkey([string]$setting,[string]$key) {
 if ($key) { $key=Get-CapturedKeyName ([int]$script:keyMap[$key]) }
 $previous=$script:state.$setting
 $script:state.$setting=$key
 try { Save-State } catch { $script:state.$setting=$previous; throw }
 Refresh-GlobalToggleHotkeys
}

function Update-GlobalToggleHotkeys($pressed,[bool]$gameUsesRecoil=$true) {
 if ($script:capturingHotkey -or $script:changelogOpen) { return }
 foreach ($row in $script:globalToggleHotkeys.Values) {
  if (($gameUsesRecoil -or $row.Setting -eq 'WeaponOverlayToggleKey') -and $row.Code -and $pressed[$row.Code]) {
   $row.Control.IsChecked=!$row.Control.IsChecked
  }
 }
}
