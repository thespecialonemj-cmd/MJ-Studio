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
function Read-CurveRows($rows,[switch]$AllowEmpty) {
 $result=@(); $index=0; $total=0.0
 foreach ($row in $rows) {
  $index++
  $speed=Read-CurveNumber $row.Speed "Punkt $index · Geschwindigkeit"
  $angle=Read-CurveNumber $row.Angle "Punkt $index · Richtung"
  $duration=Read-CurveNumber $row.DurationMs "Punkt $index · Dauer"
  if ($speed -lt 0 -or $speed -gt 1000000) { throw "Punkt $index · Geschwindigkeit muss zwischen 0 und 1000000 Counts/s liegen." }
  if ($angle -lt 0 -or $angle -gt 360) { throw "Punkt $index · Richtung muss zwischen 0 und 360° liegen." }
  if ($duration -le 0 -or $duration -gt 600000) { throw "Punkt $index · Dauer muss größer als 0 und höchstens 600000 ms sein." }
  $total+=$duration
  if ($total -gt 1000000) { throw 'Die gesamte Kurve darf höchstens 1000000 ms dauern.' }
  $result+=[pscustomobject]@{ Speed=$speed; Angle=($angle % 360); DurationMs=$duration }
 }
 if (!$result.Count -and !$AllowEmpty) { throw 'Bitte mindestens einen Kurvenpunkt hinzufügen.' }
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
function Convert-CurveToCounts($rows) {
 $parsed=Read-CurveRows $rows
 $points=@(,[double[]]@(0,0,0)); $time=0.0
 foreach ($row in $parsed) {
  $vector=Get-CurveVector $row
  $time+=$row.DurationMs
  $points+=,[double[]]@($time,$vector.X,$vector.Y)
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
