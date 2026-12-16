$script:eqInstallKey='HKLM:\SOFTWARE\EqualizerAPO'
# SHA-256 of the official unsigned EqualizerAPO-x64-1.4.2.exe.
$script:eqHash='7403BE7427BBE1936A40DDED082829B6E217FC4F5990FEE5CBA501F0AE055AFA'
$script:eqApplied=$false
$script:eqTarget=''
$script:eqCulture=[Globalization.CultureInfo]::InvariantCulture

function Initialize-EqualizerAudio {
 if (!('RecoilStudio.EqualizerAudio' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'EqualizerAudio.cs') }
}
function Get-ApoInstallation {
 Get-ItemProperty -LiteralPath $script:eqInstallKey -ErrorAction SilentlyContinue
}
function Test-ApoPlaybackRegistration([string]$id,$installation) {
 $guid=[guid]::Empty
 if (!$installation.InstallPath -or ![guid]::TryParse($id,[ref]$guid)) { return $false }
 $fx=Get-Item -LiteralPath ("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render\{0:B}\FxProperties" -f $guid) -ErrorAction SilentlyContinue
 if (!$fx) { return $false }
 $dll=Join-Path $installation.InstallPath 'EqualizerAPO.dll'
 try {
  foreach ($slot in 2,6,7,14,15) {
   foreach ($registered in @($fx.GetValue("{d04e05a6-594b-4fb6-a80d-01af5eed7d1d},$slot"))) {
    $clsid=[guid]::Empty
    if (![guid]::TryParse([string]$registered,[ref]$clsid)) { continue }
    $server=Get-Item -LiteralPath ("HKLM:\SOFTWARE\Classes\CLSID\{0:B}\InprocServer32" -f $clsid) -ErrorAction SilentlyContinue
    if ($server) {
     try { if ([string]$server.GetValue('') -eq $dll) { return $true } }
     finally { $server.Close() }
    }
   }
  }
  return $false
 } finally { $fx.Close() }
}
function ConvertTo-EqNumber($value,[double]$default,[double]$min,[double]$max) {
 $number=0.0
 if (![double]::TryParse([Convert]::ToString($value,$script:eqCulture),[Globalization.NumberStyles]::Float,$script:eqCulture,[ref]$number) -or
     [double]::IsNaN($number) -or $number -lt $min -or $number -gt $max) { return $default }
 return $number
}
function Get-GameEqualizerSettings($game) {
 $saved=$game.Equalizer
 $frequencies=@(80,250,1000,3000,8000)
 $bands=@(for ($i=0; $i -lt $frequencies.Count; $i++) {
  $band=if ($i -lt @($saved.Bands).Count) { @($saved.Bands)[$i] }
  [pscustomobject]@{
   Frequency=(ConvertTo-EqNumber $band.Frequency $frequencies[$i] 20 20000)
   Gain=(ConvertTo-EqNumber $band.Gain 0 -12 12)
   Q=(ConvertTo-EqNumber $band.Q 1 .2 10)
  }
 })
 $guid=[guid]::Empty
 $id=if ([guid]::TryParse([string]$saved.Device,[ref]$guid)) { $guid.ToString('B') } else { '' }
 return [pscustomobject]@{ Enabled=($saved.Enabled -is [bool] -and $saved.Enabled); Device=$id; Bands=$bands }
}
function Get-GameEqualizerPreset($settings) {
 $bands=@($settings.Bands | Where-Object Gain -ne 0)
 $guid=[guid]::Empty
 if (!$bands.Count -or ![guid]::TryParse($settings.Device,[ref]$guid)) { return [RecoilStudio.EqualizerAudio]::Neutral }
 $lines=@("# GameManager Equalizer","Device: $($guid.ToString('B'))",'Stage: post-mix','Channel: all')
 $headroom=0.0
 foreach ($band in $bands) { $headroom += [Math]::Max(0,$band.Gain) }
 if ($headroom -gt 0) { $lines+='Preamp: '+(-$headroom).ToString('0.###',$script:eqCulture)+' dB' }
 foreach ($band in $bands) {
  $lines+='Filter: ON PK Fc '+$band.Frequency.ToString('0.###',$script:eqCulture)+' Hz Gain '+$band.Gain.ToString('0.###',$script:eqCulture)+' dB Q '+$band.Q.ToString('0.###',$script:eqCulture)
 }
 return ($lines -join [Environment]::NewLine) + [Environment]::NewLine
}
function Test-GameEqualizerLinked([string]$directory) {
 if (!$directory) { return $false }
 $config=Join-Path $directory 'config.txt'
 if (![IO.File]::Exists($config)) { return $false }
 foreach ($line in [IO.File]::ReadAllLines($config)) {
  if ($line.Trim() -eq 'Include: GameManager-Equalizer.txt') { return $true }
 }
 return $false
}
function Open-EqualizerSession([string]$directory,[switch]$Configure) {
 if (!$directory -or ![IO.Directory]::Exists($directory)) { throw 'Equalizer-APO-Konfigurationsordner fehlt.' }
 if ($script:eqSession -and $script:eqDirectory -ne $directory) { Close-GameEqualizer }
 if (!$script:eqSession) {
  $lock=Join-Path $directory '.gamemanager-equalizer.lock'
  $script:eqSession=[IO.File]::Open($lock,'OpenOrCreate','ReadWrite','None')
  $script:eqDirectory=$directory
  try { [RecoilStudio.EqualizerAudio]::WritePreset($directory,[RecoilStudio.EqualizerAudio]::Neutral) }
  catch { $script:eqSession.Dispose(); $script:eqSession=$null; throw }
 }
 if ($Configure) { [RecoilStudio.EqualizerAudio]::Configure($directory) | Out-Null }
}
function Close-GameEqualizer {
 if (!$script:eqSession) { return }
 try {
  if ($script:eqApplied) { [RecoilStudio.EqualizerAudio]::WritePreset($script:eqDirectory,[RecoilStudio.EqualizerAudio]::Neutral) }
 } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
 finally { $script:eqSession.Dispose(); $script:eqSession=$null; $script:eqApplied=$false }
}
function Update-GameEqualizer($game,[bool]$foreground) {
 $wanted=$game.Equalizer.Enabled -is [bool] -and $game.Equalizer.Enabled -and $foreground -and $game.Equalizer.Device
 $target=if ($wanted) { "$($game.Id)|$($game.Equalizer.Device)" } else { '' }
 if ($script:eqTarget -eq $target -or ($script:eqRetryAfter -and [DateTime]::UtcNow -lt $script:eqRetryAfter)) { return }
 try {
  if ($script:eqApplied) {
   [RecoilStudio.EqualizerAudio]::WritePreset($script:eqDirectory,[RecoilStudio.EqualizerAudio]::Neutral)
   $script:eqApplied=$false
  }
  if ($wanted) {
   $settings=Get-GameEqualizerSettings $game
   if ($settings.Device) {
    Initialize-EqualizerAudio
    $installation=Get-ApoInstallation
    if ((Test-GameEqualizerLinked $installation.ConfigPath) -and (Test-ApoPlaybackRegistration $settings.Device $installation)) {
     $preset=Get-GameEqualizerPreset $settings
     if ($preset -ne [RecoilStudio.EqualizerAudio]::Neutral) {
      Open-EqualizerSession $installation.ConfigPath
      [RecoilStudio.EqualizerAudio]::WritePreset($script:eqDirectory,$preset)
      $script:eqApplied=$true
     }
    }
   }
  }
  $script:eqTarget=$target
 } catch {
  $EqualizerDeviceStatus.Text='EQ-Ausgabe fehlgeschlagen: '+$_.Exception.Message
  if ($script:eqApplied) { $script:eqRetryAfter=[DateTime]::UtcNow.AddSeconds(1) }
  else { $script:eqTarget=$target }
 }
 if ($EqualizerTab.IsSelected) { Update-EqualizerStatus }
}
function Update-EqualizerStatus {
 $EqualizerLiveStatus.Text=if (!$script:eqEditor.Enabled) { 'Spiel-EQ deaktiviert' }
 elseif (!$script:eqReady) { 'Einrichtung erforderlich' }
 elseif ($script:eqApplied) { 'Spiel-EQ aktiv' }
 elseif (!@($script:eqEditor.Bands | Where-Object Gain -ne 0).Count) { 'Alle Bänder neutral' }
 else { 'Bereit · beim Spiel im Vordergrund' }
}
function Set-EqualizerStatusForDevice {
 $installation=Get-ApoInstallation
 $selected=$EqualizerDevice.SelectedItem
 $script:eqReady=$false
 $EqualizerSetup.IsEnabled=[bool]$selected -and !$script:eqSetupTimer.IsEnabled
 if (!$selected) { $EqualizerDeviceStatus.Text='Bitte ein verfügbares Wiedergabegerät auswählen.' }
 elseif (!$installation.InstallPath) { $EqualizerDeviceStatus.Text='Equalizer APO ist noch nicht installiert.' }
 elseif (!(Test-ApoPlaybackRegistration $selected.Id $installation)) { $EqualizerDeviceStatus.Text='Gerät einmal im Equalizer APO Device Selector für die Wiedergabe aktivieren.' }
 elseif (!(Test-GameEqualizerLinked $installation.ConfigPath)) { $EqualizerDeviceStatus.Text='Gerät in Equalizer APO gewählt. Über „EQ einrichten“ mit dem Game Manager verbinden.' }
 else { $script:eqReady=$true; $EqualizerDeviceStatus.Text='Equalizer APO für dieses Gerät eingerichtet.' }
 Update-EqualizerStatus
}
function Draw-GameEqualizer {
 if (!$script:eqEditor -or $EqualizerChart.ActualWidth -lt 100) { return }
 Initialize-EqualizerAudio
 $EqualizerChart.Children.Clear()
 $left=39.0; $right=$EqualizerChart.ActualWidth-14
 $top=14.0; $bottom=$EqualizerChart.ActualHeight-24
 $grid=[Windows.Media.BrushConverter]::new().ConvertFromString('#293946')
 $zero=[Windows.Media.BrushConverter]::new().ConvertFromString('#566E87')
 $accent=[Windows.Media.BrushConverter]::new().ConvertFromString('#60CDFF')
 $muted=[Windows.Media.BrushConverter]::new().ConvertFromString('#A4B4C9')
 foreach ($db in 12,6,0,-6,-12) {
  $y=$top+(12-$db)/24*($bottom-$top)
  $line=[Windows.Shapes.Line]::new()
  $line.X1=$left; $line.X2=$right; $line.Y1=$y; $line.Y2=$y
  $line.Stroke=if ($db -eq 0) { $zero } else { $grid }
  [void]$EqualizerChart.Children.Add($line)
  $label=[Windows.Controls.TextBlock]::new()
  $label.Text=$db.ToString('+0;-0;0')+' dB'; $label.Foreground=$muted; $label.FontSize=10
  [Windows.Controls.Canvas]::SetLeft($label,3); [Windows.Controls.Canvas]::SetTop($label,$y-8)
  [void]$EqualizerChart.Children.Add($label)
 }
 foreach ($hz in 20,100,500,1000,5000,10000,20000) {
  $x=$left+[Math]::Log10($hz/20)/3*($right-$left)
  $line=[Windows.Shapes.Line]::new()
  $line.X1=$x; $line.X2=$x; $line.Y1=$top; $line.Y2=$bottom; $line.Stroke=$grid
  [void]$EqualizerChart.Children.Add($line)
  $label=[Windows.Controls.TextBlock]::new()
  $label.Text=if ($hz -ge 1000) { [string]($hz/1000)+'k' } else { [string]$hz }
  $label.Foreground=$muted; $label.FontSize=10
  [Windows.Controls.Canvas]::SetLeft($label,$x-11); [Windows.Controls.Canvas]::SetTop($label,$bottom+5)
  [void]$EqualizerChart.Children.Add($label)
 }
 $curve=[Windows.Shapes.Polyline]::new()
 $curve.Stroke=$accent; $curve.StrokeThickness=2
 $activeBands=@($script:eqEditor.Bands | Where-Object Gain -ne 0)
 foreach ($point in 0..150) {
  $hz=20*[Math]::Pow(1000,$point/150)
  $db=0.0
  foreach ($band in $activeBands) { $db+=[RecoilStudio.EqualizerAudio]::Response($hz,$band.Frequency,$band.Gain,$band.Q) }
  $x=$left+$point/150*($right-$left)
  $y=$top+(12-[Math]::Max(-12,[Math]::Min(12,$db)))/24*($bottom-$top)
  $curve.Points.Add([Windows.Point]::new($x,$y))
 }
 [void]$EqualizerChart.Children.Add($curve)
 $headroom=0.0
 foreach ($band in $activeBands) { $headroom += [Math]::Max(0,$band.Gain) }
 $EqualizerChart.ToolTip='Filterkurve ohne automatische Pegelreserve · Reserve '+$headroom.ToString('0.##')+' dB'
}
function Save-GameEqualizerSettings {
 $game=Current-Game
 if (!$game -or $script:eqLoading -or $script:eqEditorGameId -ne $game.Id) { return }
 $old=$game.PSObject.Properties['Equalizer']
 $previous=$old.Value
 $settings=$script:eqEditor | ConvertTo-Json -Depth 5 -Compress | ConvertFrom-Json
 $game | Add-Member -NotePropertyName Equalizer -NotePropertyValue $settings -Force
 try { Save-State } catch {
  if ($old) { $game.Equalizer=$previous } else { $game.PSObject.Properties.Remove('Equalizer') }
  throw
 }
 $script:eqTarget='!changed'
 Update-GameEqualizer $game (Test-GameProcessForeground)
 Update-EqualizerStatus
}

