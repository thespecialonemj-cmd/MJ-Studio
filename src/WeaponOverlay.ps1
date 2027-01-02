$script:weaponOverlay=$null
$script:weaponOverlayTarget=[IntPtr]::Zero
$script:weaponOverlayPositionAt=0.0
$script:weaponOverlayFailed=$false
$script:recoilOverlay=$null
$script:recoilOverlayPositionAt=0.0
$script:recoilOverlayFailed=$false

function New-RecoilOverlay {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Aktuelle Recoil-Ausgabe" WindowStyle="None" ResizeMode="NoResize"
        AllowsTransparency="True" Background="Transparent" Topmost="True"
        ShowActivated="False" ShowInTaskbar="False" Focusable="False"
        Left="-10000" Top="-10000" SizeToContent="WidthAndHeight"
        FontFamily="Segoe UI Variable, Segoe UI" UseLayoutRounding="True">
 <Border x:Name="RecoilBackdrop" CornerRadius="7" Padding="12,8" Width="155">
  <StackPanel>
   <TextBlock x:Name="RecoilPoint" Foreground="#F4F7FF" FontSize="14" FontWeight="SemiBold"/>
   <TextBlock x:Name="RecoilSpeed" Foreground="#60CDFF" FontSize="13" Margin="0,3,0,0"/>
   <TextBlock x:Name="RecoilTime" Foreground="#A9EFD9" FontSize="13" Margin="0,3,0,0" Visibility="Collapsed"/>
  </StackPanel>
 </Border>
</Window>
'@
 $overlay=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $handle=[Windows.Interop.WindowInteropHelper]::new($overlay).EnsureHandle()
 if (![MouseNative]::ConfigurePassiveOverlay($handle)) {
  $overlay.Close()
  throw 'Das Recoil-Overlay konnte nicht klickdurchlässig eingerichtet werden.'
 }
 $brush=New-OverlayBackdrop
 $brush.Opacity=1.0-(Get-OverlayTransparency $null)/100.0
 $overlay.FindName('RecoilBackdrop').Background=$brush
 [pscustomobject]@{
  Window=$overlay; Handle=$handle
  Point=$overlay.FindName('RecoilPoint'); Speed=$overlay.FindName('RecoilSpeed'); Time=$overlay.FindName('RecoilTime')
 }
}

function Hide-RecoilOverlay {
 if ($script:recoilOverlay -and $script:recoilOverlay.Window.IsVisible) { $script:recoilOverlay.Window.Hide() }
}

function Close-RecoilOverlay {
 if ($script:recoilOverlay) { $script:recoilOverlay.Window.Close(); $script:recoilOverlay=$null }
}

function Set-RecoilOverlayEnabled([bool]$enabled) {
 if ($script:state.RecoilOverlayEnabled -eq $enabled) { return }
 $previous=$script:state.RecoilOverlayEnabled
 $script:state.RecoilOverlayEnabled=$enabled
 try { Save-State } catch {
  $script:state.RecoilOverlayEnabled=$previous
  $RecoilOverlayEnabled.IsChecked=$previous
  throw
 }
 if (!$enabled) { Hide-RecoilOverlay }
 $script:recoilOverlayFailed=$false
}

function Initialize-RecoilOverlay {
 if (!$script:state.PSObject.Properties['RecoilOverlayEnabled']) {
  $script:state | Add-Member -NotePropertyName RecoilOverlayEnabled -NotePropertyValue ([bool]$script:state.WeaponOverlayShowRecoilSpeed)
 }
 $script:state.PSObject.Properties.Remove('WeaponOverlayShowRecoilSpeed')
 $position=Get-WeaponOverlayPosition $script:state.RecoilOverlayPosition 1
 $script:state | Add-Member -NotePropertyName RecoilOverlayPosition -NotePropertyValue $position -Force
 $timerEnabled=$script:state.RecoilOverlayTimerEnabled -eq $true
 $script:state | Add-Member -NotePropertyName RecoilOverlayTimerEnabled -NotePropertyValue $timerEnabled -Force
 $RecoilOverlayEnabled.IsChecked=[bool]$script:state.RecoilOverlayEnabled
 $RecoilOverlayEnabled.Add_Checked({ try { Set-RecoilOverlayEnabled $true } catch { Notify-Error $_ } })
 $RecoilOverlayEnabled.Add_Unchecked({ try { Set-RecoilOverlayEnabled $false } catch { Notify-Error $_ } })
 $RecoilOverlaySettings.Add_Click({ try { Show-OverlayPositionDialog -Recoil } catch { Notify-Error $_ } })
}

