$script:overviewImages=@{}
function Get-OverviewImage([string]$relative) {
 if (!$relative) { return $null }
 $path=Join-Path (Split-Path $script:storage -Parent) $relative
 if (!(Test-Path -LiteralPath $path)) { return $null }
 if (!$script:overviewImages.ContainsKey($path)) {
  $image=[Windows.Media.Imaging.BitmapImage]::new()
  $image.BeginInit(); $image.CacheOption='OnLoad'; $image.UriSource=[Uri]::new([IO.Path]::GetFullPath($path)); $image.EndInit(); $image.Freeze()
  $script:overviewImages[$path]=$image
 }
 return $script:overviewImages[$path]
}
function Get-WeaponProfileImage($profile) {
 try { Get-OverviewImage ([string]$profile.WeaponImage) } catch { return $null }
}
function Get-AttachmentCatalog { return Get-GameAssetCatalog 'attachments' }
function Update-AttachmentActions {
 $index=$WeaponAttachmentList.SelectedIndex
 $AttachmentLeft.IsEnabled=$index -gt 0
 $AttachmentRight.IsEnabled=$index -ge 0 -and $index -lt $WeaponAttachmentList.Items.Count-1
 $RemoveWeaponAttachment.IsEnabled=$index -ge 0
}
function Resize-WeaponCard {
 if ($WeaponCard.ActualWidth -le 0) { return }
 $narrow=$WeaponCard.ActualWidth -lt 540
 $WeaponRackColumn.Width=[Windows.GridLength]::new($(if ($narrow) { 0 } else { 150 }))
 $WeaponRackGap.Width=[Windows.GridLength]::new($(if ($narrow) { 0 } else { 18 }))
 [Windows.Controls.Grid]::SetColumnSpan($WeaponRack,$(if ($narrow) { 3 } else { 1 }))
 [Windows.Controls.Grid]::SetRow($WeaponDetailPanel,$(if ($narrow) { 1 } else { 0 }))
 [Windows.Controls.Grid]::SetColumn($WeaponDetailPanel,$(if ($narrow) { 0 } else { 2 }))
 [Windows.Controls.Grid]::SetColumnSpan($WeaponDetailPanel,$(if ($narrow) { 3 } else { 1 }))
 $WeaponRack.BorderThickness=if ($narrow) { '0,0,0,1' } else { '0,0,1,0' }
 $WeaponRack.Padding=if ($narrow) { '0,0,0,7' } else { '0,0,12,0' }
 $WeaponDetailPanel.Margin=if ($narrow) { '0,12,0,0' } else { '0' }
}
$WeaponCard.Add_SizeChanged({Resize-WeaponCard})
function Refresh-WeaponOverview {
 $profile=Current-Profile
 $AddWeaponAttachment.IsEnabled=$null -ne $profile
 $WeaponCardGameName.Text=([string](Current-Game).Name).ToUpperInvariant()+' / WAFFENPROFIL'
 $WeaponOverviewImage.Source=$null
 $items=@()
 if ($profile) {
  $WeaponOverviewImage.Source=Get-WeaponProfileImage $profile
  $catalog=@(Get-AttachmentCatalog)
  foreach ($id in @($profile.Attachments)) {
   if (!$id) { continue }
   $item=@($catalog | Where-Object Id -eq $id)[0]
   if (!$item) { $item=[pscustomobject]@{ Id=$id; Name=([string]$id).Replace('-',' '); Image=$null } }
   $items+=[pscustomobject]@{Id=$item.Id;Name=$item.Name;Image=$item.Image;Position=('{0:00}' -f ($items.Count+1))}
  }
 }
 $WeaponAttachmentList.ItemsSource=$items
 $WeaponImagePlaceholder.Visibility=if ($WeaponOverviewImage.Source) { 'Collapsed' } else { 'Visible' }
 $AttachmentEmptyHint.Visibility=if ($items.Count) { 'Collapsed' } else { 'Visible' }
 $WeaponOverviewStatus.Text='Nur Darstellung · keine Rechenwirkung.'
 Update-AttachmentActions
}
function Save-WeaponOverview($profile,[object[]]$attachments,[string]$image) {
 if (!$profile) { throw 'Bitte zuerst eine Waffe auswählen.' }
 $oldAttachments=$profile.Attachments; $oldImage=$profile.WeaponImage
 $profile | Add-Member -NotePropertyName Attachments -NotePropertyValue @($attachments) -Force
 $profile | Add-Member -NotePropertyName WeaponImage -NotePropertyValue $image -Force
 try { Save-State } catch { $profile.Attachments=$oldAttachments; $profile.WeaponImage=$oldImage; throw }
 Refresh-WeaponOverview
}
function Add-OverviewAttachments([string[]]$ids) {
 $profile=Current-Profile
 $catalog=@(Get-AttachmentCatalog)
 foreach ($id in $ids) { if ($id -notin $catalog.Id) { throw 'Unbekanntes Attachment.' } }
 $existing=@($profile.Attachments | Where-Object { $_ })
 Save-WeaponOverview $profile @($existing+$ids) ([string]$profile.WeaponImage)
 $WeaponAttachmentList.SelectedIndex=$WeaponAttachmentList.Items.Count-1
}
function Move-OverviewAttachment([int]$direction) {
 $profile=Current-Profile; $index=$WeaponAttachmentList.SelectedIndex
 $ids=@($profile.Attachments | Where-Object { $_ }); $target=$index+$direction
 if ($index -lt 0 -or $target -lt 0 -or $target -ge $ids.Count) { return }
 $temp=$ids[$index]; $ids[$index]=$ids[$target]; $ids[$target]=$temp
 Save-WeaponOverview $profile $ids ([string]$profile.WeaponImage)
 $WeaponAttachmentList.SelectedIndex=$target
}
function Remove-OverviewAttachment {
 $profile=Current-Profile; $index=$WeaponAttachmentList.SelectedIndex
 if ($index -lt 0) { return }
 $ids=@($profile.Attachments | Where-Object { $_ })
 $remaining=@(for ($i=0;$i -lt $ids.Count;$i++) { if ($i -ne $index) { $ids[$i] } })
 Save-WeaponOverview $profile $remaining ([string]$profile.WeaponImage)
 $WeaponAttachmentList.SelectedIndex=[Math]::Min($index,$remaining.Count-1)
}
function New-AttachmentPicker([string]$kind='attachments') {
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Attachments auswählen" Width="720" Height="560" MinWidth="440" MinHeight="360" Background="#171D26" Foreground="#E7EDF7" WindowStartupLocation="CenterOwner">
 <Grid Margin="20"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
 <StackPanel><TextBlock Text="Attachments auswählen" FontSize="22" FontWeight="SemiBold"/><TextBlock Text="Mehrfachauswahl mit Strg · Reihenfolge anschließend mit ← und → ändern." Margin="0,8" TextWrapping="Wrap"/><TextBox x:Name="Search" ToolTip="Attachments nach Namen suchen" Padding="8" Margin="0,0,0,12"/></StackPanel>
 <ListBox x:Name="Choices" Grid.Row="1" SelectionMode="Extended" Background="#11161E" Foreground="White" BorderThickness="0" ScrollViewer.HorizontalScrollBarVisibility="Disabled"><ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel><ListBox.ItemTemplate><DataTemplate><StackPanel Width="130" Margin="8"><Image Source="{Binding Image}" Height="70" Stretch="Uniform"/><TextBlock Text="{Binding Name}" Foreground="#E7EDF7" TextWrapping="Wrap" TextAlignment="Center" Margin="0,8,0,0"/></StackPanel></DataTemplate></ListBox.ItemTemplate></ListBox>
 <DockPanel Grid.Row="2" Margin="0,12,0,0"><Button x:Name="Import" CommandParameter="Upload" Content="Eigenes Bild importieren …" Visibility="Collapsed" DockPanel.Dock="Left"/><TextBlock x:Name="Count" VerticalAlignment="Center"/><Button x:Name="Accept" CommandParameter="Add" Content="Hinzufügen" HorizontalAlignment="Right" IsEnabled="False"/></DockPanel>
 </Grid>
</Window>
'@
 if ($kind -eq 'weapons') {
  $markup=[xml]($markup.OuterXml.Replace('Attachments auswählen','Waffenbild auswählen').Replace('Mehrfachauswahl mit Strg · Reihenfolge anschließend mit ← und → ändern.','Bilder aus dem Ordner des aktiven Spielprofils.').Replace('SelectionMode="Extended"','SelectionMode="Single"'))
 }
 $picker=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 $picker.FontFamily=$window.FontFamily
 $picker.FontSize=$window.FontSize
 $picker.Resources.MergedDictionaries.Add($script:fluentTheme)
 $picker.Add_SourceInitialized({ [MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($this).Handle) })
 $picker.Icon=$window.Icon; $picker.Resources.Add([type][Windows.Controls.Button],$window.FindResource([type][Windows.Controls.Button]))
 $choices=$picker.FindName('Choices'); $search=$picker.FindName('Search'); $count=$picker.FindName('Count'); $accept=$picker.FindName('Accept')
 $catalog=@(Get-GameAssetCatalog $kind); $choices.ItemsSource=$catalog; $count.Text=$catalog.Count.ToString()+' Bilder'
 if ($kind -eq 'weapons') {
  $picker.FindName('Import').Visibility='Visible'; $accept.Content='Übernehmen'; $accept.CommandParameter='Save'
  $picker.FindName('Import').Add_Click({ $picker.Tag='__import__'; $picker.DialogResult=$true }.GetNewClosure())
 }
 $search.Add_TextChanged({ $query=$search.Text.Trim(); $choices.ItemsSource=@($catalog | Where-Object { $_.Name.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0 }); $count.Text=$choices.Items.Count.ToString()+' Bilder' }.GetNewClosure())
 $choices.Add_SelectionChanged({ $accept.IsEnabled=$choices.SelectedItems.Count -gt 0 }.GetNewClosure())
 $accept.Add_Click({ $picker.Tag=@($choices.SelectedItems | ForEach-Object Id); $picker.DialogResult=$true }.GetNewClosure())
 return $picker
}
$WeaponAttachmentList.Add_SelectionChanged({ Update-AttachmentActions })
$AddWeaponAttachment.Add_Click({ try {
 $picker=New-AttachmentPicker
 if ($window.IsVisible) { $picker.Owner=$window }
 if ($picker.ShowDialog()) { Add-OverviewAttachments $picker.Tag }
} catch { $WeaponOverviewStatus.Text=$_.Exception.Message } })
$AttachmentLeft.Add_Click({ try { Move-OverviewAttachment -1 } catch { $WeaponOverviewStatus.Text=$_.Exception.Message } })
$AttachmentRight.Add_Click({ try { Move-OverviewAttachment 1 } catch { $WeaponOverviewStatus.Text=$_.Exception.Message } })
$RemoveWeaponAttachment.Add_Click({ try { Remove-OverviewAttachment } catch { $WeaponOverviewStatus.Text=$_.Exception.Message } })
function Set-OverviewWeaponImage([string]$id) {
 $item=@(Get-GameAssetCatalog 'weapons' | Where-Object Id -eq $id)[0]
 if (!$item) { throw 'Das Waffenbild gehört nicht zum aktiven Spielprofil.' }
 $profile=Current-Profile
 Save-WeaponOverview $profile @($profile.Attachments | Where-Object { $_ }) $item.RelativePath
}
function Select-WeaponImageCandidate {
 $libraryPicker=New-AttachmentPicker 'weapons'
 if ($window.IsVisible) { $libraryPicker.Owner=$window }
 if (!$libraryPicker.ShowDialog()) { return }
 if ($libraryPicker.Tag -ne '__import__') {
  $item=@(Get-GameAssetCatalog 'weapons' | Where-Object Id -eq ([string]@($libraryPicker.Tag)[0]))[0]
  if (!$item) { throw 'Das Waffenbild gehört nicht zum aktiven Spielprofil.' }
  return [pscustomobject]@{RelativePath=$item.RelativePath; Bitmap=$null; Name=$item.Name}
 }
 $picker=[Microsoft.Win32.OpenFileDialog]::new(); $picker.Filter='Bilder|*.png;*.jpg;*.jpeg;*.bmp'
 if (!$picker.ShowDialog($window)) { return }
 $image=[Windows.Media.Imaging.BitmapImage]::new(); $image.BeginInit(); $image.CacheOption='OnLoad'; $image.DecodePixelWidth=1000; $image.UriSource=[Uri]::new($picker.FileName); $image.EndInit(); $image.Freeze()
 return [pscustomobject]@{RelativePath=''; Bitmap=$image; Name=[IO.Path]::GetFileName($picker.FileName)}
}
function Save-ImportedWeaponImage($bitmap) {
 $relative=(Initialize-GameFolders (Current-Game))+'/weapons/Eigenes Bild '+[guid]::NewGuid().ToString()+'.png'
 $path=Join-Path (Split-Path $script:storage -Parent) $relative
 $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
 $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
 try {
  $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew)
  try { $encoder.Save($stream) } finally { $stream.Dispose() }
 } catch {
  if ($stream) { [IO.File]::Delete($path) }
  throw
 }
 return $relative
}
