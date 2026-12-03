function New-RecoilPlayback($points) {
 if (@($points).Count -lt 2) { throw 'Die Recoil-Kurve braucht mindestens zwei Punkte.' }
 $targets=@(); $last=-1.0; $x=0.0; $y=0.0
 foreach ($point in $points) {
  if (@($point).Count -ne 3) { throw 'Ungueltiger Recoil-Kurvenpunkt.' }
  foreach ($value in $point) {
   $number=[double]$value
   if ([double]::IsNaN($number) -or [double]::IsInfinity($number) -or [Math]::Abs($number) -gt 1000000) { throw 'Ungueltiger Wert in der Recoil-Kurve.' }
  }
  $time=[double]$point[0]
  if ($time -le $last -or ($targets.Count -eq 0 -and $time -ne 0)) { throw 'Kurvenzeiten muessen bei 0 beginnen und strikt steigen.' }
  # Each point stores the relative displacement for the interval ending there.
  $x+=[double]$point[1]; $y+=[double]$point[2]
  if ([Math]::Abs($x) -gt [int]::MaxValue -or [Math]::Abs($y) -gt [int]::MaxValue) { throw 'Die gesamte Mausbewegung ist zu gross.' }
  $targets+=,[double[]]@($time,$x,$y)
  $last=$time
 }
 return [pscustomobject]@{ Targets=$targets; SentX=0; SentY=0; Duration=$last }
}

function Get-RecoilStep($playback, [double]$elapsed) {
 if ([double]::IsNaN($elapsed) -or [double]::IsInfinity($elapsed) -or $elapsed -lt 0) { throw 'Ungueltige Wiedergabezeit.' }
 $points=$playback.Targets
 $x=$points[-1][1]; $y=$points[-1][2]; $segment=-1
 for ($i=1; $i -lt $points.Count; $i++) {
  if ($elapsed -lt $points[$i][0]) {
   $segment=$i-1
   $previous=$points[$i-1]; $next=$points[$i]
   $fraction=($elapsed-$previous[0])/($next[0]-$previous[0])
   $x=$previous[1]+($next[1]-$previous[1])*$fraction
   $y=$previous[2]+($next[2]-$previous[2])*$fraction
   break
  }
 }
 # Round the total, not each tick, so small fractional movements accumulate.
 $targetX=[int][Math]::Round($x); $targetY=[int][Math]::Round($y)
 $dx=[int]($targetX-$playback.SentX); $dy=[int]($targetY-$playback.SentY)
 $playback.SentX=$targetX; $playback.SentY=$targetY
 return [pscustomobject]@{ X=$dx; Y=$dy; Finished=$elapsed -ge $playback.Duration; SegmentIndex=$segment }
}
