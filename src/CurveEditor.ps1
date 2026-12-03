function Read-CurveNumber($value,[string]$label) {
 $number=0.0
 if (![double]::TryParse(([string]$value).Trim().Replace(',','.'),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$number) -or [double]::IsNaN($number) -or [double]::IsInfinity($number)) { throw "$label muss eine gültige Zahl sein." }
 return $number
}
function Get-ShotInterval([string]$rpmText) {
 if ([string]::IsNullOrWhiteSpace($rpmText)) { return $null }
 $rpm=Read-CurveNumber $rpmText 'Feuerrate (RPM)'
 if ($rpm -le 0) { throw 'Die Feuerrate muss größer als 0 RPM sein.' }
 $interval=60000.0/$rpm
 if ([double]::IsInfinity($interval)) { throw 'Die Feuerrate ist zu klein.' }
 return $interval
}
function Read-CurveRows($rows) {
 $result=@(); $index=0; $total=0.0
 foreach ($row in $rows) {
  $index++
  $speed=Read-CurveNumber $row.Speed "Punkt $index · Geschwindigkeit"
  $angle=Read-CurveNumber $row.Angle "Punkt $index · Richtung"
  $duration=Read-CurveNumber $row.DurationMs "Punkt $index · Dauer"
  if ($speed -lt 0 -or $speed -gt 3600) { throw "Punkt $index · Geschwindigkeit muss zwischen 0 und 3600 °/s liegen." }
  if ($angle -lt 0 -or $angle -gt 360) { throw "Punkt $index · Richtung muss zwischen 0 und 360° liegen." }
  if ($duration -le 0 -or $duration -gt 600000) { throw "Punkt $index · Dauer muss größer als 0 und höchstens 600000 ms sein." }
  $total+=$duration
  if ($total -gt 1000000) { throw 'Die gesamte Kurve darf höchstens 1000000 ms dauern.' }
  $result+=[pscustomobject]@{ Speed=$speed; Angle=($angle % 360); DurationMs=$duration }
 }
 if (!$result.Count) { throw 'Bitte mindestens einen Kurvenpunkt hinzufügen.' }
 return ,$result
}
function ConvertTo-CurveText($rows) {
 $parsed=Read-CurveRows $rows
 return (($parsed | ForEach-Object {
  (@($_.Speed,$_.Angle,$_.DurationMs) | ForEach-Object { $_.ToString('R',[Globalization.CultureInfo]::InvariantCulture) }) -join "`t"
 }) -join "`r`n")
}
function ConvertFrom-CurveText([string]$text) {
 if ([string]::IsNullOrWhiteSpace($text)) { throw 'Die Zwischenablage enthält keine Recoiltabelle.' }
 $rows=@()
 foreach ($line in ($text.Trim() -split '\r\n|\n|\r')) {
  if ([string]::IsNullOrWhiteSpace($line)) { continue }
  $cells=$line -split "`t"
  if ($cells.Count -ne 3) { throw 'Pro Zeile werden Geschwindigkeit, Richtung und Dauer benötigt, getrennt durch Tabulatoren.' }
  $rows+=[pscustomobject]@{ Speed=$cells[0]; Angle=$cells[1]; DurationMs=$cells[2] }
 }
 return ,(Read-CurveRows $rows)
}
function Get-CurveVector($row) {
 $radians=[double]$row.Angle*[Math]::PI/180.0
 $distance=[double]$row.Speed*[double]$row.DurationMs/1000.0
 $x=[Math]::Sin($radians)*$distance; $y=-[Math]::Cos($radians)*$distance
 if ([Math]::Abs($x) -lt 1e-10) { $x=0.0 }
 if ([Math]::Abs($y) -lt 1e-10) { $y=0.0 }
 return [pscustomobject]@{ X=$x; Y=$y }
}
function Get-CalibrationFactor($calibration,[string]$axis) {
 $factor=if ($calibration -and $calibration.$axis) { [double]$calibration.$axis.CountsPerDegree } else { 0.0 }
 if ($factor -le 0 -or [double]::IsNaN($factor) -or [double]::IsInfinity($factor)) {
  $label=if ($axis -eq 'Vertical') { 'vertikale' } else { 'horizontale' }
  throw "Für diese Bewegungsrichtung fehlt eine gültige $label Messung in der zugeordneten Kalibrierung."
 }
 return $factor
}
function Convert-CurveToCounts($rows,$calibration) {
 $parsed=Read-CurveRows $rows
 $points=@(,[double[]]@(0,0,0)); $time=0.0
 foreach ($row in $parsed) {
  $vector=Get-CurveVector $row
  $x=0.0; $y=0.0
  if ($vector.X -ne 0) { $x=$vector.X*(Get-CalibrationFactor $calibration 'Horizontal') }
  if ($vector.Y -ne 0) { $y=$vector.Y*(Get-CalibrationFactor $calibration 'Vertical') }
  $time+=$row.DurationMs
  $points+=,[double[]]@($time,$x,$y)
 }
 return ,$points
}
function Get-CurveTargets($rows) {
 $parsed=Read-CurveRows $rows
 $targets=@(,[double[]]@(0,0,0)); $time=0.0; $x=0.0; $y=0.0
 foreach ($row in $parsed) {
  $vector=Get-CurveVector $row
  $time+=$row.DurationMs; $x+=$vector.X; $y+=$vector.Y
  $targets+=,[double[]]@($time,$x,$y)
 }
 return ,$targets
}
function Convert-CountsToCurve($points,$calibration) {
 $null=New-RecoilPlayback $points
 $rows=@(); $last=0.0
 foreach ($point in $points) {
  $duration=[double]$point[0]-$last; $last=[double]$point[0]
  if ($duration -eq 0 -and $point[1] -eq 0 -and $point[2] -eq 0) { continue }
  # A historical immediate displacement needs a finite interval in the table.
  if ($duration -eq 0) { $duration=1.0 }
  $x=0.0; $y=0.0
  if ($point[1] -ne 0) { $x=[double]$point[1]/(Get-CalibrationFactor $calibration 'Horizontal') }
  if ($point[2] -ne 0) { $y=[double]$point[2]/(Get-CalibrationFactor $calibration 'Vertical') }
  $angle=if ($x -eq 0 -and $y -eq 0) { 180.0 } else { ([Math]::Atan2($x,-$y)*180.0/[Math]::PI+360.0)%360.0 }
  $rows+=[pscustomobject]@{ Speed=[Math]::Sqrt($x*$x+$y*$y)*1000.0/$duration; Angle=$angle; DurationMs=$duration }
 }
 return ,(Read-CurveRows $rows)
}
function Complete-LegacyCurveConversion($profile,$library) {
 if (!$profile.LegacyCounts) { return $false }
 $calibration=@($library.Calibrations | Where-Object Id -eq $profile.CalibrationId)[0]
 try {
  $standing=if (@($profile.LegacyCounts.Standing).Count) { Convert-CountsToCurve $profile.LegacyCounts.Standing $calibration } else { $profile.Standing }
  $crouching=if (@($profile.LegacyCounts.Crouching).Count) { Convert-CountsToCurve $profile.LegacyCounts.Crouching $calibration } else { $profile.Crouching }
 } catch { return $false }
 $profile.Standing=$standing; $profile.Crouching=$crouching
 $profile.PSObject.Properties.Remove('LegacyCounts')
 return $true
}
function Convert-LegacyCurveState($state,$library) {
 foreach ($profile in $state.Profiles) {
  $old=[pscustomobject]@{ Standing=$profile.Standing; Crouching=$profile.Crouching }
  $profile | Add-Member -NotePropertyName LegacyCounts -NotePropertyValue $old -Force
  $profile.Standing=@(); $profile.Crouching=@()
  $null=Complete-LegacyCurveConversion $profile $library
 }
 $state.Version=3
}
