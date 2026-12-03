function Get-ReleaseNotes {
 $notes=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if ($notes.Version -notmatch '^\d+\.\d+\.\d+$' -or !$notes.Releases.Count -or $notes.Releases[0].Version -ne $notes.Version) { throw 'Versionsnummer und neuester Changelog-Eintrag stimmen nicht überein.' }
 return $notes
}
function New-ChangelogWindow {
 $notes=Get-ReleaseNotes
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Changelog" Width="660" Height="620" MinWidth="360" MinHeight="300" WindowStartupLocation="CenterOwner" Background="#10151E" Foreground="#E7EDF7">
 <Grid Margin="24">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <TextBlock Text="Changelog" FontSize="26" FontWeight="SemiBold"/>
  <TextBlock x:Name="CurrentVersion" Grid.Row="1" Foreground="#60CDFF" Margin="0,8,0,20"/>
  <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel x:Name="Releases"/></ScrollViewer>
  <StackPanel Grid.Row="3" Margin="0,18,0,0">
   <TextBlock x:Name="ChangelogUpdateStatus" Foreground="#A4B4C9" TextWrapping="Wrap" AutomationProperties.LiveSetting="Polite"/>
   <WrapPanel HorizontalAlignment="Right" Margin="0,6,0,0">
    <Button x:Name="OpenAutoUpdate" CommandParameter="Update" Content="Updates"/>
    <Button x:Name="CloseChangelog" CommandParameter="Cancel" Content="Schließen" IsCancel="True"/>
   </WrapPanel>
  </StackPanel>
 </Grid>
</Window>
'@
 $dialog=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 if ($window.IsVisible) { $dialog.Owner=$window }; $dialog.Icon=$window.Icon; $dialog.FontFamily=$window.FontFamily; $dialog.FontSize=$window.FontSize
 $dialog.Resources.MergedDictionaries.Add($script:fluentTheme)
 $dialog.Add_SourceInitialized({ [MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle) })
 $area=Get-WindowWorkArea
 $dialog.MinWidth=[math]::Min($dialog.MinWidth,$area.Width); $dialog.MinHeight=[math]::Min($dialog.MinHeight,$area.Height)
 $dialog.Width=[math]::Min($dialog.Width,$area.Width); $dialog.Height=[math]::Min($dialog.Height,$area.Height)
 $dialog.FindName('CurrentVersion').Text='Installierte Version: '+$notes.Version
 $list=$dialog.FindName('Releases')
 foreach ($release in $notes.Releases) {
  $panel=[Windows.Controls.StackPanel]::new(); $panel.Margin='0,0,0,20'
  $heading=[Windows.Controls.TextBlock]::new(); $heading.Text='Version '+$release.Version+' · '+([datetime]::ParseExact($release.Date,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)).ToString('dd.MM.yyyy')
  $heading.FontSize=18; $heading.FontWeight='SemiBold'; $heading.Margin='0,0,0,10'; $null=$panel.Children.Add($heading)
  foreach ($change in $release.Changes) {
   $text=[Windows.Controls.TextBlock]::new(); $text.Text='• '+$change; $text.TextWrapping='Wrap'; $text.Margin='0,0,8,8'; $text.Foreground='#A4B4C9'; $null=$panel.Children.Add($text)
  }
  $null=$list.Children.Add($panel)
 }
 $dialog.FindName('CloseChangelog').Add_Click({ [Windows.Window]::GetWindow($this).Close() })
 Connect-AutoUpdateChangelog $dialog
 return $dialog
}
function Show-Changelog {
 $dialog=New-ChangelogWindow
 Stop-Recoil; $script:recoilLatched=$true
 $script:changelogOpen=$true
 try { $null=$dialog.ShowDialog() } finally { $script:changelogOpen=$false }
}
