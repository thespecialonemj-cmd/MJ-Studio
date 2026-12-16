$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.Equalizer-'+[guid]::NewGuid().ToString('N'))
function Assert-Eq([bool]$condition,[string]$message) { if (!$condition) { throw $message } }

try {
 [void][IO.Directory]::CreateDirectory((Join-Path $fixture 'src'))
 Copy-Item -Path (Join-Path $root 'src\*') -Destination (Join-Path $fixture 'src')
 Copy-Item -LiteralPath (Join-Path $root 'UpdateSchema.json') -Destination $fixture
 $appPath=Join-Path $fixture 'src\App.ps1'
 $app=Get-Content -LiteralPath $appPath -Raw -Encoding UTF8
 $app.Replace('else { $window.Close() }','else { }') | Set-Content -LiteralPath $appPath -Encoding UTF8
 . $appPath -Check

 $directory=Join-Path $fixture 'fake-apo'
 [void][IO.Directory]::CreateDirectory($directory)
 $config=Join-Path $directory 'config.txt'
 $original='Preamp: -3 dB'+[Environment]::NewLine+'Device: Existing Headset'
 [IO.File]::WriteAllText($config,$original,[Text.UTF8Encoding]::new($true))
 $device=[guid]::NewGuid().ToString('B')
 $game=[pscustomobject]@{Id='test'; Name='EQ Test'; UseRecoil=$false}
 $script:state.Games=@($game)
 $script:state.ActiveGameId=$game.Id
 Refresh-Games
 Show-GameEqualizer
 Assert-Eq ($EqualizerTab.IsSelected -and $EqualizerBandRows.Children.Count -eq 5) 'EQ UI unavailable for a game without recoil.'
 Assert-Eq (!$script:eqEditor.Enabled -and $script:eqEditor.Bands[0].Gain -eq 0) 'Old profiles must default to a neutral, disabled EQ.'
 $script:eqEditor.Device=$device
 $script:eqEditor.Enabled=$true
 $script:eqEditor.Bands[2].Gain=4
 $EqualizerChart.Measure([Windows.Size]::new(700,206))
 $EqualizerChart.Arrange([Windows.Rect]::new(0,0,700,206))
 Draw-GameEqualizer
 Assert-Eq ($EqualizerChart.Children[$EqualizerChart.Children.Count-1].Points.Count -eq 151) 'EQ did not plot the configured frequency response.'
 Save-GameEqualizerSettings
 $saved=Get-Content -LiteralPath $script:storage -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert-Eq ($saved.Games[0].Equalizer.Device -eq $device -and $saved.Games[0].Equalizer.Bands[2].Gain -eq 4) 'EQ settings were not persisted.'
 Assert-Eq ([Math]::Abs([RecoilStudio.EqualizerAudio]::Response(1000,1000,4,1)-4) -lt .001) 'Frequency response at filter center is incorrect.'

 function Get-ApoInstallation { return @{ConfigPath=$directory} }
 function Test-ApoPlaybackRegistration($id,$installation) { return $id -eq $device }
 Open-EqualizerSession $directory -Configure
 Open-EqualizerSession $directory -Configure
 Assert-Eq (([IO.File]::ReadAllText($config)).EndsWith($original)) 'Existing APO config was modified or can suppress the managed include.'
 Assert-Eq (([regex]::Matches([IO.File]::ReadAllText($config),'Include: GameManager-Equalizer.txt')).Count -eq 1) 'Setup duplicated the managed include.'
 Assert-Eq (([IO.File]::ReadAllText((Join-Path $directory 'config.GameManager.backup'))) -eq $original) 'The initial APO config backup was not preserved.'

 $managed=Join-Path $directory 'GameManager-Equalizer.txt'
 Update-GameEqualizer $game $true
 $active=[IO.File]::ReadAllText($managed)
 Assert-Eq ($active.Contains("Device: $device") -and $active.Contains('Preamp: -4 dB') -and $active.Contains('Filter: ON PK Fc 1000 Hz Gain 4 dB Q 1')) 'Game EQ was not applied to the selected endpoint.'
 Update-GameEqualizer $game $false
 Assert-Eq (([IO.File]::ReadAllText($managed)) -eq [RecoilStudio.EqualizerAudio]::Neutral) 'Leaving the game did not neutralize the managed filters.'
 Update-GameEqualizer $game $true
 Close-GameEqualizer
 Assert-Eq (([IO.File]::ReadAllText($managed)) -eq [RecoilStudio.EqualizerAudio]::Neutral) 'Closing Game Manager did not neutralize the managed filters.'
 'PASS: Equalizer UI, profile persistence, additive APO setup, device filtering, and foreground/close transitions.'
} finally {
 if ($window) { $window.Close() }
 if ((Split-Path $fixture -Leaf) -like 'GameManager.Equalizer-*' -and [IO.Directory]::Exists($fixture)) {
  Remove-Item -LiteralPath $fixture -Recurse -Force
 }
}
