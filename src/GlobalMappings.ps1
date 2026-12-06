function Initialize-GlobalMappingSettings($state) {
 if(!$state.PSObject.Properties['GlobalMappings']){$state|Add-Member -NotePropertyName GlobalMappings -NotePropertyValue @()}
 if(!$state.PSObject.Properties['GlobalMappingHoldMs']){$state|Add-Member -NotePropertyName GlobalMappingHoldMs -NotePropertyValue 300}
 foreach($row in $state.GlobalMappings){if(!$row.PSObject.Properties['HoldEnabled']){$row|Add-Member -NotePropertyName HoldEnabled -NotePropertyValue $false}}
}
function Test-GlobalMappingRow($row) {
 foreach($item in $script:globalMappingRows){if([object]::ReferenceEquals($item,$row)){return $true}}
 return $false
}
function Get-EffectiveMappings($globalRows,$gameRows,[int]$globalMs,[int]$gameMs) {
 $result=@();$used=@{}
 foreach($scope in @([pscustomobject]@{Rows=$globalRows;Delay=$globalMs;AllowCombinations=$false},[pscustomobject]@{Rows=$gameRows;Delay=$gameMs;AllowCombinations=$true})){
  foreach($row in (Read-MappingRows $scope.Rows -AllowCombinations:$scope.AllowCombinations)){
   if(!$row.Enabled){continue}
   $code=$script:mappingKeyMap[$row.Input]
   if($used.ContainsKey($code)){continue}
   $used[$code]=$true
   $result+=[pscustomobject]@{Input=$row.Input;Output=$row.Output;DelayMs=$(if($row.HoldEnabled){Read-MappingHoldMs $scope.Delay}else{0})}
  }
 }
 return ,$result
}
function Refresh-GlobalMappings {
 Initialize-GlobalMappingSettings $script:state
 $script:loadingGlobalMapping=$true
 try{
  Set-MappingRowEditor $GlobalMappingTable $null
  $script:globalMappingRows.Clear()
  foreach($row in $script:state.GlobalMappings){$script:globalMappingRows.Add((New-MappingRow $row.Input $row.Output $row.Enabled $row.HoldEnabled))}
  $GlobalMappingHoldInput.Text=[string]$script:state.GlobalMappingHoldMs
  $script:globalMappingInvalid=$false
  $GlobalMappingStatus.Text='Globale Zuordnungen gelten für alle Spiele und Waffen.';$GlobalMappingStatus.Foreground='#92A4BD'
 }finally{$script:loadingGlobalMapping=$false}
}
function Save-GlobalMappingRows {
 $duration=Read-MappingHoldMs $GlobalMappingHoldInput.Text
 $parsed=Read-MappingRows $script:globalMappingRows
 $oldRows=$script:state.GlobalMappings;$oldMs=$script:state.GlobalMappingHoldMs
 $script:state.GlobalMappings=$parsed;$script:state.GlobalMappingHoldMs=$duration
 try{Save-State}catch{$script:state.GlobalMappings=$oldRows;$script:state.GlobalMappingHoldMs=$oldMs;throw}
 $script:globalMappingInvalid=$false;Apply-GameMapping
 $GlobalMappingStatus.Text='Automatisch gespeichert · '+(Get-Date -Format 'HH:mm:ss');$GlobalMappingStatus.Foreground='#66E0C2'
}
function Try-SaveGlobalMapping {
 if($script:loadingGlobalMapping){return}
 try{Save-GlobalMappingRows}catch{
  $script:globalMappingInvalid=$true;[RecoilStudio.KeyboardMapping]::Stop()
  $GlobalMappingStatus.Text='Mapping pausiert: '+$_.Exception.Message;$GlobalMappingStatus.Foreground='#F4C77D'
 }
}
function Save-MappingTableScope($table) {
 if($table -eq $GlobalMappingTable){Try-SaveGlobalMapping}else{Try-SaveMapping}
}
function Test-MappingTableLoading($table) {
 if($table -eq $GlobalMappingTable){return $script:loadingGlobalMapping}
 return $script:loadingMapping
}
function Set-MappingRowEditor($table,$item) {
 $previous=$table.Resources['EditingMapping']
 if($null -ne $previous){
  $row=$table.ItemContainerGenerator.ContainerFromItem($previous)
  if($row){$row.Tag=$false}
 }
 if($null -eq $item){$table.Resources.Remove('EditingMapping');return}
 $table.Resources['EditingMapping']=$item
 $table.SelectedItem=$item
 $table.ScrollIntoView($item)
 $row=$table.ItemContainerGenerator.ContainerFromItem($item)
 if($row){$row.Tag=$true}
}
function Connect-MappingTable($table) {
 $templates=@('CompactMappingStatusCell','CompactMappingInputCell','CompactMappingOutputCell','CompactMappingDelayCell')
 for($index=0;$index -lt $templates.Count;$index++){
  $table.Columns[$index].CellTemplate=$window.FindResource($templates[$index])
 }
 $table.Add_LoadingRow({param($sender,$eventArgs)
  $eventArgs.Row.Tag=[object]::ReferenceEquals($eventArgs.Row.Item,$sender.Resources['EditingMapping'])
 })
 $table.Add_SizeChanged({param($sender,$eventArgs)
  if(!$eventArgs.WidthChanged -or $sender.ActualWidth -lt 200){return}
  $fixedWidth=$sender.Columns[0].Width.Value+$sender.Columns[3].MinWidth
  $available=$sender.ActualWidth-$fixedWidth-[Windows.SystemParameters]::VerticalScrollBarWidth-2
  foreach($index in 1,2){
   $column=$sender.Columns[$index]
   $width=[math]::Max($column.MinWidth,[math]::Min(224.0,[math]::Floor($available/2)))
   if($column.Width.Value -ne $width -or !$column.Width.IsAbsolute){$column.Width=[Windows.Controls.DataGridLength]::new($width)}
  }
 })

 $table.AddHandler([Windows.Controls.Primitives.Selector]::SelectionChangedEvent,[Windows.Controls.SelectionChangedEventHandler]{param($sender,$eventArgs)
  if(Test-MappingTableLoading $sender){return}
  $control=$eventArgs.OriginalSource
  if($control -isnot [Windows.Controls.ComboBox] -or !$control.SelectedItem){return}
  $row=$control.DataContext;$field=[string]$control.Tag
  $key=[string]$control.SelectedItem.Key
  if(!$key -or $field -notin @('Input','Output') -or $row.$field -eq $key){return}
  $row.$field=$key;Save-MappingTableScope $sender
 })
 $table.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$eventArgs)
  if(Test-MappingTableLoading $sender){return}
  $control=$eventArgs.OriginalSource
  if($control -is [Windows.Controls.Button] -and $control.Tag -eq 'EditMapping'){
   $eventArgs.Handled=$true
   if([object]::ReferenceEquals($control.DataContext,$sender.Resources['EditingMapping'])){
    Set-MappingRowEditor $sender $null
   }else{
    Set-MappingRowEditor $sender $control.DataContext
   }
   return
  }

  if($control -is [Windows.Controls.Button] -and [string]$control.Tag -in @('CaptureInput','CaptureOutput')){
   $eventArgs.Handled=$true;$field=if($control.Tag -eq 'CaptureInput'){'Input'}else{'Output'}
   try{Show-MappingKeyCapture $control.DataContext $field}catch{
    $status=if($sender -eq $GlobalMappingTable){$GlobalMappingStatus}else{$MappingStatus};$status.Text=$_.Exception.Message
   }
   return
  }
  if($control -is [Windows.Controls.RadioButton] -and $control.Tag -in @('ImmediateMapping','DelayedMapping')){
   $delay=$control.Tag -eq 'DelayedMapping'
   if($control.IsChecked -and $control.DataContext.HoldEnabled -ne $delay){
    $control.DataContext.HoldEnabled=$delay
    Save-MappingTableScope $sender
   }
  }elseif($control -is [Windows.Controls.CheckBox]){
   $control.DataContext.Enabled=[bool]$control.IsChecked
   Save-MappingTableScope $sender
  }
 })
}
function Initialize-GlobalMappingUI {
 $script:globalMappingRows=[Collections.ObjectModel.ObservableCollection[object]]::new()
 $script:globalMappingInvalid=$false;$script:loadingGlobalMapping=$true
 $GlobalMappingTable.ItemsSource=$script:globalMappingRows
 Connect-MappingTable $GlobalMappingTable
 $GlobalMappingHoldInput.Add_TextChanged({Try-SaveGlobalMapping})
 $AddGlobalMapping.Add_Click({
  $item=New-MappingRow '' '' $true $false
  $script:globalMappingRows.Add($item)
  Set-MappingRowEditor $GlobalMappingTable $item
  $GlobalMappingStatus.Text='Eingabe und Ausgabe für die globale Zuordnung auswählen.'
 })
 $DeleteGlobalMapping.Add_Click({
  $index=$GlobalMappingTable.SelectedIndex
  if($index -ge 0){
   if([object]::ReferenceEquals($GlobalMappingTable.SelectedItem,$GlobalMappingTable.Resources['EditingMapping'])){Set-MappingRowEditor $GlobalMappingTable $null}
   $script:globalMappingRows.RemoveAt($index);Try-SaveGlobalMapping
  }
 })
 Refresh-GlobalMappings
}
