param([string]$PreviewDirectory='')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$testRoot=Join-Path ([IO.Path]::GetTempPath()) ('GameManager.Crosshair-'+[guid]::NewGuid())
$assertions=0
function Assert($condition,[string]$message){if(!$condition){throw "FAILED: $message"};$script:assertions++}
function Assert-Throws([scriptblock]$action,[string]$message){$thrown=$false;try{& $action}catch{$thrown=$true};Assert $thrown $message}
try{
 [IO.Directory]::CreateDirectory((Join-Path $testRoot 'src'))|Out-Null
 Copy-Item -Path (Join-Path $repo 'src\*') -Destination (Join-Path $testRoot 'src')
 Copy-Item -LiteralPath (Join-Path $repo 'UpdateSchema.json') -Destination $testRoot
 $app=Get-Content (Join-Path $repo 'src\App.ps1') -Raw -Encoding UTF8
 $app.Replace('$null=$window.ShowDialog()','$script:timer.Stop()')|Set-Content (Join-Path $testRoot 'src\App.ps1') -Encoding UTF8
 . (Join-Path $testRoot 'src\App.ps1')
 Assert ($MainTabs.Items[3] -eq $CrosshairTab) 'crosshair has a separate main tab'
 Assert (!(Test-GameCrosshairEnabled (Current-Game)) -and $state.Crosshair.HideKey -eq 'MouseRight' -and $state.Crosshair.HideMode -eq 'Hold') 'first-run defaults disable crosshair per game and use right mouse with hold'
 Assert (!$window.FindName('CrosshairEnabled') -and !$state.Crosshair.PSObject.Properties['Enabled']) 'the design page has no global enable control or setting'
 Assert ($state.Crosshair.OffsetX -eq 0 -and $state.Crosshair.OffsetY -eq 0) 'default position is the exact monitor center'
 $invalid=Get-CrosshairSettings ([pscustomobject]@{Shape='bad';Size=500;Stroke=0;Color='white';HideKey='UnbekannteTaste';HideMode='bad';OffsetX='NaN';Enabled='true'})
 Assert ($invalid.Shape -eq 'Cross' -and $invalid.Size -eq 24 -and $invalid.Stroke -eq 2 -and $invalid.Color -eq '#60FF90' -and $invalid.HideKey -eq 'MouseRight' -and $invalid.HideMode -eq 'Hold' -and !$invalid.Enabled) 'invalid saved settings normalize without breaking startup'
 $display=[MJStudio.CrosshairNative]::DisplayForWindow([IntPtr]::Zero)
 Assert ($display.Width -gt 0 -and $display.Height -gt 0) 'physical monitor resolution can be queried'
 foreach($geometry in @(@(0,0,1920,1080,0,0),@(-2560,-180,2560,1440,-37,82),@(0,0,1919,1079,1,-1))){
  $b=[MJStudio.CrosshairNative]::Bounds($geometry[0],$geometry[1],$geometry[2],$geometry[3],$geometry[4],$geometry[5],24,2)
  Assert ($b[0]+[math]::Floor($b[2]/2) -eq $geometry[0]+[math]::Floor($geometry[2]/2)+$geometry[4] -and $b[1]+[math]::Floor($b[3]/2) -eq $geometry[1]+[math]::Floor($geometry[3]/2)+$geometry[5]) 'center and offsets work with negative monitor origins and odd resolutions'
 }
 foreach($shape in @('Cross','Dot','Circle','CircleDot')){
  foreach($size in @(4,24,80)){
   $bitmap=[MJStudio.CrosshairNative]::RenderBitmap($shape,$size,2,'#60FF90')
   try{
    Assert ($bitmap.GetPixel(0,0).A -eq 0) 'reticle corners remain transparent'
    $visible=0;$colorCorrect=$true
    for($x=0;$x -lt $bitmap.Width;$x++){for($y=0;$y -lt $bitmap.Height;$y++){$p=$bitmap.GetPixel($x,$y);if($p.A -gt 200){$visible++;if($p.G -lt 245 -or $p.R -gt 110){$colorCorrect=$false}}}}
    Assert $colorCorrect 'raster uses the selected color'
    Assert ($visible -gt 0) 'every shape produces a visible reticle at supported sizes'
   }finally{$bitmap.Dispose()}
  }
 }
 $handle=[MJStudio.CrosshairNative]::EnsureHandle()
 $style=[MJStudio.CrosshairNative]::ReadStyle($handle,-20)
 Assert (($style -band 0x080800A0) -eq 0x080800A0 -and ![MJStudio.CrosshairNative]::Visible) 'overlay is layered, click-through, no-activate, hidden and excluded from taskbar'
 Assert (![MJStudio.CrosshairNative]::ShowForGame([IntPtr]::Zero,'Cross',24,2,'#60FF90',0,0)) 'invalid foreground window cannot show an overlay'
 $script:crosshairHotkeyWasDown=$false;$script:crosshairToggledHidden=$false
 Assert (Update-CrosshairHotkey $true $true $true) 'hold hides on key down'
 Assert (!(Update-CrosshairHotkey $false $false $true)) 'hold shows again on release'
 $state.Crosshair.HideMode='Toggle'
 Assert (Update-CrosshairHotkey $true $true $true) 'first press hides in toggle mode'
 Assert (Update-CrosshairHotkey $true $false $true) 'holding does not toggle repeatedly'
 Assert (Update-CrosshairHotkey $false $false $true) 'release preserves the toggled state'
 Assert (!(Update-CrosshairHotkey $true $true $true)) 'second press shows again'
 $null=Update-CrosshairHotkey $false $false $true
 Assert (!(Update-CrosshairHotkey $true $true $false)) 'presses outside the game do not toggle'
 Assert (!(Update-CrosshairHotkey $true $false $true)) 'returning to game with held key does not toggle'
 $null=Update-CrosshairHotkey $false $false $true
 Assert (Update-CrosshairHotkey $false $true $true) 'quick press and release between timer ticks is recognized'
 $script:crosshairToggledHidden=$false;$script:crosshairHotkeyWasDown=$false
 [MouseNative]::TrackButton(2,$true);[MouseNative]::TrackButton(2,$true)
 $events=[MouseNative]::DrainInputEvents()
 Assert (@($events|Where-Object {$_ -eq 2}).Count -eq 1) 'native repeat filtering produces a single toggle event'
 [MouseNative]::TrackButton(2,$false);$null=[MouseNative]::DrainInputEvents()
 $CrosshairHideMode.SelectedIndex=1
 $creation=New-GameEditorWindow $null
 $creation.FindName('NameInput').Text='Crosshair fixture'
 Save-GameEditor $creation $null
 $creation.Close()
 $originalGame=Current-Game
 $editor=New-GameEditorWindow $originalGame
 Assert (!$editor.FindName('ShowCrosshairInput').IsChecked) 'game edit displays the saved disabled state'
 $editor.FindName('ShowCrosshairInput').IsChecked=$true
 Save-GameEditor $editor $originalGame;$editor.Close()
 Assert (Test-GameCrosshairEnabled $originalGame) 'game editor enables crosshair for the edited game'
 $CrosshairOffsetX.Text='-37';$CrosshairOffsetY.Text='82';$CrosshairColor.Text='#123abc';Save-CrosshairForm
 $disk=Get-Content $storage -Raw -Encoding UTF8|ConvertFrom-Json
 Assert ($disk.Games[0].ShowCrosshair -and $disk.Crosshair.OffsetX -eq -37 -and $disk.Crosshair.OffsetY -eq 82 -and $disk.Crosshair.Color -eq '#123ABC' -and $disk.Crosshair.HideMode -eq 'Toggle') 'design and hotkey persist globally while visibility belongs to the game'
 $CrosshairOffsetX.Text='invalid';Save-CrosshairForm
 Assert ($state.Crosshair.OffsetX -eq -37 -and $CrosshairSaveStatus.Text -like 'Nicht gespeichert*') 'invalid input shows an error and preserves saved position'
 $editor=New-GameEditorWindow $originalGame
 Assert ($editor.FindName('ShowCrosshairInput').IsChecked) 'game edit restores the enabled checkbox'
 $editor.FindName('ShowCrosshairInput').IsChecked=$false;Save-GameEditor $editor $originalGame;$editor.Close()
 Assert (!(Test-GameCrosshairEnabled $originalGame) -and !(Get-Content $storage -Raw -Encoding UTF8|ConvertFrom-Json).Games[0].ShowCrosshair) 'game visibility saves independently of invalid design input'
 $CrosshairOffsetX.Text='-37';Save-CrosshairForm
 Set-CrosshairHideKey 'Shift';Assert ($CrosshairHideKey.Text -eq 'Shift') 'modifier hotkeys have readable labels'
 Set-CrosshairHideKey 'F8'
 Assert ($script:state.Crosshair.HideKey -eq 'F8') 'F8 is available as a crosshair hotkey'
 Set-CrosshairHideKey 'MouseX1';Assert ($state.Crosshair.HideKey -eq 'MouseX1' -and $CrosshairHideKey.Text -eq 'Maus 4') 'extra mouse buttons are supported'
 $draft=[pscustomobject]@{Mode='Crosshair'};Test-CaptureCandidate $draft 'MouseMiddle'
 $draft=[pscustomobject]@{Mode='Crosshair';Stance='';Row=$null;Field='';Owner=$null;Key='';Armed=$true;Recording=$true;Timer=$null}
 $capture=New-KeyCaptureWindow $draft
 $capture.Add_Loaded({$this.Tag.Armed=$true;Set-CaptureCandidate $this 4})
 $null=$capture.ShowDialog()
 Assert ($draft.Key -eq 'MouseMiddle' -and $state.Crosshair.HideKey -eq 'MouseMiddle') 'capture accepts and persists a mouse button before closing'
 Set-CrosshairHideKey 'MouseX1'
 $save=(Get-Item Function:Save-State).ScriptBlock
 try{function Save-State {throw 'fixture write failure'};Assert-Throws {Set-CrosshairHideKey 'G'} 'save failure is propagated';Assert ($state.Crosshair.HideKey -eq 'MouseX1') 'save failure restores previous settings'}finally{Set-Item Function:Save-State $save}
 $CrosshairCenter.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 Assert ($state.Crosshair.OffsetX -eq 0 -and $state.Crosshair.OffsetY -eq 0) 'center action resets both coordinates and saves'
 $script:crosshairToggledHidden=$true;$script:crosshairGameId='other-game'
 Update-CrosshairOverlay $false ([IntPtr]::Zero) 1 @{}
 Assert (!$script:crosshairToggledHidden -and ![MJStudio.CrosshairNative]::Visible) 'game change clears transient toggle and hides overlay outside the game'
 Update-CrosshairOverlay $true ([IntPtr]::Zero) 2 @{}
 Assert (![MJStudio.CrosshairNative]::Visible -and $CrosshairLiveStatus.Text -eq 'Im Spielprofil deaktiviert') 'disabled game keeps overlay hidden even when foreground gate is true'
 $editor=New-GameEditorWindow $null
 Assert (!$editor.FindName('ShowCrosshairInput').IsChecked) 'new game starts with crosshair disabled'
 $editor.FindName('NameInput').Text='Crosshair fixture game';$editor.FindName('ShowCrosshairInput').IsChecked=$true;$editor.FindName('UseRecoilInput').IsChecked=$false
 Save-GameEditor $editor $null;$editor.Close()
 Assert ((Test-GameCrosshairEnabled (Current-Game)) -and !(Test-GameRecoilEnabled (Current-Game)) -and !(Test-GameCrosshairEnabled $originalGame)) 'new game stores its own flag independently of recoil and other games'
 Update-CrosshairOverlay $false ([IntPtr]::Zero) 3 @{}
 Assert ($CrosshairLiveStatus.Text -eq 'Spiel nicht im Vordergrund') 'enabled game still requires foreground process'
 Select-Game $originalGame.Id;Update-CrosshairOverlay $true ([IntPtr]::Zero) 4 @{}
 Assert ($CrosshairLiveStatus.Text -eq 'Im Spielprofil deaktiviert' -and ![MJStudio.CrosshairNative]::Visible) 'switching games applies the selected game visibility immediately'
 # A legacy global enable flag migrates only to the active game; explicit false survives.
 $state.Crosshair | Add-Member Enabled $true -Force
 $originalGame.PSObject.Properties.Remove('ShowCrosshair')
 Initialize-GameCrosshairSettings
 Assert ($originalGame.ShowCrosshair) 'legacy global enable migrates to active game'
 $originalGame.ShowCrosshair=$false;Initialize-GameCrosshairSettings
 Assert (!$originalGame.ShowCrosshair) 'explicit per-game disable is preserved during migration'
 $state.Crosshair=Get-CrosshairSettings $state.Crosshair;Save-State
 $CrosshairTab.IsSelected=$true
 foreach($width in @(1000,1440)){
  $window.Width=$width;$window.Height=1000
  $window.Content.Measure([Windows.Size]::new($width-40,960));$window.Content.Arrange([Windows.Rect]::new(0,0,$width-40,960));$window.Content.UpdateLayout();Refresh-CrosshairPreview;$window.Content.UpdateLayout()
  Assert ($CrosshairPreviewCanvas.ActualWidth -gt 300) 'preview remains visible at minimum window width'
  Assert ($CrosshairHideMode.ActualWidth -ge $CrosshairHideMode.DesiredSize.Width-1) 'both mode labels fit without overlapping the preview'
  if($PreviewDirectory){
   [IO.Directory]::CreateDirectory($PreviewDirectory)|Out-Null
   $root=$window.Content;$root.Background=$window.Background
   $image=[Windows.Media.Imaging.RenderTargetBitmap]::new($width-40,960,96,96,[Windows.Media.PixelFormats]::Pbgra32);$image.Render($root)
   $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
   $stream=[IO.File]::Create((Join-Path $PreviewDirectory "crosshair-$width.png"));try{$encoder.Save($stream)}finally{$stream.Dispose()}
   if($width -eq 1000){
    $CrosshairTab.Content.ScrollToBottom();$window.Content.UpdateLayout()
    $bottom=[Windows.Media.Imaging.RenderTargetBitmap]::new($width-40,960,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bottom.Render($root)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bottom))
    $stream=[IO.File]::Create((Join-Path $PreviewDirectory 'crosshair-hotkey.png'));try{$encoder.Save($stream)}finally{$stream.Dispose()}
    $CrosshairTab.Content.ScrollToTop();$window.Content.UpdateLayout()
   }
  }
 }
 Close-CrosshairOverlay;Assert ([MJStudio.CrosshairNative]::Handle -eq [IntPtr]::Zero) 'native overlay resources close cleanly'
 Write-Output "Crosshair: $assertions assertions passed."
}finally{
 if($window){$window.Close()}
 $target=[IO.Path]::GetFullPath($testRoot)
 if($target.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $target -Leaf) -like 'GameManager.Crosshair-*'){Remove-Item -LiteralPath $target -Recurse -Force}
}
