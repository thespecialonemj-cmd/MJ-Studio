function Initialize-CaptureKeys {
 $mouse=@{ MouseLeft=1; MouseRight=2; MouseMiddle=4; MouseX1=5; MouseX2=6 }
 foreach($name in $mouse.Keys) { $script:keyMap[$name]=$mouse[$name] }
 foreach($code in 8..254) {
  if($code -in @(160,161,162,163,164,165) -or $code -in $script:keyMap.Values) { continue }
  $key=[Windows.Input.KeyInterop]::KeyFromVirtualKey($code)
  if($key -ne [Windows.Input.Key]::None) { $script:keyMap[$key.ToString()]=$code }
 }
}
function Get-CapturedKeyName([int]$code) {
 $code=switch($code) {160 {16};161 {16};162 {17};163 {17};164 {18};165 {18};default {$code}}
 if($code -eq 119) { throw 'F8 bleibt für die Kalibrierung reserviert.' }
 $name=@($script:keyMap.Keys | Where-Object { $script:keyMap[$_] -eq $code } | Sort-Object)[0]
 if(!$name) { throw 'Diese Eingabe wird nicht unterstützt.' }
 return $name
}
function Get-MouseCaptureCode([Windows.Input.MouseButton]$button) {
 switch($button) { Left {1}; Right {2}; Middle {4}; XButton1 {5}; XButton2 {6} }
}
function New-StanceKeyAliases {
 $aliases=@{}
 foreach($key in $script:keyMap.Keys) {
  $label=Get-KeyDisplayName $key
  if($label -eq ','){$label='Komma'}
  if($aliases.ContainsKey($label) -or ($script:keyMap.ContainsKey($label) -and $script:keyMap[$label] -ne $script:keyMap[$key])){
   $aliases[$label]=$null
  }else{$aliases[$label]=$key}
  $aliases[('Taste 0x{0:X2}' -f $script:keyMap[$key])]=$key
 }
 return $aliases
}
function Resolve-StanceKeyName([string]$text) {
 if($script:keyMap.ContainsKey($text)){return $text}
 return $script:stanceKeyAliases[$text]
}
function Format-StanceKeyText($keys) {
 $labels=foreach($key in $keys){
  $label=Get-KeyDisplayName $key
  if($label -eq ','){$label='Komma'}
  $resolved=Resolve-StanceKeyName $label
  if($resolved -and $script:keyMap[$resolved] -eq $script:keyMap[$key]){$label}
  else{'Taste 0x{0:X2}' -f $script:keyMap[$key]}
 }
 return $labels -join ', '
}
function Get-StanceKeycapLabels([string]$text) {
 foreach($part in ($text -split ',')){
  $key=$part.Trim()
  if(!$key){continue}
  $resolved=Resolve-StanceKeyName $key
  if($resolved){Get-KeyDisplayName $resolved}else{$key}
 }
}
function Get-CapturedStanceKeys([string]$stance,[string]$key) {
 if($stance -notin @('Standing','Crouching')) { throw 'Ungültige Haltung.' }
 $standingText=$StandingKeys.Text;$crouchingText=$CrouchingKeys.Text
 if($stance -eq 'Standing') {$standingText+=', '+$key} else {$crouchingText+=', '+$key}
 $standing=@(Read-Keys $standingText -DisplayNames); $crouching=@(Read-Keys $crouchingText -DisplayNames)
 foreach($a in $standing) { foreach($b in $crouching) { if($script:keyMap[$a] -eq $script:keyMap[$b]) { throw "Die Eingabe $(Get-KeyDisplayName $key) ist bereits der anderen Haltung zugeordnet." } } }
 [pscustomobject]@{Standing=$standing;Crouching=$crouching}
}
function Test-CaptureCandidate($draft,[string]$key) {
 if($draft.Mode -eq 'Global') { $null=Get-CapturedStanceKeys $draft.Stance $key; return }
 if($draft.Mode -eq 'Autoclicker') { Test-AutoclickerKey $key; return }
 if($draft.Mode -eq 'AnalogMovement') { Test-AnalogSneakKey $key; return }
 if($draft.Mode -in @('ScopeSwitch','Crosshair','GlobalToggle')) { return }
 if($draft.Mode -ne 'Mapping' -or $draft.Field -notin @('Input','Output')) { throw 'Ungültige Aufnahme.' }
 $globalRow=Test-GlobalMappingRow $draft.Row
 $scopeRows=if($globalRow){$script:globalMappingRows}else{$script:mappingRows}
 $rows=@(foreach($row in $scopeRows) {
  $copy=[pscustomobject]@{Input=$row.Input;Output=$row.Output;Enabled=[bool]$row.Enabled;HoldEnabled=[bool]$row.HoldEnabled}
  if([object]::ReferenceEquals($row,$draft.Row)) { $copy.($draft.Field)=$key }
  $copy
 })
 $null=Read-MappingRows $rows -AllowCombinations:(!$globalRow)
}
function Set-CaptureCandidate($dialog,[int]$code,[Windows.Input.ModifierKeys]$modifiers=[Windows.Input.ModifierKeys]::None) {
 $draft=$dialog.Tag
 if(!$draft.Armed -or !$draft.Recording) { return }
 try {
  $key=Get-CapturedKeyName $code
  if ($draft.AllowCombination -and $modifiers -ne [Windows.Input.ModifierKeys]::None) {
   if ($modifiers -band [Windows.Input.ModifierKeys]::Windows) { throw 'Für Kombinationen stehen Strg, Umschalt und Alt zur Verfügung.' }
   $parts=@(foreach ($modifier in @('Control','Shift','Alt')) {
    if ($modifiers -band [Windows.Input.ModifierKeys]::$modifier) {
     if ($modifier -eq 'Control') { 'Ctrl' } else { $modifier }
    }
   })
   $key=($parts+@($key)) -join '+'
   $null=Get-MappingOutputCode $key -AllowCombinations
  }
  Test-CaptureCandidate $draft $key
  if($draft.Mode -eq 'Global') { Add-CapturedHotkey $draft.Stance $key }
  elseif($draft.Mode -eq 'Autoclicker') { Set-AutoclickerKey $key }
  elseif($draft.Mode -eq 'GlobalToggle') { Set-GlobalToggleHotkey $draft.Field $key }
  elseif($draft.Mode -eq 'AnalogMovement') { Add-AnalogSneakKey $key }
  elseif($draft.Mode -eq 'Crosshair') { Set-CrosshairHideKey $key }
  elseif($draft.Mode -eq 'Mapping') { Set-CapturedMapping $draft.Row $draft.Field $key }
  $draft.Key=$key; $draft.Recording=$false
  $draft.Timer.Stop()
  $label=if ($draft.AllowCombination -and $modifiers) { Get-MappingCombinationLabel $key } else { Get-KeyLabel $code }
  if(!$label) { $label=$key }
  $dialog.FindName('CapturedInput').Text=$label
  $dialog.DialogResult=$true
 } catch {
  $dialog.FindName('CaptureHint').Text=$_.Exception.Message
 }
}
function New-KeyCaptureWindow($draft) {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Eingabe aufnehmen" Width="500" Height="310" ResizeMode="NoResize" WindowStartupLocation="CenterOwner" Background="#171D26" Foreground="#E7EDF7" Focusable="True">
 <Grid Margin="24"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <TextBlock x:Name="CaptureTitle" Text="Taste oder Maustaste aufnehmen" FontSize="20" FontWeight="SemiBold"/>
  <TextBlock x:Name="CaptureHint" Grid.Row="1" Text="Bitte zuerst alle Tasten und Maustasten loslassen." TextWrapping="Wrap" Foreground="#A4B4C9" Margin="0,12,0,12"/>
  <Border Grid.Row="2" CornerRadius="8" Background="#222A36" Padding="16"><TextBlock x:Name="CapturedInput" Text="Warte auf Eingabe …" FontSize="22" Foreground="#60CDFF" VerticalAlignment="Center" HorizontalAlignment="Center"/></Border>
  <StackPanel Grid.Row="3" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0"><Button x:Name="CaptureCancel" CommandParameter="Cancel" Content="Abbrechen" IsCancel="True"/></StackPanel>
 </Grid>
</Window>
'@
 $dialog=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $owner=if ($draft.Owner) { $draft.Owner } else { $window }
 if ($owner.IsVisible) { $dialog.Owner=$owner }
 $dialog.Icon=$window.Icon; $dialog.FontFamily=$window.FontFamily; $dialog.FontSize=$window.FontSize
 $dialog.Resources.MergedDictionaries.Add($script:fluentTheme)
 $dialog.Tag=$draft
 $dialog.FindName('CaptureTitle').Text=if($draft.Mode -eq 'Global') { 'Hotkey hinzufügen · '+$(if($draft.Stance -eq 'Standing') {'Stehen'} else {'Knien'}) } elseif($draft.Mode -eq 'Autoclicker') { 'Autoclicker · Hotkey aufnehmen' } elseif($draft.Mode -eq 'AnalogMovement') { 'Schleichtaste aufnehmen' } elseif($draft.Mode -eq 'ScopeSwitch') { 'Scope-Wechsel aufnehmen' } elseif($draft.Mode -eq 'Crosshair') { 'Crosshair · Hotkey aufnehmen' } else { 'Mapping · '+$(if($draft.Field -eq 'Input') {'Eingabe'} else {'Ausgabe'}) }
 $timer=[Windows.Threading.DispatcherTimer]::new();$timer.Interval=[TimeSpan]::FromMilliseconds(50);$draft.Timer=$timer
 if($draft.Mode -eq 'GlobalToggle') { $dialog.FindName('CaptureTitle').Text=$script:globalToggleHotkeys[$draft.Field].Title+' · Hotkey aufnehmen' }
 $timer.Add_Tick({
  if($dialog.Tag.Recording -and !$dialog.Tag.Armed -and @([MouseNative]::CurrentInputs()).Count -eq 0) {
   $dialog.Tag.Armed=$true
   $dialog.FindName('CaptureHint').Text=if ($dialog.Tag.AllowCombination) {
    'Eine Taste drücken oder hier klicken. Für eine Kombination dabei Strg, Umschalt oder Alt gedrückt halten.'
   } else { 'Jetzt eine Taste drücken oder hier klicken. Eine gültige Eingabe wird sofort gespeichert und dieses Fenster geschlossen.' }
  }
 }.GetNewClosure())
 $dialog.Add_Loaded({$this.Tag.Timer.Start();$null=$this.Focus()})
 $dialog.Add_Closed({$this.Tag.Timer.Stop()})
 $dialog.Add_SourceInitialized({[MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle)})
 $dialog.Add_PreviewKeyDown({param($sender,$eventArgs)
  if(!$sender.Tag.Recording -or !$sender.Tag.Armed) { return }
  $eventArgs.Handled=$true
  if($eventArgs.IsRepeat) { return }
  $key=if($eventArgs.Key -eq [Windows.Input.Key]::System) {$eventArgs.SystemKey} else {$eventArgs.Key}
  $code=[Windows.Input.KeyInterop]::VirtualKeyFromKey($key)
  if ($sender.Tag.AllowCombination) {
   if ($code -in @(16,17,18,160,161,162,163,164,165)) {
    $sender.Tag.PendingModifier=$code
    return
   }
   $sender.Tag.PendingModifier=0
   Set-CaptureCandidate $sender $code $eventArgs.KeyboardDevice.Modifiers
  } else { Set-CaptureCandidate $sender $code }
 })
 $dialog.Add_PreviewKeyUp({param($sender,$eventArgs)
  if (!$sender.Tag.AllowCombination -or !$sender.Tag.Recording -or !$sender.Tag.Armed -or !$sender.Tag.PendingModifier) { return }
  $key=if ($eventArgs.Key -eq [Windows.Input.Key]::System) { $eventArgs.SystemKey } else { $eventArgs.Key }
  $code=[Windows.Input.KeyInterop]::VirtualKeyFromKey($key)
  if ($code -eq $sender.Tag.PendingModifier) {
   $eventArgs.Handled=$true
   $sender.Tag.PendingModifier=0
   Set-CaptureCandidate $sender $code
  }
 })
 $dialog.Add_PreviewMouseDown({param($sender,$eventArgs)
  if(!$sender.Tag.Recording -or !$sender.Tag.Armed) { return }
  $node=$eventArgs.OriginalSource
  while($node -and $node -isnot [Windows.Controls.Primitives.ButtonBase]) {
   if($node -is [Windows.Media.Visual] -or $node -is [Windows.Media.Media3D.Visual3D]) {$node=[Windows.Media.VisualTreeHelper]::GetParent($node)} else {$node=[Windows.LogicalTreeHelper]::GetParent($node)}
  }
  if($node) { return }
  $eventArgs.Handled=$true
  if ($sender.Tag.AllowCombination) { $sender.Tag.PendingModifier=0 }
  Set-CaptureCandidate $sender (Get-MouseCaptureCode $eventArgs.ChangedButton) ([Windows.Input.Keyboard]::Modifiers)
 })
 $dialog.FindName('CaptureCancel').Add_Click({[Windows.Window]::GetWindow($this).Close()})
 return $dialog
}
function Show-KeyCapture([string]$mode,[string]$stance='',$row=$null,[string]$field='',[Windows.Window]$owner=$null) {
 Stop-Recoil;Stop-Measurement;$script:recoilLatched=$true
 $allowCombination=$mode -eq 'Mapping' -and $field -eq 'Output' -and !(Test-GlobalMappingRow $row)
 $draft=[pscustomobject]@{AllowCombination=$allowCombination;PendingModifier=0;Mode=$mode;Stance=$stance;Row=$row;Field=$field;Owner=$owner;Key='';Armed=$false;Recording=$true;Timer=$null}
 $dialog=New-KeyCaptureWindow $draft
 $script:capturingHotkey=$true
 try { Update-MappingContext; if($dialog.ShowDialog()) { return $draft.Key } }
 finally { $draft.Timer.Stop();$null=[MouseNative]::DrainInputEvents();$script:capturingHotkey=$false;Update-MappingContext }
}
function Add-CapturedHotkey([string]$stance,[string]$key) {
 $key=Get-CapturedKeyName ([int]$script:keyMap[$key])
 $keys=Get-CapturedStanceKeys $stance $key
 $previousStanding=$script:state.StandingKeys;$previousCrouching=$script:state.CrouchingKeys
 $script:state.StandingKeys=$keys.Standing;$script:state.CrouchingKeys=$keys.Crouching
 try {Save-State} catch {$script:state.StandingKeys=$previousStanding;$script:state.CrouchingKeys=$previousCrouching;throw}
 $StandingKeys.Text=Format-StanceKeyText $keys.Standing
 $CrouchingKeys.Text=Format-StanceKeyText $keys.Crouching
}
function Show-StanceKeyCapture([string]$stance) {
 $null=Show-KeyCapture 'Global' $stance
}
function Set-CapturedMapping($row,[string]$field,[string]$key) {
 $draft=[pscustomobject]@{Mode='Mapping';Row=$row;Field=$field}
 Test-CaptureCandidate $draft $key
 $previous=$row.$field;$row.$field=$key
 $globalRow=Test-GlobalMappingRow $row
 try {if($globalRow){Save-GlobalMappingRows}else{Save-MappingRows}} catch {$row.$field=$previous;throw}
 if ($field -eq 'Output' -and $row.PSObject.Properties['OutputChoices']) { Update-MappingRowOutputChoices $row }
 if($globalRow){$GlobalMappingTable.Items.Refresh()}else{$MappingTable.Items.Refresh()}
}
function Show-MappingKeyCapture($row,[string]$field) {
 $null=Show-KeyCapture 'Mapping' '' $row $field
}
function Update-StanceHotkeys($pressed,[bool]$typing,[bool]$rightMouseDown=([MouseNative]::IsButtonHeld(2))) {
 if(!(Test-GameProcessForeground) -or !(Test-GameRecoilEnabled (Current-Game)) -or !$HotkeysEnabled.IsChecked -or $typing -or $script:measuring -or $script:capturingHotkey) {return}
 $stand=$false;$crouch=$false
 foreach($key in $script:state.StandingKeys) {
  $code=$script:keyMap[$key]
  if($code -in @(16,160,161) -and $rightMouseDown){continue}
  if($pressed[$code]){$stand=$true}
 }
 foreach($key in $script:state.CrouchingKeys) {
  $code=$script:keyMap[$key]
  if($code -in @(16,160,161) -and $rightMouseDown){continue}
  if($pressed[$code]){$crouch=$true}
 }
 if($stand -and $crouch) {$Status.Text='Gleichzeitige Haltungstasten: Auswahl bleibt erhalten.'}
 elseif($stand) {$script:stance='Standing';$ActiveStance.Text='Stehen'}
 elseif($crouch) {$script:stance='Crouching';$ActiveStance.Text='Knien'}
}