function Update-RecoilOverlay([bool]$gameActive,[IntPtr]$foreground,[double]$now) {
 if (!$gameActive -or $foreground -eq [IntPtr]::Zero -or !(Test-GameRecoilEnabled (Current-Game))) {
  Hide-RecoilOverlay
  return
 }
 if (!$script:state.RecoilOverlayEnabled -or $script:recoilOverlayFailed) { Hide-RecoilOverlay; return }
 try {
  if (!$script:recoilOverlay) { $script:recoilOverlay=New-RecoilOverlay }
  $overlay=$script:recoilOverlay
  $run=$script:recoilRun
  $running=$run -and $run.Foreground -eq $foreground -and $run.Point -ge 1 -and $null -ne $run.Speed
  $output=if ($running) { $run } else { $script:lastRecoilOutput }
  $point=if ($output) { 'Punkt {0}' -f $output.Point } else { 'Recoil bereit' }
  $speed=if ($output) { '{0:0.##} Counts/s' -f $output.Speed } else { '0 Counts/s' }
  $timeVisibility=if ($script:state.RecoilOverlayTimerEnabled) { 'Visible' } else { 'Collapsed' }
  if ($overlay.Time.Visibility -ne $timeVisibility) {
   $overlay.Time.Visibility=$timeVisibility
   $script:recoilOverlayPositionAt=0.0
  }
  if ($script:state.RecoilOverlayTimerEnabled) {
   $elapsed=if ($running) { [Math]::Max(0.0,$now-$run.Start) } elseif ($output) { $output.ElapsedMs } else { 0 }
   $time=if ($null -eq $elapsed) { 'Zeit: —' } else { 'Zeit: {0:0} ms' -f [Math]::Floor($elapsed) }
   if ($overlay.Time.Text -cne $time) { $overlay.Time.Text=$time }
  }
  if ($overlay.Point.Text -cne $point) { $overlay.Point.Text=$point }
  if ($overlay.Speed.Text -cne $speed) { $overlay.Speed.Text=$speed }
  $opening=!$overlay.Window.IsVisible
  if ($opening) { $overlay.Window.Show() }
  if ($opening -or $now -ge $script:recoilOverlayPositionAt) {
   $overlay.Window.UpdateLayout()
   $position=$script:state.RecoilOverlayPosition
   if (![MouseNative]::PlacePassiveOverlay($overlay.Handle,$foreground,$position.X,$position.Y)) { Hide-RecoilOverlay; return }
   $script:recoilOverlayPositionAt=$now+125
  }
 } catch {
  Close-RecoilOverlay
  $script:recoilOverlayFailed=$true
  $Status.Text='Recoil-Overlay nicht verfügbar · '+$_.Exception.Message
 }
}

