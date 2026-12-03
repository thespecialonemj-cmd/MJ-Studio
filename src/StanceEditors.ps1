# Each visible stance owns its rows, validation state and original profile ID.
$script:stanceEditors=@(
 [pscustomobject]@{Stance='Standing';Rows=$script:curveRows;Table=$CurveTable;Canvas=$CurveCanvas;Status=$CurveInputStatus;Hint=$CurveMigrationHint;Add=$AddCurvePoint;Delete=$DeleteCurvePoint;Copy=$CopyCurve;Paste=$PasteCurve;OwnerId='';CurveProperty='';Invalid=$false;Saving=$false},
 [pscustomobject]@{Stance='Crouching';Rows=[Collections.ObjectModel.ObservableCollection[object]]::new();Table=$CrouchingCurveTable;Canvas=$CrouchingCurveCanvas;Status=$CrouchingCurveInputStatus;Hint=$CrouchingCurveMigrationHint;Add=$CrouchingAddCurvePoint;Delete=$CrouchingDeleteCurvePoint;Copy=$CrouchingCopyCurve;Paste=$CrouchingPasteCurve;OwnerId='';CurveProperty='';Invalid=$false;Saving=$false}
)
function Update-CurveValidity {
 $script:curveInputInvalid=@($script:stanceEditors | Where-Object Invalid).Count -gt 0
}
function Resize-StanceColumns($Editor) {
 if($Editor.Table.ActualWidth -lt 260){return}
 # A vertical scrollbar may appear as rows are added; reserve its width.
 $width=[math]::Max(80.0,[math]::Floor(($Editor.Table.ActualWidth-[Windows.SystemParameters]::VerticalScrollBarWidth-2)/3))
 foreach($column in $Editor.Table.Columns){
  if($column.Width.UnitType -ne [Windows.Controls.DataGridLengthUnitType]::Pixel -or [math]::Abs($column.Width.Value-$width) -gt 0.5){
   $column.Width=[Windows.Controls.DataGridLength]::new($width,[Windows.Controls.DataGridLengthUnitType]::Pixel)
  }
 }
}
function Refresh-StanceEditors($profile) {
 foreach($editor in $script:stanceEditors) {
  $editor.OwnerId=if($profile){$profile.Id}else{''}
  $scope=$script:scopeEditorIndex+1
  $editor.CurveProperty=Get-ScopeCurveProperty $editor.Stance $scope
  $editor.Invalid=$false
  $editor.Status.Text='Werte werden nach der Eingabe automatisch gespeichert · Enter, Tab oder Feld verlassen.'
  $editor.Status.Foreground='#92A4BD'
  $editor.Rows.Clear();$editor.Canvas.Children.Clear();$editor.Hint.Text=''
  foreach($control in @($editor.Table,$editor.Add,$editor.Copy,$editor.Paste)){$control.IsEnabled=$null -ne $profile}
  $editor.Delete.IsEnabled=$false
  if(!$profile){continue}
  foreach($row in (Get-ScopeCurve $profile $editor.Stance $scope)){$editor.Rows.Add([pscustomobject]@{Speed=$row.Speed;Angle=$row.Angle;DurationMs=$row.DurationMs})}
  $editor.Delete.IsEnabled=$editor.Rows.Count -gt 1
  if($scope -eq 1 -and $profile.LegacyCounts -and @($profile.LegacyCounts.($editor.Stance)).Count){$editor.Hint.Text='Alte Kurve gesichert. Für die automatische Umrechnung zuerst das Spiel kalibrieren. Alternativ hier neue Punkte anlegen.'}
  Draw-Curve $editor
 }
 Update-CurveValidity
}
function Commit-CurveTable($Editor=$null) {
 $editors=if($null -ne $Editor){@($Editor)}else{$script:stanceEditors}
 foreach($item in $editors){
  if(!$item.Table.CommitEdit([Windows.Controls.DataGridEditingUnit]::Cell,$true) -or !$item.Table.CommitEdit([Windows.Controls.DataGridEditingUnit]::Row,$true)){throw 'Bitte die aktuelle Tabellenzelle prüfen.'}
 }
}
function Save-CurveTable([switch]$SkipCommit,$Editor=$script:stanceEditors[0]) {
 if($Editor.Saving -or $script:loadingCurve){return}
 $profile=@($script:state.Profiles | Where-Object Id -eq $Editor.OwnerId)[0]
 if(!$profile){return}
 $Editor.Saving=$true
 try {
  if(!$SkipCommit){Commit-CurveTable $Editor}
  $parsed=Read-CurveRows $Editor.Rows
  $stance=$Editor.Stance
  $property=$Editor.CurveProperty
  $entry=$profile.PSObject.Properties[$property]
  $previous=$entry.Value
  $legacy=if($property -eq $stance){$profile.LegacyCounts}
  Stop-Recoil;$script:recoilLatched=$true
  $profile | Add-Member -NotePropertyName $property -NotePropertyValue $parsed -Force
  if($legacy){
   $updatedLegacy=[pscustomobject]@{Standing=$legacy.Standing;Crouching=$legacy.Crouching}
   $updatedLegacy.$stance=@();$profile.LegacyCounts=$updatedLegacy
   if(!@($updatedLegacy.Standing).Count -and !@($updatedLegacy.Crouching).Count){$profile.PSObject.Properties.Remove('LegacyCounts')}
  }
  try { Save-State } catch {
   if ($entry) { $profile.$property=$previous } else { $profile.PSObject.Properties.Remove($property) }
   if ($legacy) { $profile | Add-Member -NotePropertyName LegacyCounts -NotePropertyValue $legacy -Force }
   throw
  }
  $Editor.Invalid=$false;Update-CurveValidity
  $Editor.Status.Text='Automatisch gespeichert · '+(Get-Date -Format 'HH:mm:ss');$Editor.Status.Foreground='#60CDFF'
  $Editor.Delete.IsEnabled=$Editor.Rows.Count -gt 1
  if($property -ne $stance -or !$profile.LegacyCounts -or !@($profile.LegacyCounts.$stance).Count){$Editor.Hint.Text=''}
  Draw-Curve $Editor
 }catch{
  $Editor.Invalid=$true;Update-CurveValidity
  $Editor.Status.Text='Nicht gespeichert: '+$_.Exception.Message;$Editor.Status.Foreground='#F4C77D'
  throw
 }finally{$Editor.Saving=$false}
}
function Read-CurveClipboard {return [Windows.Clipboard]::GetText()}
function Write-CurveClipboard([string]$text){[Windows.Clipboard]::SetText($text)}
foreach($editor in $script:stanceEditors){
 $editor.Table.ItemsSource=$editor.Rows
 foreach($control in @($editor.Table,$editor.Canvas,$editor.Add,$editor.Delete,$editor.Copy,$editor.Paste)){$control.Tag=$editor}
 $editor.Table.Add_SizeChanged({param($sender,$eventArgs) Resize-StanceColumns $sender.Tag})
 $editor.Canvas.Add_SizeChanged({param($sender,$eventArgs) Draw-Curve $sender.Tag})
 $editor.Table.Add_SelectionChanged({param($sender,$eventArgs) Draw-Curve $sender.Tag})
 $editor.Table.Add_CellEditEnding({param($sender,$eventArgs)
  $item=$sender.Tag
  if($script:loadingCurve -or $item.Saving -or $eventArgs.EditAction -ne [Windows.Controls.DataGridEditAction]::Commit){return}
  Stop-Recoil;$script:recoilLatched=$true
  try{
   $binding=$eventArgs.EditingElement.GetBindingExpression([Windows.Controls.TextBox]::TextProperty)
   if($binding){$binding.UpdateSource()}
   Save-CurveTable -SkipCommit -Editor $item
  }catch{$item.Invalid=$true;Update-CurveValidity;$item.Status.Text='Nicht gespeichert: '+$_.Exception.Message;$item.Status.Foreground='#F4C77D'}
 })
 $editor.Add.Add_Click({param($sender,$eventArgs) try{
  $item=$sender.Tag;Commit-CurveTable $item
  $item.Rows.Add([pscustomobject]@{Speed=5.0;Angle=180.0;DurationMs=100.0})
  Save-CurveTable -SkipCommit -Editor $item
  $item.Table.SelectedIndex=$item.Rows.Count-1;$item.Table.ScrollIntoView($item.Table.SelectedItem)
 }catch{Notify-Error $_}})
 $editor.Delete.Add_Click({param($sender,$eventArgs) try{
  $item=$sender.Tag;Commit-CurveTable $item;$index=$item.Table.SelectedIndex
  if($index -ge 0 -and $item.Rows.Count -gt 1){$item.Rows.RemoveAt($index);Save-CurveTable -SkipCommit -Editor $item;$item.Table.Items.Refresh()}
 }catch{Notify-Error $_}})
 $editor.Copy.Add_Click({param($sender,$eventArgs)
  $item=$sender.Tag
  try{
   Commit-CurveTable $item
   if(!(Current-Profile)){throw 'Bitte zuerst eine Waffe auswählen.'}
   Write-CurveClipboard (ConvertTo-CurveText $item.Rows)
   $item.Status.Text='Recoiltabelle kopiert.';$item.Status.Foreground='#60CDFF'
  }catch{$item.Status.Text=$_.Exception.Message;$item.Status.Foreground='#F4C77D'}
 })
 $editor.Paste.Add_Click({param($sender,$eventArgs)
  $item=$sender.Tag
  try{
   if(!(Current-Profile)){throw 'Bitte zuerst eine Waffe auswählen.'}
   $parsed=ConvertFrom-CurveText (Read-CurveClipboard)
   $item.Table.CancelEdit([Windows.Controls.DataGridEditingUnit]::Cell)|Out-Null
   $item.Table.CancelEdit([Windows.Controls.DataGridEditingUnit]::Row)|Out-Null
   $previous=@($item.Rows);Stop-Recoil;$script:recoilLatched=$true;$item.Rows.Clear()
   foreach($row in $parsed){$item.Rows.Add($row)}
   try{Save-CurveTable -SkipCommit -Editor $item}catch{
    $item.Rows.Clear();foreach($row in $previous){$item.Rows.Add($row)}
    $item.Invalid=$true;Update-CurveValidity;throw
   }
   $item.Table.SelectedIndex=0;$item.Table.ScrollIntoView($item.Table.SelectedItem)
  }catch{$item.Status.Text='Nicht eingefügt: '+$_.Exception.Message;$item.Status.Foreground='#F4C77D'}
 })
}
