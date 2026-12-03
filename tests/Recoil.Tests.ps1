$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\Recoil.ps1')
$assertions=0
function Assert($condition,[string]$message) {
 if (!$condition) { throw "FAILED: $message" }
 $script:assertions++
}
function Assert-Throws([scriptblock]$action,[string]$message) {
 $thrown=$false
 try { & $action } catch { $thrown=$true }
 Assert $thrown $message
}
$curve=@(@(0,0,0),@(100,10,20),@(200,-4,10))
$p=New-RecoilPlayback $curve
$step=Get-RecoilStep $p 0
Assert ($step.X -eq 0 -and $step.Y -eq 0 -and !$step.Finished) 'zero start emits no movement'
Assert ($step.SegmentIndex -eq 0) 'playback starts in the first speed segment'
$step=Get-RecoilStep $p 50
Assert ($step.X -eq 5 -and $step.Y -eq 10) 'first interval interpolates smoothly'
$step=Get-RecoilStep $p 100
Assert ($step.X -eq 5 -and $step.Y -eq 10) 'exact first endpoint completes first displacement'
Assert ($step.SegmentIndex -eq 1) 'exact segment boundary selects the next speed'
$step=Get-RecoilStep $p 150
Assert ($step.X -eq -2 -and $step.Y -eq 5) 'second interval preserves negative horizontal movement'
$step=Get-RecoilStep $p 200
Assert ($step.X -eq -2 -and $step.Y -eq 5 -and $step.Finished) 'last endpoint completes curve'
Assert ($step.SegmentIndex -eq -1) 'completed playback has no active speed segment'
$step=Get-RecoilStep $p 1000
Assert ($step.X -eq 0 -and $step.Y -eq 0 -and $step.Finished) 'no extra movement after completion'

foreach ($schedule in @(@(0,16,32,48,64,80,96,112,144,160,176,192,208),@(0,33,99,177,350),@(200))) {
 $p=New-RecoilPlayback $curve; $sumX=0; $sumY=0
 foreach ($time in $schedule) { $step=Get-RecoilStep $p $time; $sumX+=$step.X; $sumY+=$step.Y }
 Assert ($sumX -eq 6 -and $sumY -eq 30) 'total displacement independent of timer cadence'
}
$p=New-RecoilPlayback @(@(0,0,0),@(100,0.3,-0.3),@(200,0.3,-0.3),@(300,0.3,-0.3))
$sumX=0; $sumY=0
foreach ($time in 0..300) { $step=Get-RecoilStep $p $time; $sumX+=$step.X; $sumY+=$step.Y }
Assert ($sumX -eq 1 -and $sumY -eq -1) 'sub-count fractions accumulate across intervals and ticks'
$source=@(@(0,2,-2),@(100,10,20))
$p=New-RecoilPlayback $source
$source[1][1]=900
$step=Get-RecoilStep $p 0
Assert ($step.X -eq 2 -and $step.Y -eq -2) 'nonzero point at zero time emits immediately'
$step=Get-RecoilStep $p 100
Assert ($step.X -eq 10 -and $step.Y -eq 20) 'playback snapshots curve instead of reading later edits'
$fresh=New-RecoilPlayback $curve
$step=Get-RecoilStep $fresh 50
Assert ($step.X -eq 5 -and $step.Y -eq 10) 'new trigger starts with no fractional residue'
Assert-Throws { New-RecoilPlayback @(@(0,0,0)) } 'one-point curve rejected'
Assert-Throws { New-RecoilPlayback @(@(10,0,0),@(100,1,2)) } 'nonzero initial time rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(0,1,2)) } 'duplicate timestamp rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(100,1,2),@(50,1,2)) } 'decreasing timestamp rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(100,[double]::NaN,2)) } 'NaN displacement rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(100,1,[double]::PositiveInfinity)) } 'infinite displacement rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(100,1000001,2)) } 'out of range displacement rejected'
Assert-Throws { New-RecoilPlayback @(@(0,0,0),@(100,1)) } 'incomplete point rejected'
Assert-Throws { Get-RecoilStep $fresh -1 } 'negative elapsed time rejected'
Assert-Throws { Get-RecoilStep $fresh ([double]::NaN) } 'NaN elapsed time rejected'
Write-Output "PASS: $assertions assertions (interpolation, totals, timing, rounding, snapshot, validation)."
