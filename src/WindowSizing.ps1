function Get-WindowWorkArea {
 try {
  $source=[Windows.PresentationSource]::FromVisual($window)
  if ($source -and $source.CompositionTarget) {
   $handle=([Windows.Interop.WindowInteropHelper]::new($window)).Handle
   $area=[MouseNative]::WindowWorkArea($handle)
   $transform=$source.CompositionTarget.TransformFromDevice
   $origin=$transform.Transform([Windows.Point]::new($area[0],$area[1]))
   $size=$transform.Transform([Windows.Vector]::new($area[2],$area[3]))
   return [Windows.Rect]::new($origin.X,$origin.Y,$size.X,$size.Y)
  }
 } catch { }
 return [Windows.SystemParameters]::WorkArea
}
function Set-InitialWindowSize($workArea=$null) {
 if ($null -eq $workArea) { $workArea=Get-WindowWorkArea }
 $root=$window.Content
 $chromeWidth=16.0; $chromeHeight=40.0
 if ($window.ActualWidth -gt 0 -and $root.ActualWidth -gt 0) {
  $chromeWidth=[math]::Max(0,$window.ActualWidth-$root.ActualWidth-$root.Margin.Left-$root.Margin.Right)
  $chromeHeight=[math]::Max(0,$window.ActualHeight-$root.ActualHeight-$root.Margin.Top-$root.Margin.Bottom)
 }
 $window.MinWidth=[math]::Min(1000,$workArea.Width)
 $window.MinHeight=[math]::Min(700,$workArea.Height)
 $tableLimit=$CurveTable.MaxHeight; $crouchingTableLimit=$CrouchingCurveTable.MaxHeight
 $CurveTable.MaxHeight=[double]::PositiveInfinity
 $CrouchingCurveTable.MaxHeight=[double]::PositiveInfinity
 $WeaponAttachmentList.MaxHeight=[double]::PositiveInfinity
 $fits=$false; $required=0
 foreach ($candidate in @([math]::Min(1440,$workArea.Width),$workArea.Width) | Select-Object -Unique) {
  $root.Measure([Windows.Size]::new([math]::Max(1,$candidate-$chromeWidth),[double]::PositiveInfinity))
  $required=[math]::Ceiling($root.DesiredSize.Height+$chromeHeight+4)
  if ($required -le $workArea.Height) { $fits=$true; break }
 }
 if (!$fits) { $CurveTable.MaxHeight=$tableLimit; $CrouchingCurveTable.MaxHeight=$crouchingTableLimit }
 $window.Width=$candidate
 $window.Height=if ($fits) { [math]::Min($workArea.Height,[math]::Max($window.MinHeight,$required)) } else { $workArea.Height }
 $window.Left=$workArea.Left+($workArea.Width-$window.Width)/2
 $window.Top=$workArea.Top+($workArea.Height-$window.Height)/2
 [pscustomobject]@{ Width=$window.Width; Height=$window.Height; RequiredHeight=$required; FitsWithoutScrolling=$fits }
}
