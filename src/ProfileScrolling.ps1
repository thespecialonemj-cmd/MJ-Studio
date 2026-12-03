function Get-ProfileWheelParent($element) {
 if($element -is [Windows.Media.Visual] -or $element -is [Windows.Media.Media3D.Visual3D]) {
  return [Windows.Media.VisualTreeHelper]::GetParent($element)
 }
 if($element -is [Windows.ContentElement]) {
  $parent=[Windows.ContentOperations]::GetParent($element)
  if($parent){return $parent}
  if($element -is [Windows.FrameworkContentElement]){return $element.Parent}
 }
 return [Windows.LogicalTreeHelper]::GetParent($element)
}
function Connect-PageScrolling($viewer) {
$viewer.Add_PreviewMouseWheel({param($sender,$eventArgs)
 # An inner ScrollViewer must not swallow wheel input when it cannot move.
 # Let scrollable tables handle it normally; at their edge scroll the page.
 $element=$eventArgs.OriginalSource
 while($element -and ![object]::ReferenceEquals($element,$sender)) {
  if($element -is [Windows.Controls.ScrollViewer] -and $element.VerticalScrollBarVisibility -ne [Windows.Controls.ScrollBarVisibility]::Disabled) {
   $canMove=if($eventArgs.Delta -gt 0){$element.VerticalOffset -gt 0}else{$element.VerticalOffset -lt $element.ScrollableHeight}
   if($canMove){return}
  }
  $element=Get-ProfileWheelParent $element
 }
 $lines=[Windows.SystemParameters]::WheelScrollLines
 if($lines -eq 0 -or $eventArgs.Delta -eq 0){return}
 $distance=if($lines -lt 0){$sender.ViewportHeight}else{16.0*$lines}
 $sender.ScrollToVerticalOffset($sender.VerticalOffset-$eventArgs.Delta/120.0*$distance)
 $eventArgs.Handled=$true
})

}
Connect-PageScrolling $ProfileDetailsScroll
Connect-PageScrolling $HotkeysScroll
