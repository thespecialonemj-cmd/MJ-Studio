$ErrorActionPreference='Stop'
$repoRoot=Split-Path $PSScriptRoot -Parent
. (Join-Path $repoRoot 'src\Recoil.ps1')
. (Join-Path $repoRoot 'src\CurveEditor.ps1')
$assertions=0
function Assert($condition,[string]$message) {
 if (!$condition) { throw "FAILED: $message" }
 $script:assertions++
}
function Assert-Throws([scriptblock]$action,[string]$message) {
 $thrown=$false; try { & $action } catch { $thrown=$true }; Assert $thrown $message
}
function Row($speed=10,$angle=180,$duration=1000) { return [pscustomobject]@{ Speed=$speed; Angle=$angle; DurationMs=$duration } }
$cal=[pscustomobject]@{ Id='cal'; Horizontal=[pscustomobject]@{ CountsPerDegree=100 }; Vertical=[pscustomobject]@{ CountsPerDegree=200 } }
foreach ($case in @(@(0,0,-2000),@(90,1000,0),@(180,0,2000),@(270,-1000,0),@(360,0,-2000))) {
 $points=Convert-CurveToCounts @((Row 10 $case[0] 1000)) $cal
 Assert ($points.Count -eq 2 -and $points[-1][0] -eq 1000) 'one table point produces one timed interval'
 Assert ([Math]::Abs($points[-1][1]-$case[1]) -lt 1e-8 -and [Math]::Abs($points[-1][2]-$case[2]) -lt 1e-8) "compass direction and axis calibration correct: $($case[0]) degrees"
}
$points=Convert-CurveToCounts @((Row 10 135 1000)) $cal
Assert ([Math]::Abs($points[-1][1]-[Math]::Sqrt(50)*100) -lt 1e-8 -and [Math]::Abs($points[-1][2]-[Math]::Sqrt(50)*200) -lt 1e-8) 'diagonal divides angular speed into calibrated axes'
$rows=@((Row 10 180 500),(Row 20 90 250),(Row 0 180 100))
$points=Convert-CurveToCounts $rows $cal
Assert ($points[-1][0] -eq 850 -and $points[1][2] -eq 1000 -and $points[2][1] -eq 500 -and $points[3][1] -eq 0 -and $points[3][2] -eq 0) 'duration advances sequentially and zero speed creates a pause'
$playback=New-RecoilPlayback $points
$first=Get-RecoilStep $playback 250
$second=Get-RecoilStep $playback 625
Assert ($first.X -eq 0 -and $first.Y -eq 500 -and $second.X -eq 250 -and $second.Y -eq 500) 'playback uses speed for the full row duration before next direction'
$targets=Get-CurveTargets $rows
Assert ($targets[-1][0] -eq 850 -and $targets[-1][1] -eq 5 -and $targets[-1][2] -eq 5) 'preview shows cumulative degrees without requiring calibration'
$parsed=Read-CurveRows @((Row '12,5' '180' '25,5'))
Assert ($parsed[0].Speed -eq 12.5 -and $parsed[0].DurationMs -eq 25.5) 'German decimal input accepted'
$vertical=[pscustomobject]@{ Vertical=[pscustomobject]@{ CountsPerDegree=200 } }
Assert ((Convert-CurveToCounts @((Row 10 180 1000)) $vertical)[-1][2] -eq 2000) 'pure vertical movement does not require horizontal calibration'
Assert ((Convert-CurveToCounts @((Row 0 45 100)) $null)[-1][0] -eq 100) 'pause does not require calibration'
Assert-Throws { Convert-CurveToCounts @((Row 10 90 100)) $vertical } 'missing required horizontal axis rejected'
Assert-Throws { Convert-CurveToCounts @((Row 10 180 100)) $null } 'missing required vertical axis rejected'
foreach ($bad in @((Row -1),(Row 'NaN'),(Row 10 -1),(Row 10 361),(Row 10 180 0),(Row 10 180 -1),(Row 10 180 'Infinity'),(Row '' 180 100))) {
 Assert-Throws { Read-CurveRows @($bad) } 'invalid table input rejected'
}
Assert-Throws { Read-CurveRows @() } 'empty table rejected'
$legacy=@(@(0,0,0),@(100,10,20),@(350,-5,40))
$converted=Convert-CountsToCurve $legacy $cal
$restored=Convert-CurveToCounts $converted $cal
Assert ($converted.Count -eq 2 -and $converted[0].DurationMs -eq 100 -and $converted[1].DurationMs -eq 250) 'migration converts timestamps to interval durations'
for ($i=0;$i -lt $legacy.Count;$i++) {
 for ($axis=0;$axis -lt 3;$axis++) { Assert ([Math]::Abs($legacy[$i][$axis]-$restored[$i][$axis]) -lt 1e-8) 'migration preserves timed relative movement' }
}
$profile=[pscustomobject]@{ Id='profile'; CalibrationId=''; Standing=$legacy; Crouching=$legacy }
$state=[pscustomobject]@{ Version=2; Profiles=@($profile) }
$library=[pscustomobject]@{ Calibrations=@($cal) }
Convert-LegacyCurveState $state $library
Assert ($state.Version -eq 3 -and $profile.LegacyCounts.Standing.Count -eq 3 -and $profile.Standing.Count -eq 0) 'migration retains legacy data when calibration is unavailable'
$profile.CalibrationId='cal'
Assert (Complete-LegacyCurveConversion $profile $library) 'assigning calibration completes deferred migration'
Assert ($profile.Standing.Count -eq 2 -and $null -eq $profile.LegacyCounts) 'deferred conversion installs angular rows and removes pending flag'
$profile=[pscustomobject]@{ Id='partial'; CalibrationId='cal'; Standing=@((Row 10)); Crouching=@(); LegacyCounts=[pscustomobject]@{ Standing=@(); Crouching=$legacy } }
Assert (Complete-LegacyCurveConversion $profile $library) 'remaining legacy stance can be converted after manual replacement of the other stance'
Assert ($profile.Standing[0].Speed -eq 10 -and $profile.Crouching.Count -eq 2) 'partial migration does not overwrite manually saved table'
$instant=Convert-CountsToCurve @(@(0,2,-2),@(100,10,20)) $cal
Assert ($instant[0].DurationMs -eq 1 -and $instant[1].DurationMs -eq 100) 'legacy instantaneous movement receives a finite first interval'
$clipboardRows=ConvertFrom-CurveText (ConvertTo-CurveText @((Row 12.5 95.25 123.5),(Row 0 180 10)))
Assert ($clipboardRows.Count -eq 2 -and $clipboardRows[0].Speed -eq 12.5 -and $clipboardRows[0].Angle -eq 95.25 -and $clipboardRows[0].DurationMs -eq 123.5 -and $clipboardRows[1].Speed -eq 0) 'clipboard roundtrip preserves fractional values, pauses and all rows'
$commaRows=ConvertFrom-CurveText "12,5`t180`t250`r`n"
Assert ($commaRows.Count -eq 1 -and $commaRows[0].Speed -eq 12.5) 'clipboard accepts decimal comma and trailing newline'
Assert-Throws { ConvertFrom-CurveText '' } 'empty clipboard rejected'
Assert-Throws { ConvertFrom-CurveText "1`t180" } 'missing clipboard column rejected'
Assert-Throws { ConvertFrom-CurveText "1`t180`t20`t40" } 'extra clipboard column rejected'
Assert-Throws { ConvertFrom-CurveText "1`t180`t20`n2`t180`t-1" } 'invalid later row rejects entire clipboard'
Assert ((Get-ShotInterval '600') -eq 100 -and [Math]::Abs((Get-ShotInterval '900')-60000.0/900) -lt 1e-8) 'RPM converts to milliseconds per shot'
Assert ((Get-ShotInterval '600,5') -eq (Get-ShotInterval '600.5')) 'RPM accepts decimal comma and point'
Assert ($null -eq (Get-ShotInterval '')) 'empty RPM leaves interval unspecified'
foreach ($badRpm in @('0','-1','NaN','Infinity','abc')) { Assert-Throws { Get-ShotInterval $badRpm } 'invalid RPM rejected' }
Write-Output "PASS: $assertions assertions (table units, direction, timing, calibration, migration, validation)."
