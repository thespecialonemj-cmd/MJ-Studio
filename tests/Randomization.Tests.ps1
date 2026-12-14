$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'src\CurveEditor.ps1')
. (Join-Path $repo 'src\Randomization.ps1')
$count=0
function Assert($ok,$message) { if (!$ok) { throw $message }; $script:count++ }
$rows=@([pscustomobject]@{Speed=5.25;Angle=180.1;DurationMs=100.5},[pscustomobject]@{Speed=10;Angle=359;DurationMs=200})
$original=$rows | ConvertTo-Json -Compress
$profile=[pscustomobject]@{}
Initialize-Randomization $profile
Assert ($profile.Randomization.Speed -eq 1 -and $profile.Randomization.Angle -eq 0.1 -and $profile.Randomization.DurationMs -eq 10) 'new profiles use shared defaults 1 / 0.1 / 10'
$settings=[pscustomobject]@{Speed=3;Angle=10;DurationMs=25}
$random=[Random]::new(12345); $low=$false; $high=$false; $different=$false
for ($i=0;$i -lt 120;$i++) {
 $sample=Get-RandomizedCurve $rows $settings $random
 Assert ($sample.Count -eq 2) 'row count preserved'
 Assert ($sample[0].Speed -ge 2.25 -and $sample[0].Speed -le 8.25 -and $sample[0].Angle -ge 170.1 -and $sample[0].Angle -le 190.1 -and $sample[0].DurationMs -ge 75.5 -and $sample[0].DurationMs -le 125.5) 'all columns vary within their own plus/minus ranges'
 Assert ($sample[1].Angle -ge 0 -and $sample[1].Angle -lt 360) 'angles wrap to valid compass range'
 $low=$low -or $sample[0].Speed -lt 5.25; $high=$high -or $sample[0].Speed -gt 5.25
 $different=$different -or (($sample[0].Speed-5.25) -ne ($sample[1].Speed-10))
}
Assert ($low -and $high -and $different) 'independent samples include addition and subtraction'
Assert (($rows | ConvertTo-Json -Compress) -eq $original) 'sampling never mutates profile table'
$edgeRows=@([pscustomobject]@{Speed=0;Angle=0;DurationMs=500000},[pscustomobject]@{Speed=1000000;Angle=360;DurationMs=500000})
for ($i=0;$i -lt 30;$i++) {
 $sample=Get-RandomizedCurve $edgeRows ([pscustomobject]@{Speed=1000000;Angle=360;DurationMs=600000}) $random
 Assert (($sample | Measure-Object DurationMs -Sum).Sum -le 1000000 -and $sample[0].DurationMs -gt 0 -and $sample[1].DurationMs -gt 0 -and $sample[0].Speed -eq 0 -and $sample[1].Speed -le 1000000) 'legal bounds and total duration respected'
}
foreach ($value in @('-1','0','0.05','0.999','NaN','Infinity','bad','1000001')) {
 $failed=$false
 try { $null=Read-Randomization ([pscustomobject]@{Speed=$value;Angle=0.1;DurationMs=10}) } catch { $failed=$true }
 Assert $failed 'invalid random ranges rejected'
}
Assert ((Read-Randomization ([pscustomobject]@{Speed='1,5';Angle='0,5';DurationMs='2,5'})).Speed -eq 1.5) 'German decimal commas accepted'
$legacy=[pscustomobject]@{Randomization=[pscustomobject]@{Standing=[pscustomobject]@{Speed=3;Angle=0;DurationMs=20};Crouching=[pscustomobject]@{Speed=5;Angle=0.05;DurationMs=30}}}
Initialize-Randomization $legacy
Assert ($legacy.Randomization.Speed -eq 5 -and $legacy.Randomization.Angle -eq 0.1 -and $legacy.Randomization.DurationMs -eq 30 -and !$legacy.Randomization.PSObject.Properties['Standing']) 'old stance ranges merge to shared maximum valid values'
$legacy.Randomization.DurationMs=0; Initialize-Randomization $legacy
Assert ($legacy.Randomization.DurationMs -eq 10) 'old disabled millisecond range receives new default'
foreach ($field in @('Speed','Angle','DurationMs')) {
 $settings=[pscustomobject]@{Speed=1;Angle=0.1;DurationMs=10}
 $settings.$field=0.099
 $failed=$false; try { $null=Read-Randomization $settings } catch { $failed=$true }
 Assert $failed 'every field rejects a value below its minimum'
}
$profile.Randomization=[pscustomobject]@{Speed=0.5;Angle=0.2;DurationMs=15}
Initialize-Randomization $profile
Assert ($profile.Randomization.Speed -eq 1 -and $profile.Randomization.Angle -eq 0.2 -and $profile.Randomization.DurationMs -eq 15) 'saved speed below 1 is normalized without changing the other ranges'
Assert ((Read-Randomization ([pscustomobject]@{Speed=1;Angle=0.1;DurationMs=0.1})).Speed -eq 1) 'exact lower bounds are accepted'
Write-Output "PASS: $count randomization assertions."
