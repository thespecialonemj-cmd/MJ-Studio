$script:analogNativeSource=@'
namespace RecoilStudio {
 public static class AnalogStick {
  [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Explicit, Size=16)]
  struct XInputState {
   [System.Runtime.InteropServices.FieldOffset(8)] public short LeftX;
   [System.Runtime.InteropServices.FieldOffset(10)] public short LeftY;
  }
  [System.Runtime.InteropServices.DllImport("xinput1_4.dll")]
  static extern uint XInputGetState(uint slot,out XInputState state);
  [System.Runtime.InteropServices.DllImport("user32.dll")]
  static extern uint SendInput(uint count,KeyboardMapping.Input[] inputs,int size);
  static readonly System.Collections.Generic.Dictionary<int,KeyboardMapping.Input> held=new System.Collections.Generic.Dictionary<int,KeyboardMapping.Input>();
  public static int[] ReadLeft(uint slot) {
   XInputState state;
   return XInputGetState(slot,out state)==0 ? new int[]{state.LeftX,state.LeftY} : null;
  }
  public static bool SendKey(int key,bool down) {
   KeyboardMapping.Input input;
   if(down || !held.TryGetValue(key,out input))input=KeyboardMapping.CreateInput(key,down);
   if(!down) {
    // Leave the key down if the user is still physically holding it.
    if(global::MouseNative.IsButtonHeld(key)){held.Remove(key);return true;}
    input.Data.Keyboard.Flags|=2u;
   }
   if(SendInput(1,new KeyboardMapping.Input[]{input},System.Runtime.InteropServices.Marshal.SizeOf(typeof(KeyboardMapping.Input)))!=1)return false;
   if(down)held[key]=input;else held.Remove(key);
   return true;
  }
 }
}
'@

$script:analogSectorHalfAngle=22.5

function Get-AnalogFrame([int]$x,[int]$y,[double]$sneakMaxPercent=50) {
 $horizontal=$x/$(if ($x -lt 0) { 32768.0 } else { 32767.0 })
 $vertical=$y/$(if ($y -lt 0) { 32768.0 } else { 32767.0 })
 $strength=[Math]::Min(1.0,[Math]::Sqrt($horizontal*$horizontal+$vertical*$vertical))
 $angle=([Math]::Atan2($horizontal,$vertical)*180.0/[Math]::PI+360.0)%360.0
 $keys=[int[]]@()
 $sector=-1
 if ($strength -ge 0.05) {
  $sector=[int]([Math]::Floor(($angle+$script:analogSectorHalfAngle)/(2*$script:analogSectorHalfAngle))%8)
  $keys=switch ($sector) {
   0 { 87 }; 1 { 87; 68 }; 2 { 68 }; 3 { 83; 68 }
   4 { 83 }; 5 { 83; 65 }; 6 { 65 }; 7 { 87; 65 }
  }
 }
 [pscustomobject]@{ Strength=$strength; Angle=$angle; Sector=$sector; Keys=@($keys); Sneak=($keys.Count -gt 0 -and $strength -le $sneakMaxPercent/100) }
}

function Read-AnalogLeftStick([int]$slot) { return ,([RecoilStudio.AnalogStick]::ReadLeft([uint32]$slot)) }
function Send-AnalogKey([int]$key,[bool]$down) { return [RecoilStudio.AnalogStick]::SendKey($key,$down) }

function Update-AnalogKeys([int[]]$desired) {
 $held=$script:analogKeysHeld
 for ($i=$held.Count-1; $i -ge 0; $i--) {
  $key=$held[$i]
  if (($key -notin $desired -or [MouseNative]::IsButtonHeld($key)) -and (Send-AnalogKey $key $false)) {
   $held.RemoveAt($i)
  }
 }
 # If Windows refused a key release, retry it before pressing a new direction.
 foreach ($key in $held) { if ($key -notin $desired) { return $false } }
 foreach ($key in $desired) {
  if ($key -notin $held -and ![MouseNative]::IsButtonHeld($key)) {
   if (!(Send-AnalogKey $key $true)) { return $false }
   $held.Add($key)
  }
 }
 return $true
}

function Stop-AnalogMovement {
 if ($script:analogKeysHeld.Count) { $null=Update-AnalogKeys @() }
 $script:analogTarget=[IntPtr]::Zero
 $script:analogSignalLossSince=$null
}