function New-WeaponOverlay {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Aktives Spielprofil" WindowStyle="None" ResizeMode="NoResize"
        AllowsTransparency="True" Background="Transparent" Topmost="True"
        ShowActivated="False" ShowInTaskbar="False" Focusable="False"
        Left="-10000" Top="-10000" SizeToContent="WidthAndHeight"
        FontFamily="Segoe UI Variable, Segoe UI" UseLayoutRounding="True">
 <Border x:Name="OverlayBackdrop" CornerRadius="7" Padding="12,8" MinWidth="104" MaxWidth="260">
  <StackPanel>
   <TextBlock x:Name="OverlayGameName" Foreground="#F4F7FF" FontSize="16" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" TextWrapping="NoWrap"/>
   <StackPanel x:Name="OverlayWeaponDetails" Margin="0,3,0,0" Visibility="Collapsed">
    <DockPanel HorizontalAlignment="Left">
     <TextBlock x:Name="OverlayScopeMark" DockPanel.Dock="Right" Foreground="#60CDFF" FontSize="14" FontWeight="SemiBold" Margin="6,0,0,0" Visibility="Collapsed"/>
     <TextBlock x:Name="OverlayWeaponName" Foreground="#F4F7FF" FontSize="14" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" TextWrapping="NoWrap"/>
    </DockPanel>
    <StackPanel Orientation="Horizontal" Margin="0,3,0,0">
     <Ellipse Width="6" Height="6" Fill="#A9EFD9" VerticalAlignment="Center" Margin="0,0,6,0"/>
     <TextBlock x:Name="OverlayStance" Foreground="#A9EFD9" FontSize="13"/>
    </StackPanel>
   </StackPanel>
   <StackPanel x:Name="OverlayAutoclicker" Orientation="Horizontal" Margin="0,4,0,0" Visibility="Collapsed">
    <Ellipse Width="6" Height="6" Fill="#F4C77D" VerticalAlignment="Center" Margin="0,0,6,0"/>
    <TextBlock Text="Autoclicker aktiv" Foreground="#F4C77D" FontSize="13"/>
   </StackPanel>
  </StackPanel>
 </Border>
</Window>
'@
 $overlay=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $handle=[Windows.Interop.WindowInteropHelper]::new($overlay).EnsureHandle()
 if (![MouseNative]::ConfigurePassiveOverlay($handle)) {
  $overlay.Close()
  throw 'Das Mini-Overlay konnte nicht klickdurchlässig eingerichtet werden.'
 }
 $brush=New-OverlayBackdrop
 $overlay.FindName('OverlayBackdrop').Background=$brush
 [pscustomobject]@{
  Window=$overlay
  Backdrop=$brush
  Handle=$handle
  Game=$overlay.FindName('OverlayGameName')
  WeaponDetails=$overlay.FindName('OverlayWeaponDetails')
  Weapon=$overlay.FindName('OverlayWeaponName')
  ScopeMark=$overlay.FindName('OverlayScopeMark')
  Stance=$overlay.FindName('OverlayStance')
  Autoclicker=$overlay.FindName('OverlayAutoclicker')
 }
}

function Hide-WeaponOverlay {
 if ($script:weaponOverlay -and $script:weaponOverlay.Window.IsVisible) { $script:weaponOverlay.Window.Hide() }
 $script:weaponOverlayTarget=[IntPtr]::Zero
}

function Close-WeaponOverlay {
 if ($script:weaponOverlay) { $script:weaponOverlay.Window.Close(); $script:weaponOverlay=$null }
}

function Set-WeaponOverlayEnabled([bool]$enabled) {
 if ($script:state.WeaponOverlayEnabled -eq $enabled) { return }
 $previous=$script:state.WeaponOverlayEnabled
 $script:state.WeaponOverlayEnabled=$enabled
 try { Save-State } catch {
  $script:state.WeaponOverlayEnabled=$previous
  $WeaponOverlayEnabled.IsChecked=$previous
  throw
 }
 if (!$enabled) { Hide-WeaponOverlay }
 $script:weaponOverlayFailed=$false
}

function Initialize-WeaponOverlay {
 if (!$script:state.PSObject.Properties['WeaponOverlayEnabled']) {
  $script:state | Add-Member -NotePropertyName WeaponOverlayEnabled -NotePropertyValue $true
 }
 $WeaponOverlayEnabled.IsChecked=[bool]$script:state.WeaponOverlayEnabled
 $WeaponOverlayEnabled.Add_Checked({ try { Set-WeaponOverlayEnabled $true } catch { Notify-Error $_ } })
 $WeaponOverlayEnabled.Add_Unchecked({ try { Set-WeaponOverlayEnabled $false } catch { Notify-Error $_ } })
 $transparency=Get-OverlayTransparency $script:state.WeaponOverlayTransparency
 $script:state | Add-Member -NotePropertyName WeaponOverlayTransparency -NotePropertyValue $transparency -Force
 $position=Get-WeaponOverlayPosition $script:state.WeaponOverlayPosition
 $script:state | Add-Member -NotePropertyName WeaponOverlayPosition -NotePropertyValue $position -Force
 $WeaponOverlaySettings.Add_Click({ try { Show-OverlayPositionDialog } catch { Notify-Error $_ } })
}

