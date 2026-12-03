function New-GameEditorWindow($game) {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Spiel bearbeiten" Width="460" SizeToContent="Height" MinHeight="440" ResizeMode="NoResize" WindowStartupLocation="CenterOwner" Background="#171D26" Foreground="#E7EDF7">
 <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="620"><StackPanel Margin="24">
  <TextBlock x:Name="CreateGameTitle" Text="Spiel anlegen" FontSize="23" FontWeight="SemiBold" Margin="0,0,0,16" Visibility="Collapsed"/>
  <TextBlock Text="Spielname"/><TextBox x:Name="NameInput" Padding="8" Margin="0,6,0,16"/>
  <TextBlock Text="Spielprozess (laufende Anwendung)"/>
  <ComboBox x:Name="GameProcessChoice" DisplayMemberPath="Label" ToolTip="{Binding SelectedItem.Path, RelativeSource={RelativeSource Self}}" MaxDropDownHeight="260" Margin="0,6,0,6"/>
  <Button x:Name="RefreshGameProcesses" CommandParameter="Update" Content="Prozesse aktualisieren"/>
  <Button x:Name="ReloadProcessIcon" CommandParameter="Update" Content="Prozess-Icon neu laden" ToolTip="Das Icon beim Speichern erneut in der größten verfügbaren Originalgröße auslesen."/>
  <TextBlock Text="Alle Hotkeys, Mappings, Recoil und Kalibrierung funktionieren nur, wenn dieser Prozess im Vordergrund ist. Ohne Zuordnung bleibt die Ausgabe gesperrt. Den tatsächlichen Spielprozess statt des Launchers wählen. Sein Icon wird beim Speichern einmalig übernommen." FontSize="12" Foreground="#A4B4C9" Margin="0,6,0,14"/>
  <TextBlock Text="Gespeichertes Icon auswählen"/>
  <ComboBox x:Name="ExistingIcons" Margin="0,6,0,8" Padding="6" MaxDropDownHeight="280" HorizontalContentAlignment="Stretch">
   <ComboBox.ItemTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Image Source="{Binding Image}" Width="32" Height="32" Stretch="Uniform" Margin="0,0,10,0"/><TextBlock Text="{Binding Label}" VerticalAlignment="Center" Foreground="#E7EDF7" TextTrimming="CharacterEllipsis" MaxWidth="290"/></StackPanel></DataTemplate></ComboBox.ItemTemplate>
  </ComboBox>
  <Button x:Name="Upload" CommandParameter="Upload" Content="Neues Icon hochladen …" ToolTip="PNG, JPG oder BMP" Padding="8" Margin="0,0,0,8"/><TextBlock x:Name="IconLabel" Text="Kein Icon ausgewählt" TextTrimming="CharacterEllipsis"/>
  <TextBlock Text="Empfindlichkeit Hüfte" Margin="0,16,0,0"/><TextBox x:Name="HipSensitivityInput" Padding="8" Margin="0,6,0,12" MaxLength="40"/>
  <TextBlock Text="Empfindlichkeit ADS"/><TextBox x:Name="AdsSensitivityInput" Padding="8" Margin="0,6,0,12" MaxLength="40"/>
  <UniformGrid Columns="2">
   <StackPanel Margin="0,0,6,0"><TextBlock Text="FOV Hüfte"/><TextBox x:Name="HipFovInput" AutomationProperties.Name="FOV Hüfte" Padding="8" Margin="0,6,0,12" MaxLength="40"/></StackPanel>
   <StackPanel Margin="6,0,0,0"><TextBlock Text="FOV ADS"/><TextBox x:Name="AdsFovInput" AutomationProperties.Name="FOV ADS" Padding="8" Margin="0,6,0,12" MaxLength="40"/></StackPanel>
  </UniformGrid>
  <TextBlock Text="InGame-Einstellwerte zur Information. Kein Einfluss auf Recoil oder Kalibrierung." Foreground="#A4B4C9" FontSize="12" TextWrapping="Wrap"/>
  <CheckBox x:Name="ShowCrosshairInput" Content="Crosshair anzeigen" Margin="0,16,0,4" ToolTip="Zeigt das gestaltete Fadenkreuz, wenn dieses Spiel ausgewählt und im Vordergrund ist. Funktioniert unabhängig von Recoil."/>
  <CheckBox x:Name="UseRecoilInput" Content="Recoil verwenden" IsChecked="True" Foreground="#E7EDF7" Margin="0,4,0,4" ToolTip="Aktiviert auch Waffenkarte, Kalibrierung, aktive Haltung und Mini-Overlay für dieses Spiel."/>
  <CheckBox x:Name="UseSecondScopeInput" Content="Umschaltbares Scope" Margin="0,4,0,4"/>
  <StackPanel x:Name="ScopeKeyPanel" Visibility="Collapsed" Margin="20,2,0,6">
   <TextBlock Text="Scope-Wechsel" Foreground="#A4B4C9"/>
   <WrapPanel>
    <TextBlock x:Name="ScopeKeyLabel" VerticalAlignment="Center" Margin="0,0,8,0"/>
    <Button x:Name="CaptureScopeKey" CommandParameter="Capture" Content="Hotkey aufnehmen …" ToolTip="Verwende dieselbe Taste oder Maustaste wie für den Zoomwechsel im Spiel."/>
   </WrapPanel>
   <CheckBox x:Name="ResetScopeOnRightReleaseInput" Content="Scope V2 nur beim Zielen" ToolTip="Der Hotkey schaltet nur bei gedrückter rechter Maustaste auf Scope V2. Beim Loslassen wird wieder Scope aktiv." Margin="0,4,0,0"/>
  </StackPanel>
  <CheckBox x:Name="UseSideScopeInput" Content="Sidescope verwenden" Margin="0,4,0,4"/>
  <StackPanel x:Name="SideScopeKeyPanel" Visibility="Collapsed" Margin="20,2,0,6">
   <TextBlock Text="Sidescope-Wechsel" Foreground="#A4B4C9"/>
   <WrapPanel>
    <TextBlock x:Name="SideScopeKeyLabel" VerticalAlignment="Center" Margin="0,0,8,0"/>
    <Button x:Name="CaptureSideScopeKey" CommandParameter="Capture" Content="Hotkey aufnehmen …" ToolTip="Verwende dieselbe Taste oder Maustaste wie für das Sidescope im Spiel."/>
   </WrapPanel>
  </StackPanel>
  <TextBlock x:Name="ErrorLabel" Foreground="#F4C77D" Margin="0,8" TextWrapping="Wrap"/>
  <WrapPanel HorizontalAlignment="Right">
   <Button x:Name="Accept" CommandParameter="Save" Content="Speichern" Padding="10" IsDefault="True"/>
   <Button x:Name="CancelGameEditor" CommandParameter="Cancel" Content="Abbrechen" IsCancel="True" Visibility="Collapsed"/>
  </WrapPanel>
 </StackPanel></ScrollViewer>
</Window>
'@
 $dialog=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $dialog.Icon=$window.Icon
 $dialog.FontFamily=$window.FontFamily
 $dialog.FontSize=$window.FontSize
 $dialog.Resources.MergedDictionaries.Add($script:fluentTheme)
 $dialog.Add_SourceInitialized({ [MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle) })
 $dialog.Resources.Add([type][Windows.Controls.Button], $window.FindResource([type][Windows.Controls.Button]))
 $dialog.FindName('UseRecoilInput').IsChecked=(!$game -or (Test-GameRecoilEnabled $game))
 $dialog.FindName('ShowCrosshairInput').IsChecked=Test-GameCrosshairEnabled $game
 $draft=[pscustomobject]@{ Path=''; Icon= $(if ($game) { [string]$game.Icon } else { '' });ProcessPath=([string]$game.ProcessPath);FromProcess=$false;ScopeSwitchKey=([string]$game.ScopeSwitchKey); SideScopeSwitchKey=([string]$game.SideScopeSwitchKey) }
 $dialog.Tag=$draft
 $dialog.FindName('ResetScopeOnRightReleaseInput').IsChecked=[bool]$game.ResetScopeOnRightRelease
 Initialize-GameScopeControls $dialog $game
 $existingIcons=$dialog.FindName('ExistingIcons')
 $iconLabel=$dialog.FindName('IconLabel')
 $options=@([pscustomobject]@{ Icon=''; Label='Kein Icon'; Image=$null })
 if ($game -and $game.Icon) {
  $image=Get-GameImage $game
  if($image){$options+=[pscustomobject]@{Icon=$game.Icon;Label=$game.Name;Image=$image}}
 }
 $existingIcons.ItemsSource=$options
 $existingIcons.SelectedIndex=0
 for ($i=0; $i -lt $options.Count; $i++) { if ($options[$i].Icon -eq $draft.Icon.Replace('\','/')) { $existingIcons.SelectedIndex=$i; break } }
 $existingIcons.Add_SelectionChanged({
  if ($null -eq $existingIcons.SelectedItem) { return }
  $draft.Path=''; $draft.Icon=$existingIcons.SelectedItem.Icon;$draft.FromProcess=$false
  $iconLabel.Text=if ($draft.Icon) { $existingIcons.SelectedItem.Label } else { 'Kein Icon ausgewählt' }
 }.GetNewClosure())
 Refresh-GameProcessChoices $dialog
 # A GetNewClosure callback executes in a dynamic module. App.ps1's local
 # function names are not necessarily visible there in the hosted launcher.
 $refreshProcesses=${function:Refresh-GameProcessChoices}
 $readProcesses=${function:Get-GameProcesses}
 $dialog.FindName('RefreshGameProcesses').Add_Click({
  try{& $refreshProcesses $dialog $readProcesses;$dialog.FindName('ErrorLabel').Text=''}
  catch{$dialog.FindName('ErrorLabel').Text='Prozessliste konnte nicht aktualisiert werden: '+$_.Exception.Message}
 }.GetNewClosure())
 $dialog.FindName('GameProcessChoice').Add_SelectionChanged({
  $choice=$dialog.FindName('GameProcessChoice').SelectedItem
  if(!$choice -or $dialog.Tag.PSObject.Properties['RefreshingProcesses'] -and $dialog.Tag.RefreshingProcesses){return}
  $draft.ProcessPath=[string]$choice.Path;$draft.FromProcess=!!$choice.Path;$draft.Path=''
  $dialog.FindName('ReloadProcessIcon').IsEnabled=!!$draft.ProcessPath
  $iconLabel.Text=if($choice.Path){'Prozess-Icon wird beim Speichern übernommen.'}else{'Kein Spielprozess · Eingabefunktionen gesperrt.'}
 }.GetNewClosure())
 $dialog.FindName('ReloadProcessIcon').IsEnabled=!!$draft.ProcessPath
 $dialog.FindName('ReloadProcessIcon').Add_Click({$draft.FromProcess=$true;$draft.Path='';$iconLabel.Text='Prozess-Icon wird beim Speichern in Originalgröße neu übernommen.'}.GetNewClosure())
 if ($game) {
  $dialog.FindName('NameInput').Text=$game.Name; $dialog.FindName('IconLabel').Text=$game.Icon
  $dialog.FindName('HipSensitivityInput').Text=[string]$game.HipSensitivityInfo
  $dialog.FindName('AdsSensitivityInput').Text=[string]$game.AdsSensitivityInfo
  $dialog.FindName('HipFovInput').Text=[string]$game.HipFovInfo
  $dialog.FindName('AdsFovInput').Text=[string]$game.AdsFovInfo
 }
 return $dialog
}
function Select-GameEditorIcon($dialog,$owner) {
 $picker=[Microsoft.Win32.OpenFileDialog]::new()
 $picker.Filter='Bilder|*.png;*.jpg;*.jpeg;*.bmp'
 if ($picker.ShowDialog($owner)) {
  $dialog.FindName('ExistingIcons').SelectedIndex=-1
  $dialog.Tag.Path=$picker.FileName
  $dialog.Tag.FromProcess=$false
  $dialog.FindName('IconLabel').Text=[IO.Path]::GetFileName($picker.FileName)
 }
}

function Save-GameEditor($dialog,$game) {
 $draft=$dialog.Tag
 $name=$dialog.FindName('NameInput').Text.Trim()
 if (!$name) { throw 'Bitte einen Spielnamen eingeben.' }
 if (@($script:state.Games | Where-Object { $_.Name -eq $name -and (!$game -or $_.Id -ne $game.Id) }).Count) {
  throw 'Dieses Spiel existiert bereits.'
 }
 Test-DistinctScopeKeys $dialog 'SideScopeSwitchKey' ([string]$draft.SideScopeSwitchKey)
 $processIconBytes=if ($draft.FromProcess) { Import-ProcessIcon $draft.ProcessPath $null -BytesOnly } else { $null }
 $creating=!$game
 if ($creating) {
  $calibration=New-Calibration $name
  $game=[pscustomobject]@{ Id=[guid]::NewGuid().ToString(); Name=$name; Icon=''; CalibrationId=$calibration.Id; Mappings=@() }
  $null=Initialize-GameFolders $game
  $null=Initialize-MappingSettings $game
 } else {
  $previousName=$game.Name; $game.Name=$name
  try { $null=Initialize-GameFolders $game } catch { $game.Name=$previousName; throw }
  if ($draft.Icon -and $draft.Icon -ne $game.Icon) { $draft.Icon=$game.Icon }
  (Current-Calibration).Name=$name
 }
 $game | Add-Member -NotePropertyName ProcessPath -NotePropertyValue ([string]$draft.ProcessPath) -Force
 if ($draft.FromProcess) {
  $draft.Icon=$game.AssetFolder+'/icon/icon.png'
  [RecoilStudio.GameProcess]::WriteIcon((Join-Path (Split-Path $script:storage -Parent) $draft.Icon),[byte[]]$processIconBytes)
 } elseif ($draft.Path) {
  $draft.Icon=Import-GameIcon $draft.Path $game
 }
 $game.Icon=$draft.Icon
 if (!$game.Icon -and !$creating) {
  $iconPath=Join-Path (Split-Path $script:storage -Parent) ($game.AssetFolder+'/icon/icon.png')
  if (Test-Path -LiteralPath $iconPath) { [IO.File]::Delete($iconPath) }
 }
 Set-GameSensitivityInfo $game $dialog.FindName('HipSensitivityInput').Text $dialog.FindName('AdsSensitivityInput').Text
 Set-GameFovInfo $game $dialog.FindName('HipFovInput').Text $dialog.FindName('AdsFovInput').Text
 Set-GameRecoilEnabled $game ([bool]$dialog.FindName('UseRecoilInput').IsChecked)
 $game | Add-Member -NotePropertyName ShowCrosshair -NotePropertyValue ([bool]$dialog.FindName('ShowCrosshairInput').IsChecked) -Force
 $game | Add-Member -NotePropertyName UseSecondScope -NotePropertyValue ([bool]$dialog.FindName('UseSecondScopeInput').IsChecked) -Force
 $game | Add-Member -NotePropertyName ScopeSwitchKey -NotePropertyValue ([string]$draft.ScopeSwitchKey) -Force
 $game | Add-Member -NotePropertyName ResetScopeOnRightRelease -NotePropertyValue ([bool]$dialog.FindName('ResetScopeOnRightReleaseInput').IsChecked) -Force
 $game | Add-Member -NotePropertyName UseSideScope -NotePropertyValue ([bool]$dialog.FindName('UseSideScopeInput').IsChecked) -Force
 $game | Add-Member -NotePropertyName SideScopeSwitchKey -NotePropertyValue ([string]$draft.SideScopeSwitchKey) -Force
 if ($creating) {
  $previousGames=$script:state.Games
  $previousCalibrations=$script:library.Calibrations
  $previousGameId=$script:state.ActiveGameId
  $previousWeaponId=$script:state.ActiveId
  $script:state.Games=@($previousGames)+@($game)
  $script:library.Calibrations=@($previousCalibrations)+@($calibration)
  $script:state.ActiveGameId=$game.Id
  $script:state.ActiveId=''
  try { Save-State } catch {
   $script:state.Games=$previousGames
   $script:library.Calibrations=$previousCalibrations
   $script:state.ActiveGameId=$previousGameId
   $script:state.ActiveId=$previousWeaponId
   throw
  }
 }
 $GameTabs.SelectedItem=if (Test-GameRecoilEnabled $game) { $RecoilTab } else { $MappingTab }
 Refresh-Games
 if (!$creating) { Save-State }
}

$script:gameCreationEditor=$null
function Close-GameCreation {
 if (!$script:gameCreationEditor) { return }
 $editor=$script:gameCreationEditor
 $script:gameCreationEditor=$null
 $NewGameHost.Content=$null
 $editor.Close()
 if ($NewGameTab.IsSelected) {
  $GameTabs.SelectedItem=if (Test-GameRecoilEnabled (Current-Game)) { $RecoilTab } else { $MappingTab }
 }
}

function Open-GameCreation {
 Commit-CurveTable
 Close-NewWeaponForm
 Stop-Recoil; $script:recoilLatched=$true; Stop-Measurement
 if ($script:gameCreationEditor) { $null=$script:gameCreationEditor.FindName('NameInput').Focus(); return }
 $editor=New-GameEditorWindow $null
 $view=$editor.Content
 $editor.Content=$null
 $view.MaxHeight=[double]::PositiveInfinity
 $editor.FindName('CreateGameTitle').Visibility='Visible'
 $cancel=$editor.FindName('CancelGameEditor')
 $cancel.IsCancel=$false
 $cancel.Visibility='Visible'
 $cancel.Add_Click({ Close-GameCreation; $null=$AddGame.Focus() })
 $editor.FindName('Upload').Add_Click({
  try { Select-GameEditorIcon $script:gameCreationEditor $window } catch { Notify-Error $_ }
 })
 $editor.FindName('Accept').Add_Click({
  $editor=$script:gameCreationEditor
  try { Save-GameEditor $editor $null } catch { $editor.FindName('ErrorLabel').Text=$_.Exception.Message }
 })
 $view.Add_PreviewKeyDown({
  param($sender,$eventArgs)
  if ($eventArgs.Key -eq [Windows.Input.Key]::Escape) {
   Close-GameCreation
   $null=$AddGame.Focus()
   $eventArgs.Handled=$true
  }
 })
 $script:gameCreationEditor=$editor
 $NewGameHost.Content=$view
 $GameTabs.SelectedItem=$NewGameTab
 $ProfileDetailsScroll.ScrollToTop()
 $null=$editor.FindName('NameInput').Focus()
}

function Show-GameEditor([bool]$edit) {
 if (!$edit) { Open-GameCreation; return }
 Stop-Recoil; $script:recoilLatched=$true; Stop-Measurement
 $game=Current-Game
 $dialog=New-GameEditorWindow $game; $dialog.Owner=$window
 $dialog.FindName('Upload').Add_Click({ Select-GameEditorIcon $dialog $dialog })
 $dialog.FindName('Accept').Add_Click({
  try { Save-GameEditor $dialog $game; $dialog.DialogResult=$true }
  catch { $dialog.FindName('ErrorLabel').Text=$_.Exception.Message }
 })
 $null=$dialog.ShowDialog()
}

function Confirm-GameProfileDeletion($game) {
 $message='Spiel „'+$game.Name+'“ mit seinen Waffenprofilen, Einstellungen und ungenutzten Kalibrierungen dauerhaft löschen?'
 return [Windows.MessageBox]::Show($window,$message,'Spiel löschen','YesNo','Warning','No') -eq 'Yes'
}

function Get-GameProfileMenuGame {
 $tile=$script:gameProfileMenuTarget
 if (!$tile -or [Windows.Controls.ItemsControl]::ItemsControlFromItemContainer($tile) -ne $GameList) { return }
 return @($script:state.Games | Where-Object Id -eq $tile.Tag)[0]
}

$script:gameProfileMenu=$window.FindResource('GameProfileMenu')
$script:gameProfileMenuTarget=$null
$script:gameMenuCalibration=@($script:gameProfileMenu.Items | Where-Object Tag -eq 'Calibrate')[0]
$script:gameMenuDelete=@($script:gameProfileMenu.Items | Where-Object Tag -eq 'Delete')[0]
$script:gameProfileMenu.Add_Opened({
 $script:gameProfileMenuTarget=$this.PlacementTarget
 $script:gameMenuCalibration.Visibility=if (Test-GameRecoilEnabled (Get-GameProfileMenuGame)) { 'Visible' } else { 'Collapsed' }
 $script:gameMenuDelete.IsEnabled=@($script:state.Games).Count -gt 1
})
($script:gameProfileMenu.Items | Where-Object Tag -eq 'Edit').Add_Click({ try {
 $game=Get-GameProfileMenuGame
 $script:gameProfileMenu.IsOpen=$false
 if (!$game) { return }
 if ($game.Id -ne $script:state.ActiveGameId) { Select-Game $game.Id }
 Close-GameCreation
 Show-GameEditor $true
} catch { Notify-Error $_ } })
$script:gameMenuCalibration.Add_Click({ try {
 $game=Get-GameProfileMenuGame
 $script:gameProfileMenu.IsOpen=$false
 if (!(Test-GameRecoilEnabled $game)) { return }
 if ($game.Id -ne $script:state.ActiveGameId) { Select-Game $game.Id }
 Stop-Recoil
 $script:recoilLatched=$true
 $GameTabs.SelectedItem=$CalibrationTab
 Refresh-CalibrationLists
} catch { Notify-Error $_ } })
$script:gameMenuDelete.Add_Click({ try {
 $game=Get-GameProfileMenuGame
 $script:gameProfileMenu.IsOpen=$false
 if ($game -and @($script:state.Games).Count -gt 1 -and (Confirm-GameProfileDeletion $game)) { Remove-GameData $game.Id }
} catch { Notify-Error $_ } })

function Refresh-GameProcessChoices($dialog,[scriptblock]$readProcesses=$null) {
 $draft=$dialog.Tag
 # Read first: if enumeration fails, preserve the old list and user's draft.
 $processes=if($readProcesses){@(& $readProcesses)}else{@(Get-GameProcesses)}
 $choices=@([pscustomobject]@{Path='';Label='Kein Prozess · Ausgabe gesperrt'})+@($processes | Sort-Object Label)
 if($draft.ProcessPath -and $draft.ProcessPath -notin $choices.Path){$choices+= [pscustomobject]@{Path=$draft.ProcessPath;Label=([IO.Path]::GetFileName($draft.ProcessPath)+' · gespeichert / derzeit nicht sichtbar')}}
 $draft | Add-Member -NotePropertyName RefreshingProcesses -NotePropertyValue $true -Force
 try{
  $control=$dialog.FindName('GameProcessChoice');$control.ItemsSource=$choices
  $control.SelectedItem=@($choices | Where-Object Path -eq $draft.ProcessPath)[0]
 }finally{$draft.RefreshingProcesses=$false}
}
