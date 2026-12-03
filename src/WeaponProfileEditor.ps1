$script:weaponDraft=$null

function Close-NewWeaponForm {
 $script:weaponDraft=$null
 $NewWeaponForm.Visibility='Collapsed'
 $NewProfileName.Clear()
 $NewWeaponError.Visibility='Collapsed'
 if ($NewWeaponHost.Content) {
  $NewWeaponHost.Content=$null
  $WeaponManagement.Content=$NewWeaponForm
 }
 if ($NewWeaponTab.IsSelected) { $GameTabs.SelectedItem=$RecoilTab }
}

function Open-WeaponForm($profile,[switch]$FocusName) {
 Commit-CurveTable
 $image=[string]$profile.WeaponImage
 $script:weaponDraft=[pscustomobject]@{
  GameId=$script:state.ActiveGameId
  ProfileId=[string]$profile.Id
  Image=[pscustomobject]@{RelativePath=$image; Bitmap=$null; Name=[IO.Path]::GetFileNameWithoutExtension($image)}
 }
 $WeaponEditorTitle.Text=if ($profile) { 'Waffenprofil bearbeiten · '+$profile.Name } else { 'Waffe anlegen' }
 $NewProfileName.Text=[string]$profile.Name
 $DraftWeaponImageName.Text=if ($script:weaponDraft.Image.Name) { $script:weaponDraft.Image.Name } else { 'Kein Waffenbild ausgewählt' }
 $NewWeaponError.Visibility='Collapsed'
 $NewWeaponForm.Visibility='Visible'
 if (!$profile) {
  $WeaponManagement.Content=$null
  $NewWeaponHost.Content=$NewWeaponForm
  $GameTabs.SelectedItem=$NewWeaponTab
  $ProfileDetailsScroll.ScrollToTop()
 }
 if ($FocusName) { $null=$NewProfileName.Focus() }
}

function Show-WeaponDraftError($errorRecord) {
 $NewWeaponError.Text=$errorRecord.Exception.Message
 $NewWeaponError.Visibility='Visible'
}

function Save-WeaponProfileForm {
 $draft=$script:weaponDraft
 if (!$draft -or $draft.GameId -ne $script:state.ActiveGameId) { return }
 $name=$NewProfileName.Text.Trim()
 if (!$name) { throw 'Bitte einen Waffennamen eingeben.' }
 $oldProfiles=@($script:state.Profiles)
 if (@($oldProfiles | Where-Object { $_.GameId -eq $draft.GameId -and $_.Id -ne $draft.ProfileId -and $_.Name -eq $name }).Count) {
  throw 'Diese Waffe existiert bereits im Spiel.'
 }
 Commit-CurveTable
 $oldActive=$script:state.ActiveId
 $original=@($oldProfiles | Where-Object { $_.Id -eq $draft.ProfileId -and $_.GameId -eq $draft.GameId })[0]
 if ($draft.ProfileId -and !$original) { throw 'Das Waffenprofil ist nicht mehr vorhanden.' }
 $profile=if ($original) { $original | Select-Object * } else { New-Profile $name }
 $profile.Name=$name
 $profile.GameId=$draft.GameId
 if (!$original) { $profile.CalibrationId=(Current-Game).CalibrationId }
 $relative=if ($draft.Image.Bitmap) { Save-ImportedWeaponImage $draft.Image.Bitmap } else { $draft.Image.RelativePath }
 $profile | Add-Member -NotePropertyName WeaponImage -NotePropertyValue $relative -Force
 if ($original) {
  $script:state.Profiles=@(foreach ($item in $oldProfiles) { if ($item.Id -eq $original.Id) { $profile } else { $item } })
 } else {
  $script:state.Profiles=@($oldProfiles)+@($profile)
 }
 if (!$original) { $script:state.ActiveId=$profile.Id }
 try { Save-State } catch {
  $script:state.Profiles=$oldProfiles
  $script:state.ActiveId=$oldActive
  if ($draft.Image.Bitmap) { [IO.File]::Delete((Join-Path (Split-Path $script:storage -Parent) $relative)) }
  throw
 }
 Refresh-List
 $null=$ProfileList.Focus()
}

function Remove-WeaponProfile([string]$id) {
 $profile=@($script:state.Profiles | Where-Object { $_.Id -eq $id -and $_.GameId -eq $script:state.ActiveGameId })[0]
 if (!$profile) { return }
 Commit-CurveTable
 $oldProfiles=$script:state.Profiles
 $oldActive=$script:state.ActiveId
 $script:state.Profiles=@($oldProfiles | Where-Object Id -ne $id)
 if ($oldActive -eq $id) {
  $script:state.ActiveId=[string](@($script:state.Profiles | Where-Object GameId -eq $profile.GameId)[0].Id)
 }
 try { Save-State } catch { $script:state.Profiles=$oldProfiles; $script:state.ActiveId=$oldActive; throw }
 Refresh-List
 $null=$AddProfile.Focus()
}

$AddProfile.Add_Click({ try { Open-WeaponForm $null -FocusName } catch { Notify-Error $_ } })
$CancelProfile.Add_Click({ Close-NewWeaponForm; $null=$ProfileList.Focus() })
$DraftWeaponImage.Add_Click({ try {
 $image=Select-WeaponImageCandidate
 if ($image) { $script:weaponDraft.Image=$image; $DraftWeaponImageName.Text=$image.Name }
} catch { Show-WeaponDraftError $_ } })
$NewWeaponForm.Add_PreviewKeyDown({ param($sender,$eventArgs)
 if ($eventArgs.Key -eq [Windows.Input.Key]::Escape) { Close-NewWeaponForm; $eventArgs.Handled=$true }
 elseif ($eventArgs.Key -eq [Windows.Input.Key]::Enter -and $eventArgs.OriginalSource -is [Windows.Controls.TextBox]) {
  $CreateProfile.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)); $eventArgs.Handled=$true
 }
})
$CreateProfile.Add_Click({ try { Save-WeaponProfileForm } catch { Show-WeaponDraftError $_ } })
function Get-WeaponTileMenuProfile {
 $tile=$script:weaponTileMenuTarget
 if (!$tile -or [Windows.Controls.ItemsControl]::ItemsControlFromItemContainer($tile) -ne $ProfileList) { return }
 $id=$tile.Content.Id
 return @($script:state.Profiles | Where-Object { $_.Id -eq $id -and $_.GameId -eq $script:state.ActiveGameId })[0]
}
function Confirm-WeaponProfileDeletion($profile) {
 $message='Waffenprofil „'+$profile.Name+'“ dauerhaft löschen?'
 return [Windows.MessageBox]::Show($window,$message,'Waffe löschen','YesNo','Warning','No') -eq 'Yes'
}
$script:weaponTileMenu=$window.FindResource('WeaponTileMenu')
$script:weaponTileMenuTarget=$null
$script:weaponTileMenu.Add_Opened({ $script:weaponTileMenuTarget=$this.PlacementTarget })
($script:weaponTileMenu.Items | Where-Object Tag -eq 'Edit').Add_Click({ try {
 $profile=Get-WeaponTileMenuProfile
 $script:weaponTileMenu.IsOpen=$false
 if ($profile) { Open-WeaponForm $profile -FocusName }
} catch { Notify-Error $_ } })
($script:weaponTileMenu.Items | Where-Object Tag -eq 'Delete').Add_Click({ try {
 $profile=Get-WeaponTileMenuProfile
 $script:weaponTileMenu.IsOpen=$false
 if ($profile -and (Confirm-WeaponProfileDeletion $profile)) { Remove-WeaponProfile $profile.Id }
} catch { Notify-Error $_ } })