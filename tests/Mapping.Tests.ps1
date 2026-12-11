$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\Mapping.ps1')
Add-Type -TypeDefinition $script:mappingNativeSource
$assertions=0
function Assert($condition,[string]$message) { if (!$condition) { throw "FAILED: $message" }; $script:assertions++ }
$script:events=[Collections.Generic.List[string]]::new()
$sink=[Func[int,bool,bool]]{ param($key,$down) $script:events.Add(('{0}:{1}' -f $key,$down)); return $true }
function New-TestEngine { $script:events.Clear(); return [RecoilStudio.KeyMappingEngine]::new($sink) }
$engine=New-TestEngine; $engine.SetRules(@(71),@(72))
Assert ($engine.Handle(71,$true,$false,$true)) 'G press is suppressed'
Assert ($engine.Handle(71,$false,$false,$true)) 'G release is suppressed'
Assert (($events -join ',') -eq '72:True,72:False') 'replacement produces balanced H press and release'
$engine=New-TestEngine; $engine.SetRules(@(71,72),@(72,74))
$null=$engine.Handle(71,$true,$false,$true)
Assert (!$engine.Handle(72,$true,$true,$true)) 'injected H bypasses further mapping'
Assert (($events -join ',') -eq '72:True') 'G to H does not chain into H to J'
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:True,72:False') 'auto-repeat stays balanced'
$engine=New-TestEngine; $engine.SetRules(@(71),@(72))
Assert (!$engine.Handle(71,$true,$false,$false)) 'inactive mapping passes original press'
Assert (!$engine.Handle(71,$true,$false,$true)) 'held passthrough key is not remapped when activation changes'
Assert (!$engine.Handle(71,$false,$false,$true)) 'passthrough release stays unchanged'
Assert ($events.Count -eq 0) 'inactive mapping emits nothing'
$null=$engine.Handle(71,$true,$false,$true); $engine.Reset()
Assert (($events -join ',') -eq '72:True,72:False') 'focus or profile reset releases mapped output'
Assert ($engine.Handle(71,$true,$false,$true)) 'repeat after reset remains suppressed until physical release'
$null=$engine.Handle(71,$false,$false,$true)
Assert ($events.Count -eq 2) 'original release after reset does not generate duplicate release'
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$false,$false,$true)
Assert ($events.Count -eq 4) 'fresh press works again after reset'
$engine=New-TestEngine; $engine.SetRules(@(71,74),@(72,72))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(74,$true,$false,$true)
$null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '72:True') 'shared output remains held until all mapped sources release'
$null=$engine.Handle(74,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'last shared source releases output once'
$engine=New-TestEngine; $engine.SetRules(@(71),@(72))
$null=$engine.Handle(72,$true,$false,$true); $null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$false,$false,$true)
Assert ($events.Count -eq 0) 'remap does not release an output that is held physically'
Assert (!$engine.Handle(72,$false,$false,$true)) 'physical output release passes through'
$engine=New-TestEngine; $engine.SetRules(@(71),@(72))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(72,$true,$false,$true)
Assert ($engine.Handle(72,$false,$false,$true)) 'physical release is suppressed while mapped source still holds output'
$null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'mapped source finally releases the shared physical output'
$engine=New-TestEngine; $engine.SetRules(@(71,72),@(72,71))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(72,$true,$false,$true)
$null=$engine.Handle(71,$false,$false,$true); $null=$engine.Handle(72,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,71:True,72:False,71:False') 'swapped mappings do not recurse or lose releases'
$engine=New-TestEngine; $engine.SetRules(@(71),@(72))
$null=$engine.Handle(71,$true,$false,$true); $engine.SetRules(@(71),@(74)); $null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'editing rules releases old output and ignores orphan source release'
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False,74:True,74:False') 'new rule applies only to next fresh press'
$failing=[RecoilStudio.KeyMappingEngine]::new([Func[int,bool,bool]]{ param($key,$down) return $false }); $failing.SetRules(@(71),@(72))
Assert (!$failing.Handle(71,$true,$false,$true)) 'failed injection leaves original input available'
Assert (!$failing.Handle(71,$false,$false,$true)) 'failed injection does not suppress original release'
Assert ([Runtime.InteropServices.Marshal]::SizeOf([type][RecoilStudio.KeyboardMapping+Input]) -eq $(if ([IntPtr]::Size -eq 8) { 40 } else { 28 })) 'keyboard INPUT union matches native layout'
foreach($pair in @(@(5,72),@(71,1),@(6,2))) {
 $engine=New-TestEngine;$engine.SetRules(@($pair[0]),@($pair[1]))
 Assert ($engine.Handle($pair[0],$true,$false,$true)) 'keyboard and mouse sources can be replaced'
 $null=$engine.Handle($pair[0],$false,$false,$true)
 Assert (($events -join ',') -eq ($pair[1].ToString()+':True,'+$pair[1]+':False')) 'mouse mappings emit balanced press and release'
}
foreach($case in @(@(1,2,4,0),@(2,8,16,0),@(4,32,64,0),@(5,128,256,1),@(6,128,256,2))) {
 $down=[RecoilStudio.KeyboardMapping]::CreateInput($case[0],$true);$up=[RecoilStudio.KeyboardMapping]::CreateInput($case[0],$false)
 Assert ($down.Type -eq 0 -and $up.Type -eq 0 -and $down.Data.Mouse.Flags -eq $case[1] -and $up.Data.Mouse.Flags -eq $case[2] -and $down.Data.Mouse.Data -eq $case[3]) 'mouse SendInput encoding is correct'
}
$keyboard=[RecoilStudio.KeyboardMapping]::CreateInput(71,$true)
Assert ($keyboard.Type -eq 1 -and $keyboard.Data.Keyboard.Key -eq 0 -and $keyboard.Data.Keyboard.Scan -gt 0 -and ($keyboard.Data.Keyboard.Flags -band 8) -eq 8) 'normal keyboard output uses physical scan codes'
$engine=New-TestEngine;$engine.SetRules(@(71),@(1))
$null=$engine.Handle(71,$true,$false,$true);$null=$engine.Handle(71,$true,$false,$true);$null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '1:True,1:False') 'keyboard auto-repeat does not generate repeated mouse presses'
$script:now=0
$clock=[Func[long]]{return $script:now}
function New-TimedEngine {
 $script:events.Clear();$script:now=0
 $result=[RecoilStudio.KeyMappingEngine]::new($sink,$clock)
 $result.SetRules(@(67),@(72),[int[]]@(300),50)
 return $result
}
$engine=New-TimedEngine
Assert ($engine.Handle(67,$true,$false,$true) -and $events.Count -eq 0) 'pending C is swallowed without either output'
$script:now=299;$engine.Tick($true)
Assert ($events.Count -eq 0) 'no replacement before threshold'
$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '67:True') 'short press starts original pulse on release'
$script:now=348;$engine.Tick($true)
Assert ($events.Count -eq 1) 'original pulse remains down for full 50ms'
$script:now=349;$engine.Tick($true)
Assert (($events -join ',') -eq '67:True,67:False') 'original pulse releases after 50ms'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true)
$script:now=100;$null=$engine.Handle(67,$true,$false,$true)
$script:now=300;$engine.Tick($true)
Assert (($events -join ',') -eq '72:True') 'threshold starts replacement pulse without another input'
$script:now=310;$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '72:True') 'early source release does not truncate mapped pulse'
$script:now=349;$engine.Tick($true)
Assert ($events.Count -eq 1) 'replacement uses the same 50ms duration as original'
$script:now=350;$engine.Tick($true)
Assert (($events -join ',') -eq '72:True,72:False') 'replacement releases on its own timer'
$script:now=2000;$engine.Tick($true)
Assert ($events.Count -eq 2) 'finished pulse never emits original or extra releases'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$engine.Tick($true)
foreach($time in @(310,350,400,1000,3000)){$script:now=$time;$null=$engine.Handle(67,$true,$false,$true)}
Assert (($events -join ',') -eq '72:True,72:False') 'holding source and keyboard auto-repeat never retrigger replacement'
$null=$engine.Handle(67,$false,$false,$true)
Assert ($events.Count -eq 2) 'source release after completed pulse emits nothing'
$script:now=4000;$null=$engine.Handle(67,$true,$false,$true);$script:now=4300;$engine.Tick($true);$script:now=4350;$engine.Tick($true)
Assert (($events -join ',') -eq '72:True,72:False,72:True,72:False') 'new physical press can trigger one new pulse'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$null=$engine.Handle(67,$false,$false,$true);$script:now=350;$engine.Tick($true)
Assert (($events -join ',') -eq '72:True,72:False') 'release exactly at threshold produces one full replacement pulse'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true);$engine.Tick($false);$script:now=500;$engine.Tick($true);$null=$engine.Handle(67,$false,$false,$true)
Assert ($events.Count -eq 0) 'context loss cancels pending mapping with no late original'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$engine.Tick($true);$script:now=320;$engine.Tick($false);$script:now=500;$engine.Tick($true);$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'context loss safely releases active pulse with no later duplicate'
$engine=New-TimedEngine;$engine.SetRules(@(67,71),@(72,74),[int[]]@(300,0),50)
$null=$engine.Handle(67,$true,$false,$true);$null=$engine.Handle(71,$true,$false,$true)
Assert (($events -join ',') -eq '74:True') 'unchecked mapping stays immediate while checked mapping waits'
$script:now=300;$engine.Tick($true);$script:now=350;$engine.Tick($true)
Assert (($events -join ',') -eq '74:True,72:True,72:False') 'delayed pulse finishes without releasing held immediate mapping'
$null=$engine.Handle(71,$false,$false,$true);$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '74:True,72:True,72:False,74:False') 'immediate mapping retains normal release behavior'
$engine=New-TimedEngine;$engine.SetRules(@(67,71),@(72,74),[int[]]@(300,300),50)
$null=$engine.Handle(67,$true,$false,$true);$script:now=100;$null=$engine.Handle(71,$true,$false,$true)
foreach($time in @(300,350,400,450)){$script:now=$time;$engine.Tick($true)}
Assert (($events -join ',') -eq '72:True,72:False,74:True,74:False') 'concurrent sources use independent wait and pulse timers'
$engine=New-TimedEngine;$engine.SetRules(@(67,71),@(72,72),[int[]]@(300,300),50)
$null=$engine.Handle(67,$true,$false,$true);$null=$engine.Handle(71,$true,$false,$true);$script:now=300;$engine.Tick($true);$script:now=350;$engine.Tick($true)
Assert (($events -join ',') -eq '72:True,72:False') 'overlapping pulses sharing one target remain balanced'
$engine=New-TimedEngine;$engine.SetRules(@(5),@(72),[int[]]@(300),50)
$null=$engine.Handle(5,$true,$false,$true);$script:now=100;$null=$engine.Handle(5,$false,$false,$true);$script:now=150;$engine.Tick($true)
Assert (($events -join ',') -eq '5:True,5:False') 'short mouse source replays one original mouse pulse'
$engine=New-TimedEngine;$engine.SetRules(@(67),@(1),[int[]]@(300),50)
$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$engine.Tick($true);$script:now=350;$engine.Tick($true);$null=$engine.Handle(67,$true,$false,$true);$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '1:True,1:False') 'delayed mouse output clicks once for 50ms'
$engine=New-TimedEngine;$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$engine.Tick($true);$engine.SetRules(@(67),@(74),[int[]]@(300),50)
$script:now=600;$engine.Tick($true);$null=$engine.Handle(67,$true,$false,$true);$null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'rule edit releases active pulse and blocks repeats until source release'
$unicodeSlash=[RecoilStudio.KeyboardMapping]::UnicodeKey([char]'/')
$unicodeDown=[RecoilStudio.KeyboardMapping]::CreateInput($unicodeSlash,$true)
$unicodeUp=[RecoilStudio.KeyboardMapping]::CreateInput($unicodeSlash,$false)
Assert ($unicodeDown.Data.Keyboard.Key -eq 0 -and $unicodeDown.Data.Keyboard.Scan -eq 47 -and $unicodeDown.Data.Keyboard.Flags -eq 4 -and $unicodeUp.Data.Keyboard.Flags -eq 6) 'slash stays direct Unicode without modifiers'
$divide=[RecoilStudio.KeyboardMapping]::CreateInput(111,$true)
Assert ($divide.Data.Keyboard.Scan -eq 53 -and $divide.Data.Keyboard.Key -eq 0 -and $divide.Data.Keyboard.Flags -eq 9) 'numpad slash keeps its extended physical scan code'
$engine=New-TimedEngine;$engine.SetRules(@(67),@($unicodeSlash),[int[]]@(300),50)
$null=$engine.Handle(67,$true,$false,$true);$script:now=300;$engine.Tick($true);$script:now=350;$engine.Tick($true);$script:now=1000;$null=$engine.Handle(67,$true,$false,$true)
Assert (($events -join ',') -eq ($unicodeSlash.ToString()+':True,'+$unicodeSlash+':False')) 'delayed Unicode output generates only one character pulse despite repeat'
$shiftFour=65536 -bor (1 -shl 8) -bor 52
$engine=New-TimedEngine;$engine.SetRules(@($shiftFour,52),@(72,74),[int[]]@(300,0),50)
$null=$engine.Handle(161,$true,$false,$true);$null=$engine.Handle(52,$true,$false,$true);$script:now=300;$engine.Tick($true);$script:now=350;$engine.Tick($true);$null=$engine.Handle(52,$false,$false,$true);$null=$engine.Handle(161,$false,$false,$true)
Assert (($events -join ',') -eq '72:True,72:False') 'symbol input with right Shift triggers one delayed pulse'
$events.Clear();$null=$engine.Handle(52,$true,$false,$true);$null=$engine.Handle(52,$false,$false,$true)
Assert (($events -join ',') -eq '74:True,74:False') 'plain digit keeps independent immediate mapping'
$legacy=[pscustomobject]@{MappingHoldEnabled=$true;MappingHoldMs=450;Mappings=@([pscustomobject]@{Input='C';Output='H';Enabled=$true},[pscustomobject]@{Input='G';Output='J';Enabled=$true;HoldEnabled=$false})}
Assert (Initialize-MappingSettings $legacy) 'legacy timing migrates'
Assert ($legacy.Mappings[0].HoldEnabled -and !$legacy.Mappings[1].HoldEnabled -and $legacy.MappingHoldMs -eq 450 -and !$legacy.PSObject.Properties['MappingHoldEnabled']) 'migration preserves common duration and individual flags'
Assert (!(Initialize-MappingSettings $legacy)) 'timing migration stays idempotent'
$older=[pscustomobject]@{Mappings=@([pscustomobject]@{Input='C';Output='H';Enabled=$true})};$null=Initialize-MappingSettings $older
Assert (!$older.Mappings[0].HoldEnabled -and $older.MappingHoldMs -eq 300) 'old released profiles default to immediate mappings'
$script:keyMap=@{C=67;G=71;H=72;J=74;F8=119;Shift=16;MouseLeft=1;MouseX2=6}
Initialize-MappingKeys
$globalRow=[pscustomobject]@{Input='C';Output='H';Enabled=$true;HoldEnabled=$true}
$localRows=@([pscustomobject]@{Input='C';Output='J';Enabled=$true;HoldEnabled=$false},[pscustomobject]@{Input='G';Output='J';Enabled=$true;HoldEnabled=$false})
$merged=Get-EffectiveMappings @($globalRow) $localRows 450 300
Assert ($merged.Count -eq 2 -and $merged[0].Output -eq 'H' -and $merged[0].DelayMs -eq 450 -and $merged[1].Input -eq 'G' -and $merged[1].DelayMs -eq 0) 'active global mapping overrides conflicting game input and preserves other game mappings'
$globalRow.Enabled=$false;$merged=Get-EffectiveMappings @($globalRow) $localRows 450 300
Assert ($merged[0].Output -eq 'J' -and $merged[0].DelayMs -eq 0) 'disabled global mapping restores local rule'
$globalRow.Enabled=$true;$merged=Get-EffectiveMappings @($globalRow) @() 450 300
Assert ($merged.Count -eq 1 -and $merged[0].Input -eq 'C') 'global mapping also works for game with no local mappings'
$rootState=[pscustomobject]@{};Initialize-GlobalMappingSettings $rootState
Assert ($rootState.GlobalMappings.Count -eq 0 -and $rootState.GlobalMappingHoldMs -eq 300) 'global defaults do not add active mappings'
$combo=[RecoilStudio.KeyMappingEngine]::CombinationOutput(3,72)
$engine=New-TestEngine
$engine.SetRules(@(71),@($combo))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$true,$false,$true)
$null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '162:True,160:True,72:True,72:False,160:False,162:False') 'combination presses modifiers first, ignores repeat, then releases backwards'
$engine=New-TestEngine
$engine.SetRules(@(71,74),@($combo,[RecoilStudio.KeyMappingEngine]::CombinationOutput(2,75)))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(74,$true,$false,$true)
$null=$engine.Handle(71,$false,$false,$true); $engine.Reset()
Assert (($events -join ',') -eq '162:True,160:True,72:True,75:True,72:False,160:False,75:False,162:False') 'shared modifier remains held until every output releases it'
$engine=New-TestEngine
$engine.SetRules(@(71),@($combo))
$null=$engine.Handle(162,$true,$false,$true); $null=$engine.Handle(71,$true,$false,$true)
$engine.Tick($false)
Assert (($events -join ',') -eq '160:True,72:True,72:False,160:False') 'focus loss releases generated keys while preserving a physically held modifier'
Assert (!$engine.Handle(162,$false,$false,$true)) 'physical modifier release remains available'
$engine=New-TimedEngine
$engine.SetRules(@(67),@($combo),[int[]]@(300),50)
$null=$engine.Handle(67,$true,$false,$true); $script:now=300; $engine.Tick($true)
$script:now=350; $engine.Tick($true); $null=$engine.Handle(67,$false,$false,$true)
Assert (($events -join ',') -eq '162:True,160:True,72:True,72:False,160:False,162:False') 'delayed mapping emits one complete shortcut pulse'
$events.Clear()
$failChord=[RecoilStudio.KeyMappingEngine]::new([Func[int,bool,bool]]{
 param($key,$down)
 if ($key -eq 72) { return $false }
 $script:events.Add(('{0}:{1}' -f $key,$down))
 return $true
})
$failChord.SetRules(@(71),@($combo))
Assert (!$failChord.Handle(71,$true,$false,$true) -and ($events -join ',') -eq '162:True,160:True,160:False,162:False') 'failed main-key injection releases modifiers and passes the original press through'
Assert ((Get-MappingOutputCode 'Ctrl+Shift+H' -AllowCombinations) -eq $combo) 'stored chord resolves to the same runtime output'
$shortcut=[pscustomobject]@{Input='G';Output='Ctrl+Shift+H';Enabled=$true;HoldEnabled=$false}
$merged=Get-EffectiveMappings @() @($shortcut) 450 300
Assert ($merged.Count -eq 1 -and $merged[0].Output -eq 'Ctrl+Shift+H') 'game mapping accepts and retains the shortcut'
$globalRejected=$false
try { $null=Read-MappingRows @($shortcut) } catch { $globalRejected=$true }
Assert $globalRejected 'global mappings continue to accept single outputs only'
Assert ((Get-MappingOutputCode '+' -AllowCombinations) -eq [RecoilStudio.KeyboardMapping]::UnicodeKey([char]'+')) 'existing plus-character mapping remains a single key'
$mouseCombo=Get-MappingOutputCode 'Ctrl+MouseLeft' -AllowCombinations
Assert ($mouseCombo -eq [RecoilStudio.KeyMappingEngine]::CombinationOutput(2,1)) 'Ctrl and left mouse encode as one game mapping output'
$engine=New-TestEngine
$engine.SetRules(@(71),@($mouseCombo))
$null=$engine.Handle(71,$true,$false,$true); $null=$engine.Handle(71,$true,$false,$true)
$null=$engine.Handle(71,$false,$false,$true)
Assert (($events -join ',') -eq '162:True,1:True,1:False,162:False') 'Ctrl-left-click emits one mouse press and releases the button before Ctrl'
$mouseCombo=Get-MappingOutputCode 'Shift+Alt+MouseX2' -AllowCombinations
$engine=New-TimedEngine
$engine.SetRules(@(67),@($mouseCombo),[int[]]@(300),50)
$null=$engine.Handle(67,$true,$false,$true); $script:now=300; $engine.Tick($true)
$engine.Tick($false)
Assert (($events -join ',') -eq '160:True,164:True,6:True,6:False,164:False,160:False') 'delayed mouse combination releases all generated inputs on focus loss'
Write-Output "PASS: $assertions mapping routing assertions (no real keyboard or mouse events emitted)."
