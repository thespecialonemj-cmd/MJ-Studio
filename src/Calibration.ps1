function New-Calibration([string]$name, [int]$dpi = 800) {
 return [pscustomobject]@{ Id=[guid]::NewGuid().ToString(); Name=$name; Dpi=$dpi; Horizontal=$null; Vertical=$null }
}

function Convert-LegacyCalibrations($state, $library) {
 foreach ($profile in $state.Profiles) {
  # Stable IDs make migration safe to retry if saving the profile file fails.
  $id = 'legacy-' + $profile.Id
  if ($profile.Calibration) {
   if (!@($library.Calibrations | Where-Object Id -eq $id).Count) {
    $calibration = New-Calibration ($profile.Name + ' (importiert)') $profile.Dpi
    $calibration.Id = $id
    $calibration.Horizontal = $profile.Calibration
    $library.Calibrations = @($library.Calibrations) + @($calibration)
   }
  } else { $id = '' }
  $profile | Add-Member -NotePropertyName CalibrationId -NotePropertyValue $id -Force
  $profile.PSObject.Properties.Remove('Dpi')
  $profile.PSObject.Properties.Remove('Calibration')
 }
 $state.Version = 2
}

function New-AxisMeasurement([long]$count, [int]$dpi) {
 $degrees=180.0
 $count = [Math]::Abs($count)
 if ($count -lt 100) { throw 'Zu wenig Mausbewegung gemessen. Bitte erneut messen.' }
 if ($dpi -lt 50 -or $dpi -gt 100000) { throw 'Ungueltige DPI.' }
 return [pscustomobject]@{ Counts=$count; Degrees=$degrees; CountsPerDegree=$count/$degrees; Cm180=$count/$dpi*2.54; Cm360=($count/$degrees*360.0)/$dpi*2.54; MeasuredAt=(Get-Date).ToString('o') }
}