function Test-AnalogSneakKey([string]$key) {
 if (!$script:keyMap.ContainsKey($key) -or $script:keyMap[$key] -lt 8 -or $script:keyMap[$key] -in @(65,68,83,87,119)) {
  throw 'Wähle eine Tastaturtaste außer W, A, S, D oder F8.'
 }
}

function Save-AnalogSetting([string]$name,$value) {
 $previous=$script:state.AnalogMovement.$name
 if ($name -ne 'SneakKeys' -and $previous -eq $value) { return }
 $script:state.AnalogMovement.$name=$value
 try { Save-State } catch { $script:state.AnalogMovement.$name=$previous; throw }
 Stop-AnalogMovement
 if ($name -eq 'Enabled' -and !$value) { Reset-AnalogPreview }
}

function Refresh-AnalogSneakKeys([string]$selected=$AnalogSneakKeys.SelectedValue) {
 $AnalogSneakKeys.ItemsSource=@(foreach($key in $script:state.AnalogMovement.SneakKeys) {
  $label=Get-KeyDisplayName $key
  [RecoilStudio.MappingKeyChoice]::new($key,$label,$label)
 })
 $AnalogSneakKeys.SelectedValue=$selected
 $AnalogRemoveKey.IsEnabled=$null -ne $AnalogSneakKeys.SelectedItem
}

function Add-AnalogSneakKey([string]$key) {
 Test-AnalogSneakKey $key
 $keys=@($script:state.AnalogMovement.SneakKeys)
 if ($key -in $keys) { throw 'Diese Schleichtaste ist bereits zugewiesen.' }
 Save-AnalogSetting 'SneakKeys' ($keys+@($key))
 Refresh-AnalogSneakKeys $key
}

function Get-AnalogRadarPoint([double]$angle,[double]$radius) {
 $radians=$angle*[Math]::PI/180
 return [Windows.Point]::new(145+[Math]::Sin($radians)*$radius,145-[Math]::Cos($radians)*$radius)
}

function Set-AnalogRadarSneakMax([double]$maxPercent) {
 $radius=103*$maxPercent/100
 $AnalogRadarSneakRing.Width=$radius*2
 $AnalogRadarSneakRing.Height=$radius*2
 [Windows.Controls.Canvas]::SetLeft($AnalogRadarSneakRing,(145-$radius))
 [Windows.Controls.Canvas]::SetTop($AnalogRadarSneakRing,(145-$radius))
 $AnalogRadarZone.Text='Schleichbereich · 5–{0:0.##} %' -f $maxPercent
}

function Update-AnalogRadar($frame) {
 $sector=if ($null -eq $frame) { -1 } else { $frame.Sector }
 if ($script:analogRadarSector -ne $sector) {
  if ($script:analogRadarSector -ge 0) {
   $path=$script:analogRadarPaths[$script:analogRadarSector]
   $path.Fill=$script:analogRadarIdleBrush
   $script:analogRadarText[$script:analogRadarSector].Foreground=$script:analogRadarLabelBrush
  }
  if ($sector -ge 0) {
   $path=$script:analogRadarPaths[$sector]
   $path.Fill=$script:analogRadarActiveBrush
   $script:analogRadarText[$sector].Foreground=$script:analogRadarSelectedBrush
  }
  $script:analogRadarSector=$sector
 }
 $visibility=if ($null -eq $frame) { 'Collapsed' } else { 'Visible' }
 $AnalogRadarVector.Visibility=$visibility
 $AnalogRadarMarker.Visibility=$visibility
 $AnalogRadarZone.Foreground=if ($frame.Sneak) { $script:analogRadarSneakBrush } else { $script:analogRadarLabelBrush }
 if ($null -eq $frame) { return }
 $point=Get-AnalogRadarPoint $frame.Angle ($frame.Strength*103)
 $AnalogRadarVector.X2=$point.X; $AnalogRadarVector.Y2=$point.Y
 [Windows.Controls.Canvas]::SetLeft($AnalogRadarMarker,($point.X-6))
 [Windows.Controls.Canvas]::SetTop($AnalogRadarMarker,($point.Y-6))
}

function Reset-AnalogPreview {
 Update-AnalogRadar $null
 $AnalogInputStatus.Text='Analog-Funktion deaktiviert'
 $AnalogOutputStatus.Text='—'
 $AnalogModeStatus.Text='Vorschau pausiert'
}

