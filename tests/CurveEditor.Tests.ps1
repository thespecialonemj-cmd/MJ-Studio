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
foreach ($case in @(@(0,0,-10),@(90,10,0),@(180,0,10),@(270,-10,0),@(360,0,-10))) {
 $points=Convert-CurveToCounts @((Row 10 $case[0] 1000))
 Assert ($points.Count -eq 2 -and $points[-1][0] -eq 1000) 'one table point produces one timed interval'
 Assert ([Math]::Abs($points[-1][1]-$case[1]) -lt 1e-8 -and [Math]::Abs($points[-1][2]-$case[2]) -lt 1e-8) "compass direction and axis splitting correct: $($case[0]) degrees"
}
$points=Convert-CurveToCounts @((Row 10 135 1000))
Assert ([Math]::Abs($points[-1][1]-[Math]::Sqrt(50)) -lt 1e-8 -and [Math]::Abs($points[-1][2]-[Math]::Sqrt(50)) -lt 1e-8) 'diagonal divides counts per second across both axes'
$rows=@((Row 10 180 500),(Row 20 90 250),(Row 0 180 100))
$points=Convert-CurveToCounts $rows
Assert ($points[-1][0] -eq 850 -and $points[1][2] -eq 5 -and $points[2][1] -eq 5 -and $points[3][1] -eq 0 -and $points[3][2] -eq 0) 'duration advances sequentially and zero speed creates a pause'
$playback=New-RecoilPlayback $points
$first=Get-RecoilStep $playback 250
$second=Get-RecoilStep $playback 625
Assert ($first.X -eq 0 -and $first.Y -eq 2 -and $second.X -eq 2 -and $second.Y -eq 3) 'playback uses speed for the full row duration before next direction'
$targets=Get-CurveTargets $rows
Assert ($targets[-1][0] -eq 850 -and $targets[-1][1] -eq 5 -and $targets[-1][2] -eq 5) 'preview shows cumulative counts'
$parsed=Read-CurveRows @((Row '12,5' '180' '25,5'))
Assert ($parsed[0].Speed -eq 12.5 -and $parsed[0].DurationMs -eq 25.5) 'German decimal input accepted'
foreach ($bad in @((Row -1),(Row 'NaN'),(Row 10 -1),(Row 10 361),(Row 10 180 0),(Row 10 180 -1),(Row 10 180 'Infinity'),(Row '' 180 100))) {
 Assert-Throws { Read-CurveRows @($bad) } 'invalid table input rejected'
}
Assert-Throws { Read-CurveRows @() } 'empty table rejected'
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
Write-Output "PASS: $assertions assertions (table units, direction, timing, validation)."
