function Convert-ToGameState($state, $library) {
 if ($state.Version -eq 4) { return }
 $games=@()
 foreach ($group in @($state.Profiles | Group-Object CalibrationId)) {
  $calibration=@($library.Calibrations | Where-Object Id -eq $group.Name)[0]
  $name=if ($calibration) { $calibration.Name } else { 'Importierte Waffen' }
  $game=[pscustomobject]@{ Id=[guid]::NewGuid().ToString(); Name=$name; Icon=''; CalibrationId=$group.Name }
  if (!$calibration) { $c=New-Calibration $name; $library.Calibrations=@($library.Calibrations)+@($c); $game.CalibrationId=$c.Id }
  foreach ($p in $group.Group) { $p | Add-Member -NotePropertyName GameId -NotePropertyValue $game.Id -Force; $p.CalibrationId=$game.CalibrationId }
  $games+=@($game)
 }
 $state | Add-Member -NotePropertyName Games -NotePropertyValue $games -Force
 $active=@($state.Profiles | Where-Object Id -eq $state.ActiveId)[0]
 $state | Add-Member -NotePropertyName ActiveGameId -NotePropertyValue $(if ($active) { $active.GameId } else { $games[0].Id }) -Force
 $state.Version=4
}
function Get-GameFolderName([string]$name) {
 $folder=[regex]::Replace($name,'[<>:"/\\|?*\x00-\x1f]','_').Trim().TrimEnd('.')
 if (!$folder) { $folder='Spiel' }
 if ($folder -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])($|\.)' -or $folder -in @('icons','backups','attachments','weapons','weapon-images')) { $folder='_'+$folder }
 return $folder
}
function Initialize-GameFolders($game) {
 $dataRoot=[IO.Path]::GetFullPath((Split-Path $script:storage -Parent))
 $folder=Get-GameFolderName $game.Name
 if (@($script:state.Games | Where-Object { $_.Id -ne $game.Id -and $_.AssetFolder -eq $folder }).Count) { $folder+='-'+$game.Id.Substring(0,8) }
 $old=[string]$game.AssetFolder
 if ($old -and ($old -ne [IO.Path]::GetFileName($old) -or $old -in @('.','..','icons','backups','attachments','weapons','weapon-images'))) { throw 'Ungültiger Spielordner.' }
 $target=[IO.Path]::GetFullPath((Join-Path $dataRoot $folder))
 if (!$target.StartsWith($dataRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Ungültiger Spielordner.' }
 if ($old -and $old -ne $folder) {
  $source=[IO.Path]::GetFullPath((Join-Path $dataRoot $old))
  if (Test-Path -LiteralPath $source) {
   if (Test-Path -LiteralPath $target) { throw 'Der neue Spielordner existiert bereits. Bitte einen anderen Namen wählen.' }
   Move-Item -LiteralPath $source -Destination $target
  }
  foreach ($profile in $script:state.Profiles) {
   if (([string]$profile.WeaponImage).StartsWith($old+'/',[StringComparison]::OrdinalIgnoreCase)) { $profile.WeaponImage=$folder+([string]$profile.WeaponImage).Substring($old.Length) }
  }
  if(([string]$game.Icon).StartsWith($old+'/',[StringComparison]::OrdinalIgnoreCase)){$game.Icon=$folder+([string]$game.Icon).Substring($old.Length)}
 }
 [IO.Directory]::CreateDirectory($target) | Out-Null
 # Adopt the former global Wardogs attachment library without duplicating it.
 $legacy=Join-Path $dataRoot 'attachments'; $attachmentTarget=Join-Path $target 'attachments'
 if ($game.Name -eq 'Wardogs' -and (Test-Path -LiteralPath $legacy) -and !(Test-Path -LiteralPath $attachmentTarget)) { Move-Item -LiteralPath $legacy -Destination $attachmentTarget }
 foreach ($kind in @('attachments','weapons','icon')) { [IO.Directory]::CreateDirectory((Join-Path $target $kind)) | Out-Null }
 $game | Add-Member -NotePropertyName AssetFolder -NotePropertyValue $folder -Force
 return $folder
}
function Get-GameAssetCatalog([string]$kind) {
 if ($kind -notin @('attachments','weapons')) { throw 'Unbekannte Bildbibliothek.' }
 $game=Current-Game
 if (!$game) { return }
 $folder=Initialize-GameFolders $game
 $relative=$folder+'/'+$kind
 $path=Join-Path (Split-Path $script:storage -Parent) $relative
 $items=@(); $known=@()
 $manifest=Join-Path $path 'sources.json'
 if (Test-Path -LiteralPath $manifest) {
  $entries=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($entry in $entries) {
   if (!$entry.Slug -or $entry.Slug -ne [IO.Path]::GetFileName([string]$entry.Slug)) { continue }
   $imagePath=$relative+'/previews/'+$entry.Slug+'.png'
   $image=Get-OverviewImage $imagePath
   if (!$image) { continue }
   $name=if ($entry.Name) { $entry.Name } else { [Globalization.CultureInfo]::InvariantCulture.TextInfo.ToTitleCase($entry.Slug.Replace('-',' ')) }
   $items+=[pscustomobject]@{ Id=$entry.Slug; Name=$name; Image=$image; RelativePath=$imagePath }
   $known+=@($entry.Slug)
  }
 }
 foreach ($file in Get-ChildItem -LiteralPath $path -File | Where-Object { $_.Extension -in @('.png','.jpg','.jpeg','.bmp') -and $_.BaseName -notin $known } | Sort-Object Name) {
  try { $image=Get-OverviewImage ($relative+'/'+$file.Name) } catch { continue }
  $items+=[pscustomobject]@{ Id=$file.BaseName; Name=$file.BaseName; Image=$image; RelativePath=($relative+'/'+$file.Name) }
 }
 return $items
}
function Resolve-GameWeaponId($game,[object[]]$profiles,[string]$currentId) {
 if (!$profiles.Count) { return '' }
 if ($currentId -and $currentId -in $profiles.Id) { return $currentId }
 $remembered=[string]$game.LastActiveWeaponId
 if ($remembered -and $remembered -in $profiles.Id) { return $remembered }
 return [string]$profiles[0].Id
}
function Remove-GameData([string]$id) {
 $game=@($script:state.Games | Where-Object Id -eq $id)[0]
 if (!$game) { throw 'Das Spiel wurde nicht gefunden.' }
 if (@($script:state.Games).Count -le 1) { throw 'Mindestens ein Spiel muss erhalten bleiben.' }
 Commit-CurveTable
 Stop-Recoil; Stop-Measurement; Close-NewWeaponForm; $script:recoilLatched=$true
 $oldState=$script:state; $oldLibrary=$script:library
 $script:state=$oldState | ConvertTo-Json -Depth 20 | ConvertFrom-Json
 $script:library=$oldLibrary | ConvertTo-Json -Depth 20 | ConvertFrom-Json
 $script:state.Profiles=@($script:state.Profiles | Where-Object GameId -ne $id)
 $script:state.Games=@($script:state.Games | Where-Object Id -ne $id)
 if ($script:state.ActiveGameId -eq $id) { $script:state.ActiveGameId=$script:state.Games[0].Id }
 $remaining=@($script:state.Profiles | Where-Object GameId -eq $script:state.ActiveGameId)
 $script:state.ActiveId=Resolve-GameWeaponId (Current-Game) $remaining $script:state.ActiveId
 $usedCalibrations=@($script:state.Games.CalibrationId)+@($script:state.Profiles.CalibrationId)
 $script:library.Calibrations=@($script:library.Calibrations | Where-Object { $_.Id -in $usedCalibrations })
 try { Save-State } catch {
  $failure=$_; $script:state=$oldState; $script:library=$oldLibrary
  try { Save-State } catch { }
  throw $failure
 }
 Refresh-Games
 $dataRoot=[IO.Path]::GetFullPath((Split-Path $script:storage -Parent))
 $candidates=@()
 # Game icons form a reusable library and deliberately survive profile deletion.
 $weaponRoot=Join-Path $dataRoot 'weapon-images'
 $usedImages=@($script:state.Profiles | Where-Object WeaponImage | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $dataRoot $_.WeaponImage)) })
 if (Test-Path -LiteralPath $weaponRoot) {
  $candidates+=@(Get-ChildItem -LiteralPath $weaponRoot -File | Where-Object { $_.FullName -notin $usedImages } | ForEach-Object FullName)
 }
 $failures=@()
 foreach ($path in $candidates | Select-Object -Unique) {
  try {
   if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction Stop }
   if ($script:overviewImages) { $script:overviewImages.Remove($path) }
  } catch { $failures+=@([IO.Path]::GetFileName($path)) }
 }
 $Status.Text=if ($failures.Count) { 'Spiel gelöscht; Bilddateien konnten nicht entfernt werden: '+($failures -join ', ') } else { 'Spiel und zugehörige Daten gelöscht.' }
}
function Test-GameRecoilEnabled($game) {
 return [bool]($null -ne $game -and (!$game.PSObject.Properties['UseRecoil'] -or $game.UseRecoil))
}
function Set-GameRecoilEnabled($game,[bool]$enabled) {
 $game | Add-Member -NotePropertyName UseRecoil -NotePropertyValue $enabled -Force
}
function Set-GameSensitivityInfo($game,[string]$hip,[string]$ads) {
 $game | Add-Member -NotePropertyName HipSensitivityInfo -NotePropertyValue $hip.Trim() -Force
 $game | Add-Member -NotePropertyName AdsSensitivityInfo -NotePropertyValue $ads.Trim() -Force
}
function Set-GameFovInfo($game,[string]$hip,[string]$ads) {
 $game | Add-Member -NotePropertyName HipFovInfo -NotePropertyValue $hip.Trim() -Force
 $game | Add-Member -NotePropertyName AdsFovInfo -NotePropertyValue $ads.Trim() -Force
}
$script:keyDisplayNames=@{ 1='Maus links';2='Maus rechts';4='Maus Mitte';5='Maus 4';6='Maus 5';8='Rücktaste';9='Tab';13='Enter';16='Shift';17='Strg';18='Alt';19='Pause';20='Feststelltaste';27='Esc';32='Leertaste';33='Bild hoch';34='Bild runter';35='Ende';36='Pos1';37='Links';38='Oben';39='Rechts';40='Unten';44='Druck';45='Einfg';46='Entf';91='Windows links';92='Windows rechts';93='Menü';106='Num *';107='Num +';108='Num Trenner';109='Num -';110='Num Dezimal';111='Num /';144='Num';145='Rollen';160='Shift links';161='Shift rechts';162='Strg links';163='Strg rechts';164='Alt links';165='AltGr' }
function Get-KeyLabel([int]$code) {
 if ($script:keyDisplayNames.ContainsKey($code)) { return $script:keyDisplayNames[$code] }
 if ($code -ge 65 -and $code -le 90) { return [string][char]$code }
 if ($code -ge 48 -and $code -le 57) { return [string]($code-48) }
 if ($code -ge 96 -and $code -le 105) { return 'Num '+($code-96) }
 if ($code -ge 112 -and $code -le 135) { return 'F'+($code-111) }
 $key=[Windows.Input.KeyInterop]::KeyFromVirtualKey($code).ToString()
 if ($key -like 'Oem*') { return [RecoilStudio.KeyboardMapping]::OemKeyLabel($code) }
 if ($key -ne 'None') { return $key }
}
function Get-KeyDisplayName([string]$key) {
 if ($script:keyMap.ContainsKey($key)) { return Get-KeyLabel ([int]$script:keyMap[$key]) }
 return $key
}
function Get-InputLabels([int[]]$codes) {
 foreach ($code in @($codes | Sort-Object -Unique)) {
  # GetAsyncKeyState reports both generic modifiers and their left/right keys.
  if ($code -eq 16 -and (160 -in $codes -or 161 -in $codes)) { continue }
  if ($code -eq 17 -and (162 -in $codes -or 163 -in $codes)) { continue }
  if ($code -eq 18 -and (164 -in $codes -or 165 -in $codes)) { continue }
  Get-KeyLabel $code
 }
}
function Import-GameIcon([string]$path,$game=(Current-Game)) {
 if (!$path) { return '' }
 $bitmap=[Windows.Media.Imaging.BitmapImage]::new()
 $bitmap.CreateOptions=[Windows.Media.Imaging.BitmapCreateOptions]::IgnoreImageCache
 $bitmap.BeginInit(); $bitmap.CacheOption=[Windows.Media.Imaging.BitmapCacheOption]::OnLoad
 $bitmap.DecodePixelWidth=128; $bitmap.UriSource=[Uri]::new([IO.Path]::GetFullPath($path)); $bitmap.EndInit(); $bitmap.Freeze()
 if(!$game){throw 'Bitte zuerst ein Spiel anlegen.'}
 $folder=Initialize-GameFolders $game
 $relative=$folder+'/icon/icon.png'
 $destination=Join-Path (Split-Path $script:storage -Parent) $relative
 [IO.Directory]::CreateDirectory((Split-Path $destination -Parent)) | Out-Null
 $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
 $stream=[IO.MemoryStream]::new();try{$encoder.Save($stream);[RecoilStudio.GameProcess]::WriteIcon($destination,$stream.ToArray())}finally{$stream.Dispose()}
 return $relative
}
function Get-GameImage($game,[int]$pixelWidth=0,[string]$dataRoot=(Split-Path $script:storage -Parent)) {
 if (!$game.Icon) { return $null }
 $path=Join-Path $dataRoot $game.Icon
 if (!(Test-Path -LiteralPath $path)) { return $null }
 $image=[Windows.Media.Imaging.BitmapImage]::new(); $image.BeginInit(); $image.CreateOptions=[Windows.Media.Imaging.BitmapCreateOptions]::IgnoreImageCache; $image.CacheOption='OnLoad';if($pixelWidth -gt 0){$image.DecodePixelWidth=$pixelWidth}; $image.UriSource=[Uri]::new([IO.Path]::GetFullPath($path)); $image.EndInit(); $image.Freeze(); return $image
}
function New-GameListImage($game) {
 $image=[Windows.Controls.Image]::new();$image.Width=32;$image.Height=32;$image.Margin='0,0,10,0'
 $image.SnapsToDevicePixels=$true;$image.UseLayoutRounding=$true
 [Windows.Media.RenderOptions]::SetBitmapScalingMode($image,[Windows.Media.BitmapScalingMode]::HighQuality)
 $image.Tag=[pscustomobject]@{Game=$game;DataRoot=(Split-Path $script:storage -Parent);Reader=${function:Get-GameImage};Pixels=0}
 $update={param($sender,$eventArgs)
  $model=$sender.Tag
  $pixels=[int][math]::Ceiling(32*[Windows.Media.VisualTreeHelper]::GetDpi($sender).DpiScaleX)
  if($model.Pixels -ne $pixels){
   try{$source=& $model.Reader $model.Game $pixels $model.DataRoot;$sender.Source=$source;$model.Pixels=$pixels;$sender.ToolTip=$null}
   catch{$sender.ToolTip='Spiel-Icon konnte nicht geladen werden. Bitte das Icon neu übernehmen.'}
  }
 }
 & $update $image $null
 $image.Add_Loaded($update);$image.Add_DpiChanged($update)
 return $image
}
function Test-GameProcessForeground {
 return [RecoilStudio.GameProcess]::IsForeground([string](Current-Game).ProcessPath)
}
function Get-GameProcesses {
 $seen=@{}
 foreach($process in [Diagnostics.Process]::GetProcesses()){
  try{
   $path=[RecoilStudio.GameProcess]::ImagePath([uint32]$process.Id)
   if(!$path -or $process.Id -eq $PID -or $seen.ContainsKey($path)){continue}
   $seen[$path]=$true
   [pscustomobject]@{Path=$path;Label=([IO.Path]::GetFileName($path)+' · '+$path)}
  }catch{}finally{$process.Dispose()}
 }
}
function Import-ProcessIcon([string]$path,$game,[switch]$BytesOnly) {
 $bytes=Read-ProcessIconPng $path
 if($BytesOnly){return ,$bytes}
 $folder=Initialize-GameFolders $game;$relative=$folder+'/icon/icon.png'
 [RecoilStudio.GameProcess]::WriteIcon((Join-Path (Split-Path $script:storage -Parent) $relative),$bytes)
 return $relative
}