function New-EqualizerBandRow([int]$index) {
 $band=$script:eqEditor.Bands[$index]
 $number=$index+1
 $row=[Windows.Controls.Grid]::new()
 $row.Margin='8,2,8,2'
 if ($index % 2 -eq 1) { $row.Background=[Windows.Media.BrushConverter]::new().ConvertFromString('#1D2531') }
 foreach ($width in '36','100','76','*','80') {
  $column=[Windows.Controls.ColumnDefinition]::new()
  $column.Width=[Windows.GridLengthConverter]::new().ConvertFromString($width)
  $row.ColumnDefinitions.Add($column)
 }
 $label=[Windows.Controls.TextBlock]::new()
 $label.Text=[string]$number; $label.VerticalAlignment='Center'
 [void]$row.Children.Add($label)
 $label=[Windows.Controls.TextBlock]::new()
 $label.Text='Glocke'; $label.VerticalAlignment='Center'
 [Windows.Controls.Grid]::SetColumn($label,2)
 [void]$row.Children.Add($label)
 foreach ($field in @(@('Frequency','Frequenz',1,20,20000),@('Q','Q-Faktor',4,.2,10))) {
  $inputBox=[Windows.Controls.TextBox]::new()
  $inputBox.Text=$band.($field[0]).ToString('0.###')
  $inputBox.Tag=[pscustomobject]@{ Index=$index; Key=$field[0]; Min=$field[3]; Max=$field[4]; Label=$field[1]; GameId=$script:eqEditorGameId }
  $inputBox.Margin='0,0,8,0'
  $inputBox.ToolTip="$($field[1]) · Eingabe mit Enter oder beim Verlassen übernehmen"
  [Windows.Automation.AutomationProperties]::SetName($inputBox,"$($field[1]) Band $number")
  [Windows.Controls.Grid]::SetColumn($inputBox,$field[2])
  $inputBox.Add_LostKeyboardFocus({ param($sender,$eventArgs) Set-EqualizerBandText $sender })
  $inputBox.Add_KeyDown({ param($sender,$eventArgs) if ($eventArgs.Key -eq 'Enter') { Set-EqualizerBandText $sender; $eventArgs.Handled=$true } })
  [void]$row.Children.Add($inputBox)
 }
 $dock=[Windows.Controls.DockPanel]::new(); $dock.Margin='0,0,9,0'
 $readout=[Windows.Controls.TextBlock]::new()
 $readout.Width=42; $readout.TextAlignment='Right'; $readout.VerticalAlignment='Center'; $readout.Text=$band.Gain.ToString('+0.#;-0.#;0')
 [Windows.Controls.DockPanel]::SetDock($readout,'Right')
 [void]$dock.Children.Add($readout)
 $slider=[Windows.Controls.Slider]::new()
 $slider.Minimum=-12; $slider.Maximum=12; $slider.TickFrequency=.5; $slider.IsSnapToTickEnabled=$true
 $slider.VerticalAlignment='Center'; $slider.Value=$band.Gain
 $slider.Tag=[pscustomobject]@{ Index=$index; Readout=$readout; GameId=$script:eqEditorGameId }
 [Windows.Automation.AutomationProperties]::SetName($slider,"Pegel Band $number")
 $slider.Add_ValueChanged({ param($sender,$eventArgs)
  if ($script:eqLoading -or $sender.Tag.GameId -ne $script:eqEditorGameId) { return }
  $script:eqEditor.Bands[$sender.Tag.Index].Gain=$sender.Value
  $sender.Tag.Readout.Text=$sender.Value.ToString('+0.#;-0.#;0')
  Draw-GameEqualizer
  $script:eqEditTimer.Stop(); $script:eqEditTimer.Start()
 })
 [void]$dock.Children.Add($slider)
 [Windows.Controls.Grid]::SetColumn($dock,3)
 [void]$row.Children.Add($dock)
 return $row
}
function Set-EqualizerBandText($control) {
 $field=$control.Tag
 if ($script:eqLoading -or $field.GameId -ne $script:eqEditorGameId) { return }
 $band=$script:eqEditor.Bands[$field.Index]
 $number=ConvertTo-EqNumber ($control.Text.Replace(',','.')) ([double]::NaN) $field.Min $field.Max
 if ([double]::IsNaN($number)) {
  $control.Text=$band.($field.Key).ToString('0.###')
  $EqualizerDeviceStatus.Text="$($field.Label) muss zwischen $($field.Min) und $($field.Max) liegen."
  return
 }
 $number=[Math]::Round($number,3)
 if ($band.($field.Key) -eq $number) { return }
 $band.($field.Key)=$number
 $control.Text=$number.ToString('0.###')
 try { Save-GameEqualizerSettings; Set-EqualizerStatusForDevice; Draw-GameEqualizer } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
}
function Refresh-EqualizerDevices {
 Initialize-EqualizerAudio
 $script:eqLoading=$true
 try {
  $devices=@([RecoilStudio.EqualizerAudio]::ListRenderDevices() | Sort-Object Name)
  $EqualizerDevice.ItemsSource=$devices
  $EqualizerDevice.SelectedValue=$script:eqEditor.Device
 } finally { $script:eqLoading=$false }
 Set-EqualizerStatusForDevice
}
function Flush-EqualizerEdits {
 if ($script:eqEditTimer -and $script:eqEditTimer.IsEnabled) {
  $script:eqEditTimer.Stop()
  try { Save-GameEqualizerSettings } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
 }
}
function Show-GameEqualizer {
 $game=Current-Game
 if (!$game) { return }
 Commit-CurveTable
 Flush-EqualizerEdits
 $script:eqEditorGameId=$game.Id
 $script:eqEditor=Get-GameEqualizerSettings $game
 $script:eqLoading=$true
 try {
  $EqualizerEnabled.IsChecked=$script:eqEditor.Enabled
  $EqualizerBandRows.Children.Clear()
  foreach ($i in 0..($script:eqEditor.Bands.Count-1)) { [void]$EqualizerBandRows.Children.Add((New-EqualizerBandRow $i)) }
 } finally { $script:eqLoading=$false }
 $GameTabs.SelectedItem=$EqualizerTab
 $ProfileDetailsScroll.ScrollToTop()
 Refresh-EqualizerDevices
 Draw-GameEqualizer
}
function Connect-GameEqualizer {
 $installation=Get-ApoInstallation
 if (!(Test-ApoPlaybackRegistration $EqualizerDevice.SelectedValue $installation)) { return }
 $linked=Test-GameEqualizerLinked $installation.ConfigPath
 Open-EqualizerSession $installation.ConfigPath -Configure:(!$linked)
 $script:eqTarget='!changed'
 Set-EqualizerStatusForDevice
}
function Start-EqualizerSetup {
 if (!$EqualizerDevice.SelectedItem -or $script:eqSetupTimer.IsEnabled) { return }
 $installation=Get-ApoInstallation
 if (Test-ApoPlaybackRegistration $EqualizerDevice.SelectedValue $installation) { Connect-GameEqualizer; return }
 $deviceName=$EqualizerDevice.SelectedItem.Name
 $message="Wähle im Equalizer APO Device Selector einmal dieses Ausgabegerät aus: $deviceName."
 if (!$installation.InstallPath) { $message="Equalizer APO wird von der offiziellen Projektseite bezogen. Bestätige anschließend die Windows-Administratorabfrage und wähle im Device Selector folgendes Ausgabegerät: $deviceName." }
 $answer=[Windows.MessageBox]::Show($window,$message,'Equalizer APO einrichten','OKCancel','Information')
 if ($answer -ne 'OK') { return }
 $script:eqSetupDevice=[string]$EqualizerDevice.SelectedValue
 if ($installation.InstallPath) {
  $selector=Join-Path $installation.InstallPath 'DeviceSelector.exe'
  if (![IO.File]::Exists($selector)) { $selector=Join-Path $installation.InstallPath 'Configurator.exe' }
  if (![IO.File]::Exists($selector)) { throw 'Equalizer APO Device Selector fehlt.' }
  $script:eqSetupProcess=Start-Process -FilePath $selector -Verb RunAs -PassThru
 } elseif ($env:PROCESSOR_ARCHITECTURE -eq 'AMD64' -and !$env:PROCESSOR_ARCHITEW6432) {
  $file=Join-Path ([IO.Path]::GetTempPath()) ('GameManager-EqualizerAPO-'+[guid]::NewGuid().ToString('N')+'.exe')
  [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $client=[Net.WebClient]::new()
  try {
   $task=$client.DownloadFileTaskAsync([uri]'https://downloads.sourceforge.net/project/equalizerapo/1.4.2/EqualizerAPO-x64-1.4.2.exe',$file)
   $script:eqDownload=@{File=$file; Client=$client; Task=$task; Started=[DateTime]::UtcNow}
  } catch { $client.Dispose(); throw }
  $EqualizerDeviceStatus.Text='Equalizer APO wird heruntergeladen …'
 } else {
  Start-Process 'https://sourceforge.net/projects/equalizerapo/files/1.4.2/'
  $EqualizerDeviceStatus.Text='Passenden Installer auf der Projektseite wählen. Anschließend „Geräte aktualisieren“ und „EQ einrichten“ anklicken.'
  return
 }
 $EqualizerSetup.IsEnabled=$false
 $script:eqSetupTimer.Start()
}
function Stop-EqualizerSetup {
 $script:eqSetupTimer.Stop()
 if ($script:eqSetupProcess) { $script:eqSetupProcess.Dispose(); $script:eqSetupProcess=$null }
 if ($script:eqDownload) {
  if (!$script:eqDownload.Task.IsCompleted) { $script:eqDownload.Client.CancelAsync() }
  $script:eqDownload.Client.Dispose()
  Remove-Item -LiteralPath $script:eqDownload.File -Force -ErrorAction SilentlyContinue
  $script:eqDownload=$null
 }
 $EqualizerSetup.IsEnabled=[bool]$EqualizerDevice.SelectedItem
}
function Complete-EqualizerSetup {
 try {
  if ($script:eqDownload -and !$script:eqSetupProcess) {
   $download=$script:eqDownload
   if (!$download.Task.IsCompleted) {
    if (([DateTime]::UtcNow-$download.Started).TotalMinutes -ge 3) { throw 'Zeitüberschreitung beim Download von Equalizer APO.' }
    return
   }
   [void]$download.Task.GetAwaiter().GetResult()
   if ((Get-FileHash -LiteralPath $download.File -Algorithm SHA256).Hash -ne $script:eqHash) { throw 'Der heruntergeladene Installer hat eine unerwartete Prüfsumme.' }
   $script:eqSetupProcess=Start-Process -FilePath $download.File -Verb RunAs -PassThru
   $EqualizerDeviceStatus.Text='Equalizer APO wird eingerichtet …'
   return
  }
  if (!$script:eqSetupProcess.HasExited) { return }
  Stop-EqualizerSetup
  Refresh-EqualizerDevices
  if ([string]$EqualizerDevice.SelectedValue -eq $script:eqSetupDevice) { Connect-GameEqualizer }
 } catch {
  Stop-EqualizerSetup
  $EqualizerDeviceStatus.Text='Einrichtung fehlgeschlagen: '+$_.Exception.Message
 }
}
function Set-GameEqualizerEnabled([bool]$enabled) {
 if ($script:eqLoading) { return }
 $script:eqEditor.Enabled=$enabled
 try { Save-GameEqualizerSettings } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
}
function Initialize-GameEqualizer {
 $script:eqSetupTimer=[Windows.Threading.DispatcherTimer]::new()
 $script:eqSetupTimer.Interval=[TimeSpan]::FromMilliseconds(300)
 $script:eqSetupTimer.Add_Tick({ Complete-EqualizerSetup })
 $script:eqEditTimer=[Windows.Threading.DispatcherTimer]::new()
 $script:eqEditTimer.Interval=[TimeSpan]::FromMilliseconds(170)
 $script:eqEditTimer.Add_Tick({ Flush-EqualizerEdits })
 $window.Add_Closing({ Flush-EqualizerEdits; Stop-EqualizerSetup })
 $OpenEqualizer.Add_Click({ try { Show-GameEqualizer } catch { Notify-Error $_ } })
 $EqualizerChart.Add_SizeChanged({ if ($EqualizerTab.IsSelected) { Draw-GameEqualizer } })
 $EqualizerEnabled.Add_Checked({ Set-GameEqualizerEnabled $true })
 $EqualizerEnabled.Add_Unchecked({ Set-GameEqualizerEnabled $false })
 $EqualizerDevice.Add_SelectionChanged({
  if ($script:eqLoading -or !$EqualizerDevice.SelectedItem) { return }
  $script:eqEditor.Device=$EqualizerDevice.SelectedValue
  try { Save-GameEqualizerSettings; Set-EqualizerStatusForDevice } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
 })
 $EqualizerRefresh.Add_Click({ try { Refresh-EqualizerDevices } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message } })
 $EqualizerSetup.Add_Click({ try { Start-EqualizerSetup } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message } })
 $EqualizerReset.Add_Click({
  try {
   foreach ($band in $script:eqEditor.Bands) { $band.Gain=0.0 }
   Save-GameEqualizerSettings
   Show-GameEqualizer
  } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
 })
 if (!$Check) {
  try {
   $installation=Get-ApoInstallation
   if ((Test-GameEqualizerLinked $installation.ConfigPath) -and [IO.File]::Exists((Join-Path $installation.ConfigPath 'GameManager-Equalizer.txt'))) {
    Initialize-EqualizerAudio
    Open-EqualizerSession $installation.ConfigPath
   }
  } catch { $EqualizerDeviceStatus.Text=$_.Exception.Message }
 }
}