function Update-WeaponOverlay([bool]$gameActive,[IntPtr]$foreground,[double]$now,$game=(Current-Game)) {
 if (!$script:state.WeaponOverlayEnabled -or $script:weaponOverlayFailed -or
     !$gameActive -or $foreground -eq [IntPtr]::Zero -or !$game) {
  Hide-WeaponOverlay
  return
 }
 try {
  if (!$script:weaponOverlay) { $script:weaponOverlay=New-WeaponOverlay }
  $overlay=$script:weaponOverlay
  $opacity=1.0-$script:state.WeaponOverlayTransparency/100.0
  if ($overlay.Backdrop.Opacity -ne $opacity) { $overlay.Backdrop.Opacity=$opacity }
  $layoutChanged=$false
  if ($overlay.Game.Text -cne $game.Name) { $overlay.Game.Text=$game.Name; $layoutChanged=$true }
  $showWeapon=(Test-GameRecoilEnabled $game) -and $script:state.ActiveId
  $detailsVisibility=if ($showWeapon) { 'Visible' } else { 'Collapsed' }
  if ($overlay.WeaponDetails.Visibility -ne $detailsVisibility) { $overlay.WeaponDetails.Visibility=$detailsVisibility; $layoutChanged=$true }
  if ($showWeapon) {
   $scopeMarker=Get-ScopeOverlayMarker
   $scopeVisibility=if ($scopeMarker) { 'Visible' } else { 'Collapsed' }
   if ($overlay.Weapon.Text -cne $ProfileTitle.Text -or $overlay.ScopeMark.Text -cne $scopeMarker -or $overlay.ScopeMark.Visibility -ne $scopeVisibility) {
    $overlay.Weapon.Text=$ProfileTitle.Text
    $overlay.ScopeMark.Text=$scopeMarker
    $overlay.ScopeMark.Visibility=$scopeVisibility
    $layoutChanged=$true
   }
   if ($overlay.Stance.Text -ne $ActiveStance.Text) { $overlay.Stance.Text=$ActiveStance.Text; $layoutChanged=$true }
  }
  $clickerVisibility=if ($script:autoclickerWindow -eq $foreground) { 'Visible' } else { 'Collapsed' }
  $clickerChanged=$overlay.Autoclicker.Visibility -ne $clickerVisibility
  if ($clickerChanged) { $overlay.Autoclicker.Visibility=$clickerVisibility }
  if (!$overlay.Window.IsVisible) { $overlay.Window.Show(); $layoutChanged=$true }
  if ($layoutChanged -or $clickerChanged -or $script:weaponOverlayTarget -ne $foreground -or $now -ge $script:weaponOverlayPositionAt) {
   $overlay.Window.UpdateLayout()
   $position=$script:state.WeaponOverlayPosition
   if (![MouseNative]::PlacePassiveOverlay($overlay.Handle,$foreground,$position.X,$position.Y)) { Hide-WeaponOverlay; return }
   $script:weaponOverlayTarget=$foreground
   $script:weaponOverlayPositionAt=$now+125
  }
 } catch {
  Close-WeaponOverlay
  $script:weaponOverlayFailed=$true
  $Status.Text='Mini-Overlay nicht verfügbar · '+$_.Exception.Message
 }
}

function Get-WeaponOverlayPosition($position,[double]$defaultY=0.0) {
 $x=if ($null -ne $position.X) { $position.X -as [double] }
 $y=if ($null -ne $position.Y) { $position.Y -as [double] }
 if ($null -eq $x -or $null -eq $y -or [double]::IsNaN($x) -or [double]::IsNaN($y) -or
     $x -lt 0 -or $x -gt 1 -or $y -lt 0 -or $y -gt 1) {
  return [pscustomobject]@{X=1.0;Y=$defaultY}
 }
 return [pscustomobject]@{X=$x;Y=$y}
}

function New-OverlayBackdrop {
 return [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb(12,18,28))
}

function Get-OverlayTransparency($value) {
 $number=if ($null -ne $value) { $value -as [double] }
 if ($null -eq $number -or [double]::IsNaN($number) -or $number -lt 0 -or $number -gt 100) { return 27.06 }
 return $number
}

function Set-WeaponOverlayPosition($position,[double]$transparency=$script:state.WeaponOverlayTransparency) {
 $previous=$script:state.WeaponOverlayPosition
 $previousTransparency=$script:state.WeaponOverlayTransparency
 $script:state.WeaponOverlayPosition=Get-WeaponOverlayPosition $position
 $script:state.WeaponOverlayTransparency=Get-OverlayTransparency $transparency
 try { Save-State } catch {
  $script:state.WeaponOverlayPosition=$previous
  $script:state.WeaponOverlayTransparency=$previousTransparency
  throw
 }
 $script:weaponOverlayPositionAt=0.0
}
function Set-RecoilOverlayPosition($position,[bool]$timerEnabled=$script:state.RecoilOverlayTimerEnabled) {
 $previous=$script:state.RecoilOverlayPosition
 $previousTimer=$script:state.RecoilOverlayTimerEnabled
 $script:state.RecoilOverlayPosition=Get-WeaponOverlayPosition $position 1
 $script:state.RecoilOverlayTimerEnabled=$timerEnabled
 try { Save-State } catch {
  $script:state.RecoilOverlayPosition=$previous
  $script:state.RecoilOverlayTimerEnabled=$previousTimer
  throw
 }
 $script:recoilOverlayPositionAt=0.0
}