function Initialize-AnalogRadar {
 $converter=[Windows.Media.BrushConverter]::new()
 $script:analogRadarIdleBrush=$converter.ConvertFromString('#263545')
 $script:analogRadarActiveBrush=$converter.ConvertFromString('#255C76')
 $script:analogRadarLabelBrush=$converter.ConvertFromString('#A4B4C9')
 $script:analogRadarSelectedBrush=$converter.ConvertFromString('#E7EDF7')
 $script:analogRadarSneakBrush=$converter.ConvertFromString('#89E4C6')
 $script:analogRadarSector=-1
 $halfAngle=$script:analogSectorHalfAngle
 $AnalogRadarTolerance.Text='±{0:0.##}°' -f $halfAngle
 $sectorBorder=$converter.ConvertFromString('#536479')
 $labels=@('W','W + D','D','S + D','S','S + A','A','W + A')
 $script:analogRadarPaths=@(for ($i=0; $i -lt $labels.Count; $i++) {
  $angle=$i*2*$halfAngle
  $geometry=[Windows.Media.StreamGeometry]::new()
  $context=$geometry.Open()
  try {
   $context.BeginFigure([Windows.Point]::new(145,145),$true,$true)
   $context.LineTo((Get-AnalogRadarPoint ($angle-$halfAngle) 103),$true,$false)
   $context.ArcTo((Get-AnalogRadarPoint ($angle+$halfAngle) 103),[Windows.Size]::new(103,103),0,$false,[Windows.Media.SweepDirection]::Clockwise,$true,$false)
  } finally { $context.Close() }
  $geometry.Freeze()
  $path=[Windows.Shapes.Path]::new()
  $path.Data=$geometry
  $path.Fill=$script:analogRadarIdleBrush
  $path.Stroke=$sectorBorder
  $path.StrokeThickness=0.75
  $null=$AnalogRadarSectors.Children.Add($path)
  $path
 })
 $script:analogRadarText=@(for ($i=0; $i -lt $labels.Count; $i++) {
  $position=Get-AnalogRadarPoint ($i*2*$halfAngle) 123
  $text=[Windows.Controls.TextBlock]::new()
  $text.Text=$labels[$i]; $text.Width=50; $text.FontSize=13
  $text.TextAlignment='Center'; $text.Foreground=$script:analogRadarLabelBrush
  [Windows.Controls.Canvas]::SetLeft($text,($position.X-25))
  [Windows.Controls.Canvas]::SetTop($text,($position.Y-9))
  $null=$AnalogRadarLabels.Children.Add($text)
  $text
 })
}

function Update-AnalogMovement([bool]$gameActive,[IntPtr]$foreground) {
 $settings=$script:state.AnalogMovement
 if (!$settings.Enabled) { return }
 $preview=$AnalogTab.IsSelected
 $allowed=$gameActive -and $foreground -ne [IntPtr]::Zero -and
  !$script:measuring -and !$script:capturingHotkey -and !$script:changelogOpen
 if (!$allowed -and !$preview -and !$script:analogKeysHeld.Count) { return }
 $axes=Read-AnalogLeftStick $settings.ControllerSlot
 $timestamp=[Diagnostics.Stopwatch]::GetTimestamp()
 $frame=$null
 if ($null -ne $axes) { $frame=Get-AnalogFrame $axes[0] $axes[1] $settings.SneakMaxPercent }
 $requested=@(
  if ($frame.Sneak) { foreach ($key in $settings.SneakKeys) { [int]$script:keyMap[$key] } }
  if ($frame) { $frame.Keys }
 )
 if (!$allowed -or $script:analogTarget -ne $foreground) { Stop-AnalogMovement }
 $holdingSignal=$false
 if ($allowed) {
  $script:analogTarget=$foreground
  if ($requested.Count) {
   $script:analogSignalLossSince=$null
  } elseif ($script:analogKeysHeld.Count) {
   if ($null -eq $script:analogSignalLossSince) { $script:analogSignalLossSince=$timestamp }
   $holdingSignal=($timestamp-$script:analogSignalLossSince)*1000.0/[Diagnostics.Stopwatch]::Frequency -lt 35
   if ($holdingSignal) { $requested=$script:analogKeysHeld.ToArray() }
  } else {
   $script:analogSignalLossSince=$null
  }
  if (!(Update-AnalogKeys $requested)) { $Status.Text='Windows hat die Analog-Tastenausgabe abgelehnt.' }
 }
 if ($preview) {
  Update-AnalogRadar $frame
  $AnalogInputStatus.Text=if ($frame) {
   'X {0} · Y {1} · {2:0.0} % · {3:0.0}°' -f $axes[0],$axes[1],($frame.Strength*100),$frame.Angle
  } else { 'Kein Controller auf diesem XInput-Platz verbunden.' }
  $keys=if ($allowed) { $script:analogKeysHeld.ToArray() } else { $requested }
  $AnalogOutputStatus.Text=if ($keys.Count) { (Get-InputLabels $keys) -join ' + ' } else { '—' }
  $AnalogModeStatus.Text=if ($holdingSignal) { 'Stickwert fehlt · Ausgabe wird kurz gehalten' }
   elseif (!$frame) { 'Warte auf Controller' }
   elseif ($allowed) { 'Tastenausgabe aktiv' }
   else { 'Vorschau · Tastenausgabe pausiert' }
 }
}

