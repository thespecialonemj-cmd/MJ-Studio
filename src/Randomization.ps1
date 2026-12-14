$script:recoilRandom=[Random]::new()
$script:randomizationMin=@{Speed=1.0;Angle=0.1;DurationMs=0.1}
function Initialize-Randomization($profile) {
 $old=$profile.Randomization
 $shared=[pscustomobject]@{Speed=1.0;Angle=0.1;DurationMs=10.0}
 foreach ($field in @('Speed','Angle','DurationMs')) {
  $maximum=switch ($field) { Speed {1000000}; Angle {360}; DurationMs {600000} }
  $candidates=@()
  foreach ($source in @($old,$old.Standing,$old.Crouching)) {
   $number=0.0
   if ($source -and [double]::TryParse(([string]$source.$field).Replace(',','.'),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$number) -and ![double]::IsNaN($number) -and ![double]::IsInfinity($number) -and $number -ge $script:randomizationMin[$field] -and $number -le $maximum) { $candidates+=@($number) }
  }
  if ($candidates.Count) { $shared.$field=($candidates | Measure-Object -Maximum).Maximum }
 }
 $profile | Add-Member -NotePropertyName Randomization -NotePropertyValue $shared -Force
}
function Read-Randomization($settings) {
 $result=[pscustomobject]@{Speed=1.0;Angle=0.1;DurationMs=10.0}
 foreach ($field in @('Speed','Angle','DurationMs')) {
  $value=if ($null -eq $settings) { $result.$field } else { Read-CurveNumber $settings.$field 'Zufallsbereich' }
  $maximum=switch ($field) { Speed {1000000}; Angle {360}; DurationMs {600000} }
  if ($value -lt $script:randomizationMin[$field] -or $value -gt $maximum) {
   if ($field -eq 'Speed') { throw "Die Geschwindigkeitsabweichung muss zwischen 1 und $maximum Counts/s liegen." }
   throw "Zufallsbereich muss zwischen 0,1 und $maximum liegen."
  }
  $result.$field=$value
 }
 return $result
}
function Get-RandomizedCurve($rows,$settings,[Random]$random=$script:recoilRandom) {
 $parsed=Read-CurveRows $rows
 $range=Read-Randomization $settings
 $result=@(); $budget=1000000.0
 # Reserve the smallest valid duration for every following interval.
 $minima=@($parsed | ForEach-Object { [math]::Max([math]::Min(1.0,$_.DurationMs),$_.DurationMs-$range.DurationMs) })
 $reserved=($minima | Measure-Object -Sum).Sum
 for ($i=0;$i -lt $parsed.Count;$i++) {
  $row=$parsed[$i]; $reserved-=$minima[$i]
  $speedMin=[math]::Max(0.0,$row.Speed-$range.Speed); $speedMax=[math]::Min(1000000.0,$row.Speed+$range.Speed)
  $speed=if ($row.Speed -eq 0) { 0.0 } else { $speedMin+($speedMax-$speedMin)*$random.NextDouble() }
  $angle=if ($range.Angle -eq 0) { $row.Angle } else { (($row.Angle+(2*$random.NextDouble()-1)*$range.Angle)%360+360)%360 }
  $durationMin=$minima[$i]; $durationMax=[math]::Min([math]::Min(600000.0,$row.DurationMs+$range.DurationMs),$budget-$reserved)
  $duration=$durationMin+[math]::Max(0.0,$durationMax-$durationMin)*$random.NextDouble()
  $budget-=$duration
  $result+=[pscustomobject]@{Speed=$speed;Angle=$angle;DurationMs=$duration}
 }
 return ,(Read-CurveRows $result)
}
function Refresh-RandomizationInputs($profile) {
 $script:randomInputInvalid=$false
 $settings=if ($profile) { $profile.Randomization } else { Read-Randomization $null }
 foreach ($entry in @(@($RandomSpeedInput,'Speed'),@($RandomAngleInput,'Angle'),@($RandomDurationInput,'DurationMs'))) {
  $entry[0].IsEnabled=$null -ne $profile
  $entry[0].Text=([double]$settings.($entry[1])).ToString('R',[Globalization.CultureInfo]::InvariantCulture)
 }
 $RandomizationStatus.Text='Gemeinsam für Stehen und Knien · Standard: 1 Count/s (Minimum 1) · 0,1° · 10 ms.'
 $RandomizationStatus.Foreground='#92A4BD'
}
function Save-RandomizationInputs {
 if ($script:loadingCurve) { return }
 $profile=Current-Profile
 if (!$profile) { return }
 Stop-Recoil; $script:recoilLatched=$true
 try {
  $settings=Read-Randomization ([pscustomobject]@{Speed=$RandomSpeedInput.Text;Angle=$RandomAngleInput.Text;DurationMs=$RandomDurationInput.Text})
  $previous=$profile.Randomization
  $profile.Randomization=$settings
  try { Save-State } catch { $profile.Randomization=$previous; throw }
  $script:randomInputInvalid=$false
  $RandomizationStatus.Text='Zufallsbereiche automatisch gespeichert.'; $RandomizationStatus.Foreground='#60CDFF'
 } catch {
  $script:randomInputInvalid=$true
  $RandomizationStatus.Text=$_.Exception.Message; $RandomizationStatus.Foreground='#F4C77D'
 }
}
