function Add-CurveCaption([string]$text,[double]$x,[double]$y) {
 $label=[Windows.Controls.TextBlock]::new(); $label.Text=$text; $label.FontSize=11; $label.Foreground='#A4B4C9'; $label.IsHitTestVisible=$false
 [Windows.Controls.Canvas]::SetLeft($label,$x); [Windows.Controls.Canvas]::SetTop($label,$y)
 $CurveCanvas.Children.Add($label) | Out-Null
}
function Draw-Curve($Editor=$script:stanceEditors[0]) {
 $CurveCanvas=$Editor.Canvas;$CurveTable=$Editor.Table
 $CurveCanvas.Children.Clear()
 $w=$CurveCanvas.ActualWidth; $h=$CurveCanvas.ActualHeight
 if ($w -lt 160 -or $h -lt 100 -or !(Current-Profile)) { return }
 try { $points=Get-CurveTargets $Editor.Rows } catch { return }
 $left=65.0; $top=30.0; $pw=$w-95; $ph=$h-85
  $minX=0.0; $maxX=0.0; $minY=0.0; $maxY=0.0
  foreach ($p in $points) { $minX=[Math]::Min($minX,$p[1]); $maxX=[Math]::Max($maxX,$p[1]); $minY=[Math]::Min($minY,$p[2]); $maxY=[Math]::Max($maxY,$p[2]) }
  $rangeX=[Math]::Max(1,$maxX-$minX); $rangeY=[Math]::Max(1,$maxY-$minY)
  $scale=[Math]::Min($pw/($rangeX*1.25),$ph/($rangeY*1.25))
  $view=[pscustomobject]@{ Scale=$scale; MinX=($minX+$maxX)/2-$pw/$scale/2; MinY=($minY+$maxY)/2-$ph/$scale/2 }
 $zeroX=$left-$view.MinX*$view.Scale
 $zeroY=$top-$view.MinY*$view.Scale
 for ($i=0;$i -le 4;$i++) {
  $x=$left+$pw*$i/4; $y=$top+$ph*$i/4
  foreach ($vertical in @($true,$false)) {
   $grid=[Windows.Shapes.Line]::new(); $grid.Stroke='#29384E'; $grid.StrokeThickness=1; $grid.IsHitTestVisible=$false
   if ($vertical) { $grid.X1=$x; $grid.X2=$x; $grid.Y1=$top; $grid.Y2=$top+$ph }
   else { $grid.X1=$left; $grid.X2=$left+$pw; $grid.Y1=$y; $grid.Y2=$y }
   $CurveCanvas.Children.Add($grid) | Out-Null
  }
  # Reserve room for the exact zero label even when zero falls between grid ticks.
  if ([Math]::Abs($x-$zeroX) -ge 40) {
   Add-CurveCaption (($view.MinX+$pw*$i/4/$view.Scale).ToString('0.##')+' c') ($x-15) ($top+$ph+5)
  }
  if ([Math]::Abs($y-$zeroY) -ge 22) {
   Add-CurveCaption (($view.MinY+$ph*$i/4/$view.Scale).ToString('0.##')+' c') 5 ($y-7)
  }
 }
 $zeroAxis=[Windows.Shapes.Line]::new(); $zeroAxis.X1=$zeroX; $zeroAxis.X2=$zeroX
 $zeroAxis.Y1=$top; $zeroAxis.Y2=$top+$ph; $zeroAxis.Stroke='#92A4BD'; $zeroAxis.StrokeThickness=1.5; $zeroAxis.IsHitTestVisible=$false
 $CurveCanvas.Children.Add($zeroAxis) | Out-Null
 Add-CurveCaption '0' ($zeroX-8) ($top+$ph+5)
 $verticalZeroAxis=[Windows.Shapes.Line]::new(); $verticalZeroAxis.X1=$left; $verticalZeroAxis.X2=$left+$pw
 $verticalZeroAxis.Y1=$zeroY; $verticalZeroAxis.Y2=$zeroY; $verticalZeroAxis.Stroke='#92A4BD'; $verticalZeroAxis.StrokeThickness=1.5; $verticalZeroAxis.IsHitTestVisible=$false
 $CurveCanvas.Children.Add($verticalZeroAxis) | Out-Null
 Add-CurveCaption '0' 5 ($zeroY-7)
 Add-CurveCaption 'Vertikal (Counts) · + unten' 5 5
 Add-CurveCaption 'Horizontal (Counts) · + rechts' ([Math]::Max($left,$w/2-65)) ($h-22)
 $line=[Windows.Shapes.Polyline]::new(); $line.Stroke='#66E0C2'; $line.StrokeThickness=2.5; $line.IsHitTestVisible=$false
 foreach ($p in $points) { $line.Points.Add([Windows.Point]::new($left+($p[1]-$view.MinX)*$view.Scale,$top+($p[2]-$view.MinY)*$view.Scale)) }
 $CurveCanvas.Children.Add($line) | Out-Null
 for ($i=1;$i -lt $points.Count;$i++) {
  $position=$line.Points[$i]
  $dot=[Windows.Shapes.Ellipse]::new(); $dot.Width=14; $dot.Height=14; $dot.Stroke='#101824'; $dot.StrokeThickness=2
  $dot.Fill='#66E0C2'
   $dot.Tag=$i-1
   if ($CurveTable.SelectedIndex -eq $i-1) { [Windows.Controls.Panel]::SetZIndex($dot,1); $dot.Stroke='#FFFFFF' }
   $dot.ToolTip=('Punkt {0} · {1:0.##} ms · X {2:0.##} Counts · Y {3:0.##} Counts' -f $i,$points[$i][0],$points[$i][1],$points[$i][2])
  [Windows.Controls.Canvas]::SetLeft($dot,$position.X-7); [Windows.Controls.Canvas]::SetTop($dot,$position.Y-7)
  $CurveCanvas.Children.Add($dot) | Out-Null
  Add-CurveCaption ([string]$i) ($position.X+9) ($position.Y-15)
 }
}
