param([string]$Source='', [string]$Target='', [switch]$NoUI, [switch]$Check, [switch]$LibraryOnly)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'IconStorage.ps1')
. (Join-Path $PSScriptRoot 'StateStorage.ps1')

function Get-UpdatePath([string]$root,[string]$relative) {
 if ([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.?([\\/]|$)|:') { throw ('Ungültiger Paketpfad: '+$relative) }
 $base=[IO.Path]::GetFullPath($root).TrimEnd('\')
 $path=[IO.Path]::GetFullPath((Join-Path $base $relative))
 if (!$path.StartsWith($base+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Paketpfad verlässt den Zielordner.' }
 $parent=$path
 while ($parent -and $parent.Length -ge $base.Length) {
  if ((Test-Path -LiteralPath $parent) -and ((Get-Item -LiteralPath $parent -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('Verknüpfte Pfade werden nicht aktualisiert: '+$parent) }
  if ($parent -eq $base) { break }; $parent=Split-Path $parent -Parent
 }
 return $path
}
function Assert-UpdateTree([string]$path) {
 if (!(Test-Path -LiteralPath $path)) { return }
 if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw ('Verknüpfte Pfade sind nicht unterstützt: '+$path) }
 if (Test-Path -LiteralPath $path -PathType Container) {
  foreach ($child in Get-ChildItem -LiteralPath $path -Force) { Assert-UpdateTree $child.FullName }
 }
}
function Merge-UpdateDefaults($document,$spec) {
 $changed=$false
 if($spec.NormalizeMappingHold){
  . (Join-Path $PSScriptRoot 'MappingSettings.ps1')
  if(Initialize-MappingSettings $document){$changed=$true}
 }
 if ($spec.NormalizeRandomization) {
  . (Join-Path $PSScriptRoot 'Randomization.ps1')
  $before=$document.Randomization | ConvertTo-Json -Depth 10 -Compress
  Initialize-Randomization $document
  if (($document.Randomization | ConvertTo-Json -Depth 10 -Compress) -ne $before) { $changed=$true }
 }
 foreach ($name in $spec.RemoveProperties) {
  if ($document.PSObject.Properties[$name]) { $document.PSObject.Properties.Remove($name); $changed=$true }
 }
 foreach ($property in $spec.Defaults.PSObject.Properties) {
  $existing=$document.PSObject.Properties[$property.Name]
  if (!$existing) {
   $document | Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value
   $changed=$true
  } elseif ($existing.Value -is [pscustomobject] -and $property.Value -is [pscustomobject]) {
   if (Merge-UpdateDefaults $existing.Value ([pscustomobject]@{Defaults=$property.Value})) { $changed=$true }
  }
 }
 foreach ($collection in $spec.Collections.PSObject.Properties) {
  foreach ($item in $document.($collection.Name)) {
   if ($item -is [pscustomobject] -and (Merge-UpdateDefaults $item $collection.Value)) { $changed=$true }
  }
 }
 return $changed
}
function ConvertTo-UpdateBytes($value) {
 $encoding=[Text.UTF8Encoding]::new($true)
 return ,([byte[]]($encoding.GetPreamble()+$encoding.GetBytes(($value | ConvertTo-Json -Depth 60)+[Environment]::NewLine)))
}
function Assert-GameClosed([string]$target) {
 foreach ($process in @(Get-Process -Name GameManager,RecoilStudio -ErrorAction SilentlyContinue)) {
  try { $path=$process.Path } catch { throw 'Der laufende Game Manager konnte nicht geprüft werden. Bitte vor dem Update schließen.' }
  if (!$path -or $path -eq (Join-Path $target 'GameManager.exe') -or $path -eq (Join-Path $target 'RecoilStudio.exe')) { throw 'Bitte Game Manager im Zielordner schließen und das Update erneut starten.' }
 }
}
function Reset-LegacyRecoil($document,[string]$target) {
 if ($document.Version -eq 5) { return $false }
 if ($document.Version -notin @(1,2,3,4) -or $document.Profiles -isnot [array] -or
     ($document.Version -eq 4 -and $document.Games -isnot [array])) {
  throw 'Unbekanntes Profilformat. Recoildaten wurden nicht verändert.'
 }
 if ($document.Version -lt 4) {
  $libraryPath=Get-UpdatePath $target 'data\calibrations.json'
  $library=$null
  if (Test-Path -LiteralPath $libraryPath -PathType Leaf) {
   try { $library=Get-Content -LiteralPath $libraryPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
  }
  $games=@(foreach ($group in ($document.Profiles | Group-Object CalibrationId)) {
   $record=$library.Calibrations | Where-Object Id -eq $group.Name | Select-Object -First 1
   $name=if ($record.Name) { [string]$record.Name } else { 'Importierte Waffen' }
   $id=[guid]::NewGuid().ToString()
   foreach ($profile in $group.Group) { $profile | Add-Member -NotePropertyName GameId -NotePropertyValue $id -Force }
   [pscustomobject]@{Id=$id;Name=$name;Icon='';Mappings=@()}
  })
  $active=$document.Profiles | Where-Object Id -eq $document.ActiveId | Select-Object -First 1
  $document | Add-Member -NotePropertyName Games -NotePropertyValue $games -Force
  $document | Add-Member -NotePropertyName ActiveGameId -NotePropertyValue ([string]$(if ($active) {$active.GameId} elseif ($games.Count) {$games[0].Id})) -Force
 }
 foreach ($profile in $document.Profiles) {
  foreach ($property in @('Standing','Crouching','Scope2Standing','Scope2Crouching','SideStanding','SideCrouching')) {
   $profile | Add-Member -NotePropertyName $property -NotePropertyValue @() -Force
  }
  $profile.PSObject.Properties.Remove('Randomization')
 }
 $document.Version=5
 return $true
}

function Get-RecoilResetFiles([string]$target,[bool]$resetProfiles) {
 $data=Get-UpdatePath $target 'data'
 if (!(Test-Path -LiteralPath $data -PathType Container)) { return }
 foreach ($entry in Get-ChildItem -LiteralPath $data -File -Force) {
  if ($entry.Name -match '^calibrations\.json(?:\.bak|\.tmp|\.[a-f0-9]{32}\.tmp)?$' -or
      ($resetProfiles -and $entry.Name -match '^profiles\.json\.(?:(?:v1\.|before-table\.|before-games\.)?bak|tmp|[a-f0-9]{32}\.tmp)$')) {
   'data\'+$entry.Name
  }
 }
}

function Get-GameUpdatePlan([string]$source,[string]$target) {
 $source=[IO.Path]::GetFullPath($source).TrimEnd('\'); $target=[IO.Path]::GetFullPath($target).TrimEnd('\')
 if ($source -eq $target -or $source.StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase) -or $target.StartsWith($source+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Neue und alte Version müssen in getrennten Ordnern liegen, nicht ineinander.' }
 if (!(Test-Path -LiteralPath (Join-Path $target 'src\App.ps1')) -or (!(Test-Path -LiteralPath (Join-Path $target 'GameManager.exe')) -and !(Test-Path -LiteralPath (Join-Path $target 'RecoilStudio.exe')))) { throw 'Bitte den Ordner der vorhandenen Game-Manager-Version auswählen.' }
 Assert-GameClosed $target
 Assert-UpdateTree (Join-Path $target 'data')
 $manifest=Get-Content -LiteralPath (Get-UpdatePath $source 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 $files=[Collections.Generic.List[object]]::new(); $seen=@{}
 foreach ($entry in $manifest.Files) {
  $relative=([string]$entry.Path).Replace('/','\')
  if ($relative -notlike 'src\*' -and $relative -notin @('GameManager.exe','Updater.exe','Start.cmd','LIESMICH.txt','UpdateSchema.json')) { continue }
  $sourcePath=Get-UpdatePath $source $relative
  if ($seen.ContainsKey($relative)) { throw ('Doppelter Paketpfad: '+$relative) }; $seen[$relative]=$true
  if (!(Test-Path -LiteralPath $sourcePath -PathType Leaf) -or (Get-FileHash -LiteralPath $sourcePath).Hash -ne $entry.SHA256) { throw ('Beschädigte Update-Datei: '+$relative) }
  $files.Add([pscustomobject]@{ Relative=$relative; Source=$sourcePath; Bytes=$null; ExpectedHash=$entry.SHA256; Target=(Get-UpdatePath $target $relative) })
 }
 foreach ($required in @('GameManager.exe','Updater.exe','src\App.ps1','src\Update.ps1','UpdateSchema.json')) { if (!$seen.ContainsKey($required)) { throw ('Unvollständiges Update-Paket: '+$required) } }
 $schema=Get-Content -LiteralPath (Get-UpdatePath $source 'UpdateSchema.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if ($schema.FormatVersion -ne 1) { throw 'Unbekanntes Update-Schema.' }
 foreach ($relative in $schema.RetiredFiles) {
  $relative=([string]$relative).Replace('/','\')
  if ($relative -notlike 'src\*' -or $seen.ContainsKey($relative)) { throw 'Ungültige Liste entfernter Programmdateien.' }
  $path=Get-UpdatePath $target $relative
  if (Test-Path -LiteralPath $path -PathType Leaf) { $files.Add([pscustomobject]@{Relative=$relative;Target=$path;Delete=$true}) }
 }
 $retiredDirectories=@()
 foreach($relative in $schema.RetiredDirectories){
  $relative=([string]$relative).Replace('/','\')
  if($relative -ne 'data\icons'){throw 'Ungültiger entfernter Datenordner.'}
  $path=Get-UpdatePath $target $relative
  if(Test-Path -LiteralPath $path -PathType Container){Assert-UpdateTree $path;$retiredDirectories+=@($relative)}
 }
 $configs=0; $resetProfiles=$false
 foreach ($spec in $schema.Files) {
  $relative=([string]$spec.Path).Replace('/','\')
  if ($relative -notlike 'data\*.json' -or $seen.ContainsKey($relative)) { throw 'Ungültiger Konfigurationspfad im Update-Schema.' }
  $seen[$relative]=$true; $path=Get-UpdatePath $target $relative
  if (Test-Path -LiteralPath $path) {
   $document=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
   if ($document -isnot [pscustomobject]) { throw ('Konfigurationsdatei ist kein JSON-Objekt: '+$relative) }
  } elseif ($schema.ResetLegacyRecoil -and $relative -eq 'data\profiles.json') {
   $candidates=@(Get-StateRecoveryCandidates $path)
   if (!$candidates.Count) { continue }
   $document=$null
   foreach ($candidate in $candidates) {
    try {
     $recovery=Get-Content -LiteralPath $candidate.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
     if ($recovery.Version -in @(1,2,3,4,5) -and $recovery.Profiles -is [array] -and
         ($recovery.Version -lt 4 -or $recovery.Games -is [array])) {
      $document=$recovery
      break
     }
    } catch { }
   }
   if (!$document) { throw 'Die Profilkonfiguration fehlt und konnte aus keiner Sicherungsdatei gelesen werden.' }
  } elseif ($spec.CreateIfMissing) { $document=[pscustomobject]@{} } else { continue }
  if ($schema.ResetLegacyRecoil -and $relative -eq 'data\profiles.json') { $resetProfiles=Reset-LegacyRecoil $document $target }
  $changed=(Merge-UpdateDefaults $document $spec) -or ($resetProfiles -and $relative -eq 'data\profiles.json')
  if($relative -eq 'data\profiles.json' -and (Clear-LegacyGameIcons $document)){$changed=$true}
  if ($changed -or !(Test-Path -LiteralPath $path)) {
   $files.Add([pscustomobject]@{ Relative=$relative; Source=$null; Bytes=(ConvertTo-UpdateBytes $document); ExpectedHash=''; Target=$path }); $configs++
  }
 }
 $resetFiles=@(if ($schema.ResetLegacyRecoil) { Get-RecoilResetFiles $target $resetProfiles })
 foreach ($relative in $resetFiles) {
  $files.Add([pscustomobject]@{Relative=$relative;Target=(Get-UpdatePath $target $relative);Delete=$true})
 }
 return [pscustomobject]@{ Source=$source; Target=$target; Files=$files; Configurations=$configs;RetiredDirectories=$retiredDirectories; ResetRecoil=($resetProfiles -or $resetFiles.Count -gt 0) }
}
function Clear-OldUpdateBackups([string]$target,[string]$currentBackup) {
 $root=Get-UpdatePath $target 'UpdateBackups'
 $complete=$true
 foreach ($entry in Get-ChildItem -LiteralPath $root -Directory -Force) {
  if ($entry.FullName -eq $currentBackup -or $entry.Name -notmatch '^[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$') { continue }
  try {
   $path=Get-UpdatePath $target ('UpdateBackups\'+$entry.Name)
   Assert-UpdateTree $path
   Remove-Item -LiteralPath $path -Recurse -Force
  } catch { $complete=$false }
 }
 return $complete
}

function Invoke-GameUpdate([string]$source,[string]$target,[switch]$Check) {
 $plan=Get-GameUpdatePlan $source $target
 if ($Check) { return [pscustomobject]@{ Checked=$true; Files=$plan.Files.Count; Configurations=$plan.Configurations } }
 $target=$plan.Target
 $lock=[IO.File]::Open((Get-UpdatePath $target '.updater.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
 $stage=$null
 $backup=$null
 $applied=[Collections.Generic.List[object]]::new()
 try {
  $stage=Get-UpdatePath $target ('.update-stage-'+[guid]::NewGuid().ToString('N'))
  $backup=Get-UpdatePath $target ('UpdateBackups\'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
  # Re-read configuration after acquiring the installation lock.
  $plan=Get-GameUpdatePlan $source $target
  [IO.Directory]::CreateDirectory($stage) | Out-Null
  foreach ($file in $plan.Files) {
   if ($file.Delete) { continue }
   $path=Get-UpdatePath $stage $file.Relative; [IO.Directory]::CreateDirectory((Split-Path $path -Parent)) | Out-Null
   if ($file.Source) { [IO.File]::Copy($file.Source,$path); if ((Get-FileHash -LiteralPath $path).Hash -ne $file.ExpectedHash) { throw ('Update-Datei wurde während des Kopierens geändert: '+$file.Relative) } }
   else { [IO.File]::WriteAllBytes($path,$file.Bytes) }
  }
  $packageManifest=Get-Content -LiteralPath (Join-Path $source 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $installedManifest=[pscustomobject]@{ Version=$packageManifest.Version; BuiltAt=(Get-Date).ToString('o'); Files=@() }
  foreach ($file in $plan.Files | Where-Object { !$_.Delete -and $_.Relative -notlike 'data\*' }) { $installedManifest.Files+=@([pscustomobject]@{ Path=$file.Relative; SHA256=(Get-FileHash -LiteralPath (Get-UpdatePath $stage $file.Relative)).Hash }) }
  $data=Join-Path $target 'data'
  $dataPaths=@(if (Test-Path -LiteralPath $data) { Get-ChildItem -LiteralPath $data -File -Recurse -Force | ForEach-Object { $_.FullName.Substring($target.Length+1) } })
  $dataPaths+=@($plan.Files | Where-Object { $_.Relative -like 'data\*' } | ForEach-Object Relative)
  $deletedDataPaths=@{}
  foreach ($file in $plan.Files) { if ($file.Delete) { $deletedDataPaths[$file.Relative]=$true } }
  foreach ($relative in $dataPaths | Select-Object -Unique) {
   if(@($plan.RetiredDirectories | Where-Object {$relative.StartsWith($_+'\',[StringComparison]::OrdinalIgnoreCase)}).Count){continue}
   if ($deletedDataPaths.ContainsKey($relative)) { continue }
   $stagedPath=Get-UpdatePath $stage $relative
   $path=if (Test-Path -LiteralPath $stagedPath) { $stagedPath } else { Get-UpdatePath $target $relative }
   $installedManifest.Files+=@([pscustomobject]@{ Path=$relative; SHA256=(Get-FileHash -LiteralPath $path).Hash })
  }
  [IO.File]::WriteAllBytes((Join-Path $stage 'manifest.json'),(ConvertTo-UpdateBytes $installedManifest))
  $plan.Files.Add([pscustomobject]@{ Relative='manifest.json'; Target=(Join-Path $target 'manifest.json') })
  Assert-GameClosed $target
  [IO.Directory]::CreateDirectory($backup) | Out-Null
  if (Test-Path -LiteralPath $data) { Copy-Item -LiteralPath $data -Destination (Join-Path $backup 'data') -Recurse -Force }
  foreach ($file in $plan.Files) {
   $existed=Test-Path -LiteralPath $file.Target -PathType Leaf
   $old=Get-UpdatePath $backup ('original\'+$file.Relative)
   if ($existed) { [IO.Directory]::CreateDirectory((Split-Path $old -Parent)) | Out-Null; [IO.File]::Copy($file.Target,$old) }
   $file | Add-Member -NotePropertyName Existed -NotePropertyValue $existed
   $file | Add-Member -NotePropertyName Backup -NotePropertyValue $old
  }
  foreach ($file in $plan.Files) {
   if ($file.Delete) { [IO.File]::Delete($file.Target); $applied.Add($file); continue }
   $stagedPath=Get-UpdatePath $stage $file.Relative
   [IO.Directory]::CreateDirectory((Split-Path $file.Target -Parent)) | Out-Null
   if ($file.Existed) {
    $replaced=Get-UpdatePath $stage ('replaced\'+$file.Relative)
    [IO.Directory]::CreateDirectory((Split-Path $replaced -Parent)) | Out-Null
    [IO.File]::Replace($stagedPath,$file.Target,$replaced)
   } else { [IO.File]::Move($stagedPath,$file.Target) }
   $applied.Add($file)
  }
  foreach($relative in $plan.RetiredDirectories){
   $path=Get-UpdatePath $target $relative
   $retired=Get-UpdatePath $stage ('retired\'+$relative)
   [IO.Directory]::CreateDirectory((Split-Path $retired -Parent))|Out-Null
   [IO.Directory]::Move($path,$retired)
   $applied.Add([pscustomobject]@{Relative=$relative;Target=$path;Directory=$true;Backup=$retired})
  }
  # The installation is committed. A cleanup error must not trigger rollback.
  $keepBackup=if (!$plan.ResetRecoil) { $backup } else { '' }
  try { $backupsCleared=Clear-OldUpdateBackups $target $keepBackup } catch { $backupsCleared=$false }
  return [pscustomobject]@{ Backup=$keepBackup; Files=$plan.Files.Count; Configurations=$plan.Configurations; OldBackupsCleared=$backupsCleared }
 } catch {
  $failure=$_; $rollbackErrors=@()
  for ($i=$applied.Count-1;$i -ge 0;$i--) {
   $file=$applied[$i]
   try { if($file.Directory){[IO.Directory]::Move($file.Backup,$file.Target)}elseif ($file.Existed) { [IO.File]::Copy($file.Backup,$file.Target,$true) } else { [IO.File]::Delete($file.Target) } } catch { $rollbackErrors+=@($file.Relative) }
  }
  if ($rollbackErrors.Count) { throw ('Update fehlgeschlagen; Wiederherstellung für '+($rollbackErrors -join ', ')+' erforderlich. Sicherung: '+$backup+'. Ursache: '+$failure.Exception.Message) }
  throw ('Update abgebrochen; bereits ersetzte Dateien wurden wiederhergestellt. '+$failure.Exception.Message)
 } finally {
  try {
   if ($stage -and [IO.Path]::GetFullPath($stage).StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $stage -Leaf) -like '.update-stage-*' -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
  } finally { $lock.Dispose() }
 }
}
function New-UpdaterWindow([string]$source) {
 Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms
 [xml]$markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Game Manager · Update" Width="680" SizeToContent="Height" MinHeight="390" MaxHeight="650" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" Background="#10151E" Foreground="#E7EDF7" FontFamily="Segoe UI">
 <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="28"><TextBlock Text="Game Manager aktualisieren" FontSize="24" FontWeight="SemiBold"/><TextBlock Text="Den Ordner der vorhandenen Version auswählen. Die neue Version muss separat entpackt bleiben." Margin="0,12,0,18" Foreground="#A4B4C9"/><TextBlock Text="Vorhandene Installation"/><DockPanel><Button x:Name="Browse" CommandParameter="Browse" DockPanel.Dock="Right" Content="Auswählen …"/><TextBox x:Name="TargetFolder" IsReadOnly="True" Margin="0,4,10,4"/></DockPanel><TextBlock TextWrapping="Wrap" Text="Spiel- und Waffenprofile, Hotkeys und eigene Bilder bleiben erhalten. Beim Wechsel auf Counts/s werden die alten Recoilpunkte und Kalibrierungen gelöscht." Foreground="#A4B4C9" Margin="0,14,0,8"/><TextBlock x:Name="Result" TextWrapping="Wrap" Foreground="#60CDFF" Margin="0,8"/><Button x:Name="Apply" CommandParameter="Update" Content="Update installieren" HorizontalAlignment="Right" IsEnabled="False"/></StackPanel></ScrollViewer>
</Window>
'@
 $window=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($markup))
 [xml]$theme=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Fluent.xaml') -Raw -Encoding UTF8
 $window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($theme)))
 $box=$window.FindName('TargetFolder'); $apply=$window.FindName('Apply'); $result=$window.FindName('Result')
 $window.Tag=$source
 $window.FindName('Browse').Add_Click({
  param($sender,$eventArgs)
  $window=[Windows.Window]::GetWindow($sender); $box=$window.FindName('TargetFolder'); $apply=$window.FindName('Apply')
  $dialog=[Windows.Forms.FolderBrowserDialog]::new(); $dialog.Description='Ordner der bisherigen Game-Manager-Version auswählen'; $dialog.ShowNewFolderButton=$false
  try { if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) { $box.Text=$dialog.SelectedPath; $apply.IsEnabled=$true } } finally { $dialog.Dispose() }
 })
 $apply.Add_Click({
  param($sender,$eventArgs)
  $window=[Windows.Window]::GetWindow($sender); $apply=$window.FindName('Apply'); $result=$window.FindName('Result'); $box=$window.FindName('TargetFolder')
  $apply.IsEnabled=$false; $window.Cursor=[Windows.Input.Cursors]::Wait
  try {
   $update=Invoke-GameUpdate ([string]$window.Tag) $box.Text
   $result.Text='Update erfolgreich.'
   if ($update.Backup) { $result.Text+=' Sicherung unter UpdateBackups gespeichert.' }
   if (!$update.OldBackupsCleared) { $result.Text+=' Einige ältere Sicherungen konnten nicht gelöscht werden.' }
   $result.ToolTip=$update.Backup
  }
  catch { $result.Text=$_.Exception.Message; $apply.IsEnabled=$true }
  finally { $window.Cursor=[Windows.Input.Cursors]::Arrow }
 })
 return $window
}
if ($LibraryOnly) { return }
if (!$Source) { $Source=Split-Path $PSScriptRoot -Parent }
if ($NoUI) {
 if (!$Target) { throw '--target ist für ein Update ohne Oberfläche erforderlich.' }
 Invoke-GameUpdate $Source $Target -Check:$Check
} else { $window=New-UpdaterWindow $Source; if ($Target) { $window.FindName('TargetFolder').Text=$Target; $window.FindName('Apply').IsEnabled=$true }; $null=$window.ShowDialog() }
