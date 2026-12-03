. (Join-Path $PSScriptRoot 'GitHubUpdate.ps1')
$script:updateSourceRoot=$PSScriptRoot

function Connect-AutoUpdateChangelog([Windows.Window]$dialog) {
 $status=$dialog.FindName('ChangelogUpdateStatus')
 $binding=[Windows.Data.Binding]::new('Text')
 $binding.Source=$AutoUpdateStatus
 $null=$status.SetBinding([Windows.Controls.TextBlock]::TextProperty,$binding)
 $button=$dialog.FindName('OpenAutoUpdate')
 $script:changelogUpdateButton=$button
 $button.IsEnabled=!$script:autoUpdateWorker -and !$script:autoUpdateReady
 $button.Add_Click({ Show-AutoUpdateOptions ([Windows.Window]::GetWindow($this)) })
 $dialog.Add_Closed({ $script:changelogUpdateButton=$null })
}

function Set-ChangelogUpdateButtonEnabled([bool]$enabled) {
 if ($script:changelogUpdateButton) { $script:changelogUpdateButton.IsEnabled=$enabled }
}

function Remove-AutoUpdateWork {
 $work=$script:autoUpdateWork
 if ($work -and (Split-Path -Parent $work) -eq $script:autoUpdateStore -and
     (Split-Path -Leaf $work) -match '^update-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $work) -and
     !((Get-Item -LiteralPath $work -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
 }
 $script:autoUpdateWork=$null
}

function Stop-AutoUpdateCheck {
 $script:autoUpdatePoll.Stop()
 if ($script:autoUpdateWorker) {
  $script:autoUpdateWorker.Dispose()
  $script:autoUpdateWorker=$null
 }
 if (!$script:autoUpdateHandedOff) { Remove-AutoUpdateWork }
}

function Start-AutoUpdateCheck {
 if ($script:autoUpdateWorker -or $script:autoUpdateReady) { return }
 if ($script:autoUpdateFeed.Private -and !(Test-Path -LiteralPath $script:autoUpdateTokenPath -PathType Leaf)) {
  $AutoUpdateStatus.Text='Updates für privates GitHub einrichten'
  return
 }
 $version=(Get-ReleaseNotes).Version
 $script:autoUpdateWork=Join-Path $script:autoUpdateStore ('update-'+[guid]::NewGuid().ToString('N'))
 $script:autoUpdateWorker=[PowerShell]::Create()
 $background={
  param($scriptFile,$version,$tokenFile,$work)
  $ErrorActionPreference='Stop'
  . $scriptFile
  Get-GitHubUpdatePackage $version $tokenFile $work
 }
 try {
  $null=$script:autoUpdateWorker.AddScript($background.ToString()).AddArgument((Join-Path $script:updateSourceRoot 'GitHubUpdate.ps1')).
   AddArgument($version).AddArgument($script:autoUpdateTokenPath).AddArgument($script:autoUpdateWork)
  $script:autoUpdatePending=$script:autoUpdateWorker.BeginInvoke()
  $AutoUpdateStatus.Text='Suche auf GitHub nach Updates …'
  Set-ChangelogUpdateButtonEnabled $false
  $script:autoUpdatePoll.Start()
 } catch {
  Stop-AutoUpdateCheck
  Set-ChangelogUpdateButtonEnabled $true
  $AutoUpdateStatus.Text='Die Update-Prüfung konnte nicht gestartet werden.'
 }
}

function Confirm-AutoUpdateInstallation([string]$version) {
 $message="Game Manager $version ist verfügbar. Möchtest du das Update jetzt installieren?`n`nGame Manager wird dafür geschlossen und anschließend neu gestartet. Deine Daten bleiben erhalten."
 return [Windows.MessageBox]::Show($window,$message,'Game Manager – Update verfügbar','OKCancel','Information','Cancel') -eq 'OK'
}

function Complete-AutoUpdateCheck {
 if ($script:autoUpdateWorker) {
  if (!$script:autoUpdatePending.IsCompleted) { return }
  try {
   $items=$script:autoUpdateWorker.EndInvoke($script:autoUpdatePending)
   $script:autoUpdateReady=@($items)[0]
   if (!$script:autoUpdateReady) { $AutoUpdateStatus.Text='Game Manager ist aktuell.' }
  } catch {
   $errorText=$_.Exception.Message
   $AutoUpdateStatus.Text=if ($errorText -match '\b(?:401|403|404)\b') {
    'GitHub-Zugriff oder veröffentlichtes Release fehlt.'
   } else { 'Update-Prüfung fehlgeschlagen.' }
  } finally {
   $script:autoUpdateWorker.Dispose()
   $script:autoUpdateWorker=$null
  }
  if (!$script:autoUpdateReady) {
   Stop-AutoUpdateCheck
   Set-ChangelogUpdateButtonEnabled $true
   return
  }
  $AutoUpdateStatus.Text='Update '+$script:autoUpdateReady.Version+' bereit · Bestätigung erforderlich'
 }
 # Wait until the main window is active and no competing interaction is running.
 if (!$script:autoUpdateReady -or !$window.IsActive -or $script:measuring -or $script:capturingHotkey -or $script:changelogOpen) { return }
 # A modal message box runs its own dispatcher loop.
 $script:autoUpdatePoll.Stop()
 try {
  if (!(Confirm-AutoUpdateInstallation $script:autoUpdateReady.Version)) {
   $script:autoUpdateReady=$null
   Stop-AutoUpdateCheck
   Set-ChangelogUpdateButtonEnabled $true
   $AutoUpdateStatus.Text='Update-Installation abgebrochen.'
   return
  }
  Commit-CurveTable
  foreach ($name in @('GitHubUpdate.ps1','AutoUpdateHandoff.ps1')) {
   Copy-Item -LiteralPath (Join-Path $script:updateSourceRoot $name) -Destination $script:autoUpdateWork
  }
  $handoff=Join-Path $script:autoUpdateWork 'AutoUpdateHandoff.ps1'
  $hostExe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$handoff+'" -Installation "'+
   $script:autoUpdateInstallation+'" -ParentProcessId '+$PID+' -Version '+$script:autoUpdateReady.Version+' -Restart'
  Start-Process -FilePath $hostExe -ArgumentList $arguments -WorkingDirectory $script:autoUpdateStore -WindowStyle Hidden
  $script:autoUpdateHandedOff=$true
  $window.Close()
 } catch {
  $script:autoUpdateReady=$null
  Stop-AutoUpdateCheck
  Set-ChangelogUpdateButtonEnabled $true
  $AutoUpdateStatus.Text='Das Update konnte nicht gestartet werden.'
 }
}

function Show-AutoUpdateOptions([Windows.Window]$owner=$window) {
 if (!$script:autoUpdateFeed.Private) { Start-AutoUpdateCheck; return }
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Automatische Updates"
        Width="460" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
        Background="#171D26" Foreground="#E7EDF7">
 <StackPanel Margin="24">
  <TextBlock Text="Automatische Updates" FontSize="20" FontWeight="SemiBold"/>
  <TextBlock Margin="0,10,0,10" TextWrapping="Wrap" Foreground="#A4B4C9"
             Text="Für das private Repository wird ein GitHub-Token mit Lesezugriff auf Inhalte benötigt. Der Token wird für dieses Windows-Konto verschlüsselt gespeichert."/>
  <PasswordBox x:Name="Token" AutomationProperties.Name="GitHub-Lesetoken" Foreground="#E7EDF7"
               Background="#222A36" BorderBrush="#4B6686" Padding="8" Margin="0,0,0,10"/>
  <TextBlock x:Name="UpdateSetupStatus" TextWrapping="Wrap" Foreground="#F4C77D"/>
  <WrapPanel HorizontalAlignment="Right" Margin="0,10,0,0">
   <Button x:Name="RemoveUpdateToken" CommandParameter="Delete" Content="Zugang entfernen"/>
   <Button x:Name="SaveUpdateToken" CommandParameter="Save" Content="Speichern und prüfen" IsDefault="True"/>
  </WrapPanel>
 </StackPanel>
</Window>
'@
 $dialog=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $dialog.Owner=$owner
 $dialog.Icon=$window.Icon
 $dialog.FontFamily=$window.FontFamily
 $dialog.Resources.MergedDictionaries.Add($script:fluentTheme)
 $dialog.Add_SourceInitialized({ [MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle) })
 $dialog.FindName('RemoveUpdateToken').IsEnabled=Test-Path -LiteralPath $script:autoUpdateTokenPath -PathType Leaf
 $dialog.FindName('SaveUpdateToken').Add_Click({
  param($sender,$eventArgs)
  $editor=[Windows.Window]::GetWindow($sender)
  $token=$editor.FindName('Token').SecurePassword
  try {
   if ($token.Length) {
    [IO.Directory]::CreateDirectory($script:autoUpdateStore) | Out-Null
    [IO.File]::WriteAllText($script:autoUpdateTokenPath,($token | ConvertFrom-SecureString))
   } elseif (!(Test-Path -LiteralPath $script:autoUpdateTokenPath -PathType Leaf)) {
    $editor.FindName('UpdateSetupStatus').Text='Bitte einen GitHub-Lesetoken eingeben.'
    return
   }
   $editor.DialogResult=$true
  } catch { $editor.FindName('UpdateSetupStatus').Text='Der Zugang konnte nicht gespeichert werden.' }
  finally { $token.Dispose() }
 })
 $dialog.FindName('RemoveUpdateToken').Add_Click({
  param($sender,$eventArgs)
  $editor=[Windows.Window]::GetWindow($sender)
  try {
   Remove-Item -LiteralPath $script:autoUpdateTokenPath -Force -ErrorAction Stop
   $AutoUpdateStatus.Text='Updates für privates GitHub einrichten'
   $editor.DialogResult=$false
  } catch { $editor.FindName('UpdateSetupStatus').Text='Der Zugang konnte nicht entfernt werden.' }
 })
 if ($dialog.ShowDialog()) { Start-AutoUpdateCheck }
}

function Initialize-AutoUpdate {
 $script:autoUpdateInstallation=Split-Path -Parent $script:updateSourceRoot
 $script:autoUpdateStore=Get-GitHubUpdateStore $script:autoUpdateInstallation
 $script:autoUpdateTokenPath=Join-Path $script:autoUpdateStore 'access.dat'
 $script:autoUpdateFeed=Get-GitHubUpdateFeed
 $script:autoUpdatePoll=[Windows.Threading.DispatcherTimer]::new()
 $script:autoUpdatePoll.Interval=[TimeSpan]::FromMilliseconds(500)
 $script:autoUpdatePoll.Add_Tick({ Complete-AutoUpdateCheck })
 $window.Add_Closed({ Stop-AutoUpdateCheck })
 $window.Add_ContentRendered({
  if ($script:autoUpdateStartupChecked) { return }
  $script:autoUpdateStartupChecked=$true
  $result=Join-Path $script:autoUpdateStore 'result.txt'
  if (Test-Path -LiteralPath $result -PathType Leaf) {
   $AutoUpdateStatus.Text=Get-Content -LiteralPath $result -Raw -Encoding UTF8
   Remove-Item -LiteralPath $result -Force -ErrorAction SilentlyContinue
  } else { Start-AutoUpdateCheck }
 })
}