function Refresh-OverlayPositionPreview($draft) {
 [Windows.Controls.Canvas]::SetLeft($draft.Marker,$draft.Inset+$draft.X*$draft.TravelX)
 [Windows.Controls.Canvas]::SetTop($draft.Marker,$draft.Inset+$draft.Y*$draft.TravelY)
}

function Sync-OverlayPositionFields($draft) {
 $draft.Syncing=$true
 try {
  $draft.Horizontal.Text=($draft.X*100).ToString('0.##',[Globalization.CultureInfo]::CurrentCulture)
  $draft.Vertical.Text=($draft.Y*100).ToString('0.##',[Globalization.CultureInfo]::CurrentCulture)
 } finally { $draft.Syncing=$false }
 Update-OverlayPositionFromFields $draft -KeepPosition
}

function Update-OverlayPositionFromFields($draft,[switch]$KeepPosition) {
 if ($draft.Syncing) { return }
 try {
  $x=Read-CurveNumber $draft.Horizontal.Text 'Horizontal'
  $y=Read-CurveNumber $draft.Vertical.Text 'Vertikal'
  $transparency=Read-CurveNumber $draft.TransparencyInput.Text 'Hintergrundtransparenz'
  if ($x -lt 0 -or $x -gt 100 -or $y -lt 0 -or $y -gt 100 -or $transparency -lt 0 -or $transparency -gt 100) {
   throw 'Die Werte müssen zwischen 0 und 100 % liegen.'
  }
  if (!$KeepPosition) {
   $draft.X=$x/100
   $draft.Y=$y/100
   Refresh-OverlayPositionPreview $draft
  }
  $draft.Transparency=$transparency
  $draft.Marker.Background.Opacity=1.0-$transparency/100.0
  $draft.Error.Text=''
  $draft.Save.IsEnabled=$true
 } catch {
  $draft.Error.Text=$_.Exception.Message
  $draft.Save.IsEnabled=$false
 }
}

function Move-OverlayPositionPreview($draft,[double]$left,[double]$top) {
 $draft.X=[Math]::Max(0.0,[Math]::Min(1.0,($left-$draft.Inset)/$draft.TravelX))
 $draft.Y=[Math]::Max(0.0,[Math]::Min(1.0,($top-$draft.Inset)/$draft.TravelY))
 Refresh-OverlayPositionPreview $draft
 Sync-OverlayPositionFields $draft
}