function Initialize-AnalogMovement {
 $stored=$script:state.AnalogMovement
 $slot=$stored.ControllerSlot -as [int]
 if ($slot -notin 0..3) { $slot=0 }
 $keys=@(foreach ($key in @($stored.SneakKeys | Select-Object -Unique)) {
  if ($key) { try { Test-AnalogSneakKey $key; $key } catch { } }
 })
 $max=if ($null -ne $stored.SneakMaxPercent) { $stored.SneakMaxPercent -as [double] }
 if ($null -eq $max -or [double]::IsNaN($max) -or $max -lt 5 -or $max -gt 100) { $max=50.0 }
 $settings=[pscustomobject]@{Enabled=[bool]$stored.Enabled;ControllerSlot=[int]$slot;SneakKeys=$keys;SneakMaxPercent=$max}
 $script:state | Add-Member -NotePropertyName AnalogMovement -NotePropertyValue $settings -Force
 $script:analogKeysHeld=[Collections.Generic.List[int]]::new()
 $script:analogTarget=[IntPtr]::Zero
 $script:analogSignalLossSince=$null
 Initialize-AnalogRadar
 if (!$settings.Enabled) { Reset-AnalogPreview }
 Set-AnalogRadarSneakMax $max
 $AnalogSneakMax.Text=$max.ToString('0.##',[Globalization.CultureInfo]::CurrentCulture)
 $AnalogEnabled.IsChecked=$settings.Enabled
 $AnalogController.SelectedIndex=$settings.ControllerSlot
 Refresh-AnalogSneakKeys
 $AnalogEnabled.Add_Checked({
  try { Save-AnalogSetting 'Enabled' $true } catch { $AnalogEnabled.IsChecked=$false; Notify-Error $_ }
 })
 $AnalogEnabled.Add_Unchecked({
  try { Save-AnalogSetting 'Enabled' $false } catch { $AnalogEnabled.IsChecked=$true; Notify-Error $_ }
 })
 $AnalogController.Add_SelectionChanged({
  if ($AnalogController.SelectedIndex -lt 0) { return }
  try { Save-AnalogSetting 'ControllerSlot' $AnalogController.SelectedIndex }
  catch { $AnalogController.SelectedIndex=$script:state.AnalogMovement.ControllerSlot; Notify-Error $_ }
 })
 $AnalogSaveSneakMax.Add_Click({ try {
  $value=Read-CurveNumber $AnalogSneakMax.Text 'Schleichgrenze'
  if ($value -lt 5 -or $value -gt 100) { throw 'Die Obergrenze muss zwischen 5 und 100 % liegen.' }
  Save-AnalogSetting 'SneakMaxPercent' $value
  Set-AnalogRadarSneakMax $value
  $AnalogSneakMaxStatus.Text=''
 } catch { $AnalogSneakMaxStatus.Text=$_.Exception.Message } })
 $AnalogSneakKeys.Add_SelectionChanged({ $AnalogRemoveKey.IsEnabled=$null -ne $AnalogSneakKeys.SelectedItem })
 $AnalogCaptureKey.Add_Click({ try { $null=Show-KeyCapture 'AnalogMovement' } catch { Notify-Error $_ } })
 $AnalogRemoveKey.Add_Click({
  if ($null -eq $AnalogSneakKeys.SelectedItem) { return }
  try {
   $selected=[string]$AnalogSneakKeys.SelectedValue
   Save-AnalogSetting 'SneakKeys' @($script:state.AnalogMovement.SneakKeys | Where-Object { $_ -ne $selected })
   Refresh-AnalogSneakKeys
  } catch { Notify-Error $_ }
 })
}
