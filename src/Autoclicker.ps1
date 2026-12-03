function Initialize-Autoclicker {
 if (!$script:state.PSObject.Properties['AutoclickerKey']) {
  $script:state | Add-Member -NotePropertyName AutoclickerKey -NotePropertyValue ''
 }
 $script:autoclickerWindow=[IntPtr]::Zero
 $script:autoclickerGame=''
 $script:autoclickerDown=$false
 $script:autoclickerTimer=[Windows.Threading.DispatcherTimer]::new([Windows.Threading.DispatcherPriority]::Input)
 $script:autoclickerTimer.Interval=[TimeSpan]::FromMilliseconds(50)
 $script:autoclickerTimer.Add_Tick({ Invoke-AutoclickerPhase })
 $CaptureAutoclickerKey.Add_Click({ try { $null=Show-KeyCapture 'Autoclicker' } catch { Notify-Error $_ } })
 $RemoveAutoclickerKey.Add_Click({ try { Set-AutoclickerKey '' } catch { Notify-Error $_ } })
 Refresh-AutoclickerKey
}
function Test-AutoclickerKey([string]$key) {
 if (!$script:keyMap.ContainsKey($key) -or $script:keyMap[$key] -in @(1,119)) {
  throw 'Wähle eine andere Taste. Die linke Maustaste ist die Ausgabe, F8 ist für die Kalibrierung reserviert.'
 }
}
function Refresh-AutoclickerKey {
 $key=[string]$script:state.AutoclickerKey
 $code=[int]$script:keyMap[$key]
 $AutoclickerKeyLabel.Text=if ($code -and $code -notin @(1,119)) {
  Get-KeyDisplayName $key
 } else { 'Kein Hotkey zugewiesen' }
 $RemoveAutoclickerKey.IsEnabled=[bool]$key
}
function Set-AutoclickerKey([string]$key) {
 if ($key) { Test-AutoclickerKey $key }
 $previous=$script:state.AutoclickerKey
 Stop-Autoclicker
 $script:state.AutoclickerKey=$key
 try { Save-State } catch { $script:state.AutoclickerKey=$previous; throw }
 Refresh-AutoclickerKey
}
function Send-AutoclickerButton([bool]$down) {
 if ([MouseNative]::SendLeftButton($down)) {
  $script:autoclickerDown=$down
  return $true
 }
 $Status.Text='Windows hat den Autoclicker-Klick abgelehnt.'
 return $false
}
function Stop-Autoclicker {
 $script:autoclickerTimer.Stop()
 $script:autoclickerWindow=[IntPtr]::Zero
 $script:autoclickerGame=''
 $AutoclickerState.Text='Aus'
 if ($script:autoclickerDown) { $null=Send-AutoclickerButton $false }
}
function Test-AutoclickerTarget([IntPtr]$foreground) {
 return (!$script:measuring -and !$script:capturingHotkey -and !$script:changelogOpen -and
  !($ProfilesTab.IsSelected -and $CalibrationTab.IsSelected) -and
  $foreground -ne [IntPtr]::Zero -and $foreground -eq $script:autoclickerWindow -and
  $script:state.ActiveGameId -eq $script:autoclickerGame)
}
function Test-AutoclickerLeftAvailable {
 return (-not [MouseNative]::IsLeftButtonDown())
}
function Invoke-AutoclickerPhase([IntPtr]$foreground=([MouseNative]::GetForegroundWindow())) {
 $script:autoclickerTimer.Stop()
 if (!(Test-AutoclickerTarget $foreground) -or !(Test-GameProcessForeground)) {
  Stop-Autoclicker
  return
 }
 if ($script:autoclickerDown) {
  if (!(Send-AutoclickerButton $false)) { Stop-Autoclicker; return }
 } elseif ((Test-AutoclickerLeftAvailable) -and !(Send-AutoclickerButton $true)) {
  Stop-Autoclicker
  return
 }
 $script:autoclickerTimer.Start()
}
function Update-Autoclicker($pressed,[bool]$gameActive,[IntPtr]$foreground) {
 $code=[int]$script:keyMap[[string]$script:state.AutoclickerKey]
 $toggle=$code -and $code -notin @(1,119) -and $pressed[$code]
 if ($script:autoclickerWindow -ne [IntPtr]::Zero -or $script:autoclickerDown) {
  if ($toggle -or !$gameActive -or !(Test-AutoclickerTarget $foreground)) { Stop-Autoclicker }
  return
 }
 if (!$gameActive -or !$toggle) { return }
 $script:autoclickerWindow=$foreground
 $script:autoclickerGame=$script:state.ActiveGameId
 if (!(Test-AutoclickerTarget $foreground)) { Stop-Autoclicker; return }
 $AutoclickerState.Text='Ein'
 Invoke-AutoclickerPhase $foreground
}