function New-OverlayPositionDialog([switch]$Recoil) {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini-Overlay einstellen" SizeToContent="WidthAndHeight" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner" Background="#171D26" Foreground="#E7EDF7">
 <StackPanel Margin="20">
  <TextBlock Text="Ziehe das Overlay an die gewünschte Stelle im Spielfenster." TextWrapping="Wrap" MaxWidth="400" HorizontalAlignment="Left" Margin="0,0,0,10"/>
  <Border BorderBrush="#40536D" BorderThickness="1" CornerRadius="8" Background="#10151E">
   <Canvas x:Name="PositionSurface" Width="400" Height="225" Background="Transparent" ClipToBounds="True">
    <TextBlock Text="Spielfenster" Foreground="#8194AC" Canvas.Left="16" Canvas.Top="16" FontSize="12" IsHitTestVisible="False"/>
    <Thumb x:Name="PositionMarker" Width="135" Height="56" Cursor="SizeAll" Focusable="True"
           AutomationProperties.Name="Overlay-Position mit den Pfeiltasten verschieben">
     <Thumb.Template>
      <ControlTemplate TargetType="Thumb">
       <Border x:Name="MarkerFrame" Background="{TemplateBinding Background}" BorderBrush="#4B6686" BorderThickness="1" CornerRadius="7" Padding="9,6">
        <StackPanel>
         <TextBlock Text="{Binding Tag.GameName, RelativeSource={RelativeSource TemplatedParent}}" Visibility="{Binding Tag.GameVisibility, RelativeSource={RelativeSource TemplatedParent}}" FontWeight="SemiBold" FontSize="14" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
         <StackPanel Visibility="{Binding Tag.DetailsVisibility, RelativeSource={RelativeSource TemplatedParent}}">
          <TextBlock Text="{Binding Tag.WeaponName, RelativeSource={RelativeSource TemplatedParent}}" FontWeight="SemiBold" FontSize="14" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
          <TextBlock Text="{Binding Tag.StanceName, RelativeSource={RelativeSource TemplatedParent}}" Foreground="#A9EFD9" FontSize="12"/>
         </StackPanel>
        </StackPanel>
       </Border>
       <ControlTemplate.Triggers>
        <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="MarkerFrame" Property="BorderBrush" Value="#60CDFF"/></Trigger>
       </ControlTemplate.Triggers>
      </ControlTemplate>
     </Thumb.Template>
    </Thumb>
   </Canvas>
  </Border>
  <Grid Margin="0,12,0,0">
   <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
   <StackPanel>
    <TextBlock Text="Horizontal (%)"/>
    <TextBox x:Name="OverlayPositionX" AutomationProperties.Name="Horizontal in Prozent" ToolTip="0 % = links · 100 % = rechts" Margin="0,4,0,0"/>
   </StackPanel>
   <StackPanel Grid.Column="2">
    <TextBlock Text="Vertikal (%)"/>
    <TextBox x:Name="OverlayPositionY" AutomationProperties.Name="Vertikal in Prozent" ToolTip="0 % = oben · 100 % = unten" Margin="0,4,0,0"/>
   </StackPanel>
  </Grid>
  <StackPanel x:Name="OverlayTransparencyPanel" Margin="0,10,0,0">
   <TextBlock Text="Hintergrundtransparenz (%)"/>
   <TextBox x:Name="OverlayTransparencyInput" AutomationProperties.Name="Hintergrundtransparenz in Prozent"
            ToolTip="0 % = deckender Hintergrund · 100 % = transparenter Hintergrund" Margin="0,4,0,0"/>
  </StackPanel>
  <StackPanel x:Name="RecoilOverlayOptions" Visibility="Collapsed" Margin="0,10,0,0">
   <CheckBox x:Name="RecoilTimerOption" Content="Zeit stoppen" ToolTip="Zeigt die Laufzeit der aktuellen Recoil-Ausgabe in Millisekunden."/>
  </StackPanel>
  <TextBlock x:Name="OverlayPositionError" Foreground="#F4C77D" TextWrapping="Wrap" Margin="0,6,0,0"/>
  <DockPanel Margin="0,12,0,0" LastChildFill="False">
   <Button x:Name="ResetOverlayPosition" DockPanel.Dock="Left" CommandParameter="Update" Content="Oben rechts"/>
   <Button x:Name="CancelOverlayPosition" DockPanel.Dock="Right" CommandParameter="Cancel" Content="Abbrechen" IsCancel="True" Margin="0,4,0,4"/>
   <Button x:Name="SaveOverlayPosition" DockPanel.Dock="Right" CommandParameter="Save" Content="Speichern" IsDefault="True"/>
  </DockPanel>
 </StackPanel>
</Window>
'@
 $dialog=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $dialog.FontFamily=$window.FontFamily; $dialog.FontSize=$window.FontSize; $dialog.Icon=$window.Icon
 $dialog.Resources.MergedDictionaries.Add($script:fluentTheme)
 $dialog.Add_SourceInitialized({[MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle)})
 $surface=$dialog.FindName('PositionSurface')
 $marker=$dialog.FindName('PositionMarker')
 $position=if ($Recoil) { $script:state.RecoilOverlayPosition } else { $script:state.WeaponOverlayPosition }
 $game=Current-Game
 $showWeapon=(Test-GameRecoilEnabled $game) -and $script:state.ActiveId
 if ($Recoil) {
  $dialog.Title='Recoil-Overlay einstellen'
  $dialog.FindName('OverlayTransparencyPanel').Visibility='Collapsed'
  $dialog.FindName('ResetOverlayPosition').Content='Unten rechts'
  $dialog.FindName('RecoilOverlayOptions').Visibility='Visible'
  $dialog.FindName('RecoilTimerOption').IsChecked=$script:state.RecoilOverlayTimerEnabled
 } else {
  $marker.Height=if ($showWeapon) { 72 } else { 35 }
 }
 $inset=8.0
 $draft=[pscustomobject]@{
  X=$position.X; Y=$position.Y; Marker=$marker; Inset=$inset
  TravelX=$surface.Width-$marker.Width-2*$inset
  TravelY=$surface.Height-$marker.Height-2*$inset
  GameName=if ($game) { $game.Name } else { 'Spielprofil' }
  GameVisibility=if ($Recoil) { [Windows.Visibility]::Collapsed } else { [Windows.Visibility]::Visible }
  DetailsVisibility=if ($Recoil -or $showWeapon) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
  WeaponName=if ($Recoil) { 'Punkt 1' } elseif ($showWeapon) { Get-OverlayWeaponName } else { '' }
  StanceName=if ($Recoil) { '12,3 Counts/s' } else { $ActiveStance.Text }
  DefaultY=if ($Recoil) { 1.0 } else { 0.0 }
  Horizontal=$dialog.FindName('OverlayPositionX')
  Vertical=$dialog.FindName('OverlayPositionY')
  TransparencyInput=$dialog.FindName('OverlayTransparencyInput')
  Transparency=if ($Recoil) { Get-OverlayTransparency $null } else { $script:state.WeaponOverlayTransparency }
  Error=$dialog.FindName('OverlayPositionError')
  Save=$dialog.FindName('SaveOverlayPosition')
  Syncing=$false
 }
 $dialog.Tag=$draft; $surface.Tag=$draft; $marker.Tag=$draft
 $marker.Background=New-OverlayBackdrop
 $draft.TransparencyInput.Text=$draft.Transparency.ToString('0.##',[Globalization.CultureInfo]::CurrentCulture)
 foreach ($field in @($draft.Horizontal,$draft.Vertical,$draft.TransparencyInput)) {
  $field.Tag=$draft
  $field.Add_TextChanged({ param($sender,$eventArgs) Update-OverlayPositionFromFields $sender.Tag })
 }
 Refresh-OverlayPositionPreview $draft
 Sync-OverlayPositionFields $draft
 $dialog.Add_Loaded({ $null=$this.Tag.Marker.Focus() })
 $surface.Add_PreviewMouseLeftButtonDown({
  param($sender,$eventArgs)
  $draft=$sender.Tag
  if ($draft.Marker.IsMouseOver) { return }
  $point=$eventArgs.GetPosition($sender)
  Move-OverlayPositionPreview $draft ($point.X-$draft.Marker.Width/2) ($point.Y-$draft.Marker.Height/2)
  $null=$draft.Marker.Focus()
  $eventArgs.Handled=$true
 })
 $marker.Add_DragDelta({
  param($sender,$eventArgs)
  Move-OverlayPositionPreview $sender.Tag ([Windows.Controls.Canvas]::GetLeft($sender)+$eventArgs.HorizontalChange) ([Windows.Controls.Canvas]::GetTop($sender)+$eventArgs.VerticalChange)
 })
 $marker.Add_PreviewKeyDown({
  param($sender,$eventArgs)
  $left=[Windows.Controls.Canvas]::GetLeft($sender)
  $top=[Windows.Controls.Canvas]::GetTop($sender)
  switch ($eventArgs.Key) {
   Left { $left-=4 }
   Right { $left+=4 }
   Up { $top-=4 }
   Down { $top+=4 }
   default { return }
  }
  Move-OverlayPositionPreview $sender.Tag $left $top
  $eventArgs.Handled=$true
 })
 $dialog.FindName('ResetOverlayPosition').Add_Click({
  $draft=[Windows.Window]::GetWindow($this).Tag
  $draft.X=1.0; $draft.Y=$draft.DefaultY
  Refresh-OverlayPositionPreview $draft
  Sync-OverlayPositionFields $draft
 })
 $dialog.FindName('SaveOverlayPosition').Add_Click({ [Windows.Window]::GetWindow($this).DialogResult=$true })
 return $dialog
}

function Show-OverlayPositionDialog([switch]$Recoil) {
 $dialog=New-OverlayPositionDialog -Recoil:$Recoil
 if ($window.IsVisible) { $dialog.Owner=$window }
 if ($dialog.ShowDialog()) {
  if ($Recoil) { Set-RecoilOverlayPosition $dialog.Tag ([bool]$dialog.FindName('RecoilTimerOption').IsChecked) }
  else { Set-WeaponOverlayPosition $dialog.Tag $dialog.Tag.Transparency }
 }
}
