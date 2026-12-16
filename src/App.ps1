param([switch]$Check)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'Mapping.ps1')
. (Join-Path $PSScriptRoot 'AnalogMovement.ps1')
. (Join-Path $PSScriptRoot 'IconStorage.ps1')
. (Join-Path $PSScriptRoot 'ProcessIcon.ps1')

$nativeSource=@'
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public static class MouseNative {
 [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
 public static void UseDarkTitleBar(IntPtr window) { int enabled=1; if(DwmSetWindowAttribute(window,20,ref enabled,4)!=0) DwmSetWindowAttribute(window,19,ref enabled,4); }
 [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr LoadImage(IntPtr instance, string path, uint type, int width, int height, uint flags);
 [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
 [DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
 [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
 public static IntPtr SetTitleIcon(IntPtr window, string path) {
  IntPtr icon=LoadImage(IntPtr.Zero,path,1,GetSystemMetrics(49),GetSystemMetrics(50),16);
  if(icon==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  SendMessage(window,0x0080,IntPtr.Zero,icon);
  return icon;
 }
 [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [StructLayout(LayoutKind.Sequential)] public struct MouseInput {
  public int X, Y; public uint Data, Flags, Time; public UIntPtr ExtraInfo;
 }
 [StructLayout(LayoutKind.Sequential)] public struct Input { public uint Type; public MouseInput Mouse; }
 [DllImport("user32.dll", SetLastError=true)] static extern uint SendInput(uint count, Input[] inputs, int size);
 public static int[] CurrentInputs() { List<int> keys=new List<int>(); for(int i=1;i<255;i++) if((GetAsyncKeyState(i)&0x8000)!=0) keys.Add(i); return keys.ToArray(); }
 public static bool ButtonsHeld(bool syntheticLeft) {
  return (syntheticLeft ? IsButtonHeld(1) : GetAsyncKeyState(1)<0) && GetAsyncKeyState(2)<0;
 }
 public static bool IsLeftButtonDown() { return IsButtonHeld(1) || GetAsyncKeyState(1)<0; }
 public static bool SendLeftButton(bool down) {
  Input input=new Input(); input.Mouse.Flags=down?0x0002u:0x0004u;
  return SendInput(1,new Input[] { input },Marshal.SizeOf(typeof(Input)))==1;
 }
 public static bool MoveRelative(int x, int y) {
  Input input=new Input(); input.Mouse.X=x; input.Mouse.Y=y; input.Mouse.Flags=0x0001;
  return SendInput(1,new Input[] { input },Marshal.SizeOf(typeof(Input)))==1;
 }
 [StructLayout(LayoutKind.Sequential)] struct NativeRect { public int Left,Top,Right,Bottom; }
 [StructLayout(LayoutKind.Sequential)] struct MonitorInfo { public int Size; public NativeRect Monitor,Work; public uint Flags; }
 [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr window,uint flags);
 [DllImport("user32.dll",CharSet=CharSet.Auto)] static extern bool GetMonitorInfo(IntPtr monitor,ref MonitorInfo info);
 public static int[] WindowWorkArea(IntPtr window) {
  MonitorInfo info=new MonitorInfo(); info.Size=Marshal.SizeOf(typeof(MonitorInfo));
  if(!GetMonitorInfo(MonitorFromWindow(window,2),ref info)) throw new System.ComponentModel.Win32Exception();
  return new int[] { info.Work.Left,info.Work.Top,info.Work.Right-info.Work.Left,info.Work.Bottom-info.Work.Top };
 }
 [StructLayout(LayoutKind.Sequential)] struct NativePoint { public int X,Y; }
 [DllImport("user32.dll",EntryPoint="GetWindowLongW")] static extern int ReadWindowStyle(IntPtr handle,int index);
 [DllImport("user32.dll",EntryPoint="SetWindowLongW")] static extern int WriteWindowStyle(IntPtr handle,int index,int style);
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr handle,out NativeRect rect);
 [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr handle,ref NativePoint point);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr handle,out NativeRect rect);
 [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr handle,IntPtr order,int x,int y,int width,int height,uint flags);
 public static bool ConfigurePassiveOverlay(IntPtr handle) {
  const int extendedStyle=-20, clickThrough=0x20, toolWindow=0x80, noActivate=0x08000000;
  int flags=clickThrough|toolWindow|noActivate;
  WriteWindowStyle(handle,extendedStyle,ReadWindowStyle(handle,extendedStyle)|flags);
  return (ReadWindowStyle(handle,extendedStyle)&flags)==flags;
 }
 static int OverlayCoordinate(int start,int end,int size,double fraction) {
  int space=end-start-size, inset=Math.Min(18,space/2);
  return start+inset+(int)Math.Round((space-2*inset)*fraction);
 }
 public static bool PlacePassiveOverlay(IntPtr handle,IntPtr game,double horizontal,double vertical) {
  NativeRect frame, client;
  if(!GetWindowRect(handle,out frame) || !GetClientRect(game,out client))return false;
  NativePoint start=new NativePoint{X=client.Left,Y=client.Top}, end=new NativePoint{X=client.Right,Y=client.Bottom};
  if(!ClientToScreen(game,ref start) || !ClientToScreen(game,ref end))return false;
  MonitorInfo info=new MonitorInfo{Size=Marshal.SizeOf(typeof(MonitorInfo))};
  if(!GetMonitorInfo(MonitorFromWindow(game,2),ref info))return false;
  int left=Math.Max(start.X,info.Work.Left), top=Math.Max(start.Y,info.Work.Top);
  int right=Math.Min(end.X,info.Work.Right), bottom=Math.Min(end.Y,info.Work.Bottom);
  int width=frame.Right-frame.Left, height=frame.Bottom-frame.Top;
  if(width<=0 || height<=0 || right-left<width || bottom-top<height)return false;
  int x=OverlayCoordinate(left,right,width,horizontal), y=OverlayCoordinate(top,bottom,height,vertical);
  if(frame.Left==x && frame.Top==y)return true;
  const uint noSize=0x0001, noZOrder=0x0004, noActivate=0x0010;
  return SetWindowPos(handle,IntPtr.Zero,x,y,0,0,noSize|noZOrder|noActivate);
 }
 delegate IntPtr KeyboardProc(int code, IntPtr message, IntPtr data);
 static KeyboardProc callback = OnKey;
 static IntPtr hook;
 static HashSet<int> held = new HashSet<int>();
 static HashSet<int> shiftSides = new HashSet<int>();
 public const int RightButtonReleased = -2;
 static Queue<int> inputEvents = new Queue<int>();
 public const int ShiftPressedWhileAiming = -16;
 static KeyboardProc mouseCallback=OnMouse;
 static IntPtr mouseHook;
 [DllImport("user32.dll", SetLastError=true)] static extern IntPtr SetWindowsHookEx(int type, KeyboardProc proc, IntPtr module, uint thread);
 [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr value);
 [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr value, int code, IntPtr message, IntPtr data);
 [DllImport("kernel32.dll", CharSet=CharSet.Auto)] static extern IntPtr GetModuleHandle(string name);
 public static bool StartKeys() {
  if(GetAsyncKeyState(2)<0)held.Add(2);
  hook=SetWindowsHookEx(13,callback,GetModuleHandle(null),0);mouseHook=SetWindowsHookEx(14,mouseCallback,GetModuleHandle(null),0);
  if(hook==IntPtr.Zero || mouseHook==IntPtr.Zero) {StopKeys();return false;}return true;
 }
 public static void StopKeys() { RecoilStudio.KeyboardMapping.Stop(); if(hook!=IntPtr.Zero) UnhookWindowsHookEx(hook);if(mouseHook!=IntPtr.Zero)UnhookWindowsHookEx(mouseHook);hook=IntPtr.Zero;mouseHook=IntPtr.Zero;held.Clear();shiftSides.Clear();inputEvents.Clear(); }
 public static int[] DrainInputEvents() { int[] values=inputEvents.ToArray(); inputEvents.Clear(); return values; }
 public static bool IsButtonHeld(int key) { return held.Contains(key); }
 public static int MouseButton(int message,int data,out bool down) {
  down=message==513 || message==516 || message==519 || message==523;
  if(message==513 || message==514)return 1;
  if(message==516 || message==517)return 2;
  if(message==519 || message==520)return 4;
  if(message==523 || message==524){int button=(data>>16)&65535;return button==1?5:button==2?6:0;}
  return 0;
 }
 public static void TrackButton(int key,bool down) {
  TrackButton(key,down,true);
 }
 public static void TrackButton(int key,bool down,bool recordPress) {
  if(down && held.Add(key) && recordPress) {
   if(key==16 && held.Contains(2))inputEvents.Enqueue(ShiftPressedWhileAiming);
   else inputEvents.Enqueue(key);
  }
  if(!down && held.Remove(key) && key==2 && recordPress)inputEvents.Enqueue(RightButtonReleased);
 }
 public static void TrackKeyboardKey(int key,bool down) {
  TrackKeyboardKey(key,down,true);
 }
 public static void TrackKeyboardKey(int key,bool down,bool recordPress) {
  if(key==160 || key==161){
   if(down){if(shiftSides.Add(key) && shiftSides.Count==1)TrackButton(16,true,recordPress);}
   else{shiftSides.Remove(key);if(shiftSides.Count==0)TrackButton(16,false,recordPress);}
   return;
  }
  if(key==162 || key==163)key=17;
  if(key==164 || key==165)key=18;
  TrackButton(key,down,recordPress);
 }
 static IntPtr OnMouse(int code,IntPtr message,IntPtr data) {
  if(code>=0 && (Marshal.ReadInt32(data,12)&1)==0) {
   bool down;int key=MouseButton(message.ToInt32(),Marshal.ReadInt32(data,8),out down);
   if(key!=0) {
    bool replaced=RecoilStudio.KeyboardMapping.HandleButton(key,down,false);
    TrackButton(key,down,RecoilStudio.KeyboardMapping.IsGameForeground());if(replaced)return new IntPtr(1);
   }
  }
  return CallNextHookEx(mouseHook,code,message,data);
 }
 static IntPtr OnKey(int code, IntPtr message, IntPtr data) {
  if(code>=0) {
   int key=Marshal.ReadInt32(data); int msg=message.ToInt32(); int flags=Marshal.ReadInt32(data,8);
   if((flags&16)!=0) return CallNextHookEx(hook,code,message,data);
   bool replaced=RecoilStudio.KeyboardMapping.Handle(key,msg,flags);
   if(msg==256 || msg==260)TrackKeyboardKey(key,true,RecoilStudio.KeyboardMapping.IsGameForeground());
   if(msg==257 || msg==261)TrackKeyboardKey(key,false,RecoilStudio.KeyboardMapping.IsGameForeground());
   if(replaced) return new IntPtr(1);
  }
  return CallNextHookEx(hook,code,message,data);
 }
}
'@
Add-Type -TypeDefinition ($nativeSource + $script:mappingNativeSource + $script:analogNativeSource) -ReferencedAssemblies @('System.dll','System.Core.dll',[Windows.Interop.HwndSource].Assembly.Location,[Windows.Threading.Dispatcher].Assembly.Location)
$script:storage = Join-Path (Split-Path $PSScriptRoot -Parent) 'data\profiles.json'
. (Join-Path $PSScriptRoot 'StateStorage.ps1')
. (Join-Path $PSScriptRoot 'Equalizer.ps1')
. (Join-Path $PSScriptRoot 'Recoil.ps1')
. (Join-Path $PSScriptRoot 'CurveEditor.ps1')
. (Join-Path $PSScriptRoot 'Games.ps1')
. (Join-Path $PSScriptRoot 'Randomization.ps1')
. (Join-Path $PSScriptRoot 'StateCleanup.ps1')

$script:refreshingProfiles=$false
$script:refreshingGames=$false
$script:recoilRun=$null
$script:lastRecoilOutput=$null
$script:recoilLatched=$false
$script:stance = 'Standing'
$script:previous = @{}
$script:loadingCurve=$false
$script:curveInputInvalid=$false
$script:curveRows = [Collections.ObjectModel.ObservableCollection[object]]::new()
$script:keyMap = @{ Space=32; Shift=16; Ctrl=17; Alt=18; Tab=9; Enter=13; Escape=27; Left=37; Up=38; Right=39; Down=40; Home=36; End=35; Insert=45; Delete=46; PageUp=33; PageDown=34 }
foreach ($i in 65..90) { $script:keyMap[[string][char]$i] = $i }
foreach ($i in 0..9) { $script:keyMap["D$i"] = 48+$i }
foreach ($i in 1..12) { $script:keyMap["F$i"] = 111+$i }
. (Join-Path $PSScriptRoot 'KeyCapture.ps1')
. (Join-Path $PSScriptRoot 'Scope.ps1')
Initialize-CaptureKeys
$script:stanceKeyAliases=New-StanceKeyAliases
. (Join-Path $PSScriptRoot 'Autoclicker.ps1')
. (Join-Path $PSScriptRoot 'GlobalToggleHotkeys.ps1')
function New-Profile([string]$name) {
 return [pscustomobject]@{ Id=[guid]::NewGuid().ToString(); Name=$name; GameId=''; Standing=@(); Crouching=@() }
}
function Save-State {
 $game=Current-Game
 $weaponId=[string]$script:state.ActiveId
 $remember=$game -and (!$weaponId -or (Current-Profile).GameId -eq $game.Id)
 $entry=if ($remember) { $game.PSObject.Properties['LastActiveWeaponId'] }
 $previous=$entry.Value
 $changed=$remember -and (!$entry -or $previous -ne $weaponId)
 if ($changed) { $game | Add-Member -NotePropertyName LastActiveWeaponId -NotePropertyValue $weaponId -Force }
 try {
  $profilesJson=$script:state | ConvertTo-Json -Depth 12
  [RecoilStudio.StateFiles]::WriteJson($script:storage,$profilesJson)
 } catch {
  if ($changed) {
   if ($entry) { $game.LastActiveWeaponId=$previous }
   else { $game.PSObject.Properties.Remove('LastActiveWeaponId') }
  }
  throw
 }
 $Status.Text = 'Gespeichert · ' + (Get-Date -Format 'HH:mm:ss')
}
function Read-Keys([string]$value,[switch]$DisplayNames) {
 $keys = @($value.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
 if (!$keys.Count) { throw 'Bitte mindestens eine Taste pro Haltung angeben.' }
 $resolved=foreach ($token in $keys) {
  $key=if ($DisplayNames) { Resolve-StanceKeyName $token } else { $token }
  if (!$key -or !$script:keyMap.ContainsKey($key)) { throw "Unbekannte Taste: $token" }
  $key
 }
 return $resolved | Select-Object -Unique
}
function Notify-Error($errorRecord) {
 $cause=$errorRecord.Exception.GetBaseException()
 $title=if($cause -is [IO.IOException] -or $cause -is [UnauthorizedAccessException]){'Dateizugriff fehlgeschlagen'}else{'Eingabe pruefen'}
 [System.Windows.MessageBox]::Show([string]$cause.Message,$title) | Out-Null
}
$script:state = [pscustomobject]@{
 Version=5; StandingKeys=@('Space','D1','Shift'); CrouchingKeys=@('Ctrl','C')
 Games=@(); Profiles=@(); ActiveGameId=''; ActiveId=''
}
try {
 Restore-MissingStateFile $script:storage
} catch { [System.Windows.MessageBox]::Show("Konfigurationsdateien konnten nicht wiederhergestellt werden. Details: $($_.Exception.Message)", 'Start abgebrochen') | Out-Null; exit 1 }
if (Test-Path -LiteralPath $script:storage) {
 try {
  $loaded = [RecoilStudio.StateFiles]::ReadText($script:storage) | ConvertFrom-Json
  if ($loaded.Version -in @(1,2,3,4)) { throw 'Bitte diese Installation mit Updater.exe aktualisieren, um die Profile auf Counts/s umzustellen.' }
  if ($loaded.Version -ne 5 -or $loaded.Games -isnot [array] -or $loaded.Profiles -isnot [array]) { throw 'Unbekanntes Profilformat.' }
  $null = Read-Keys ($loaded.StandingKeys -join ',')
  $null = Read-Keys ($loaded.CrouchingKeys -join ',')
  foreach ($key in $loaded.StandingKeys) { if ($loaded.CrouchingKeys -contains $key) { throw 'Doppelte Haltungstaste.' } }
  $script:state = $loaded
 } catch { [System.Windows.MessageBox]::Show("Profildatei konnte nicht geladen werden. Sie wird nicht ueberschrieben. Details: $($_.Exception.Message)", 'Start abgebrochen') | Out-Null; exit 1 }
}
$null=Clear-LegacyGameIcons $script:state
foreach ($game in $script:state.Games) { $null=Initialize-GameFolders $game }
foreach ($game in $script:state.Games) {
 $null=Initialize-MappingSettings $game
 if (!$game.PSObject.Properties['Mappings']) { $game | Add-Member -NotePropertyName Mappings -NotePropertyValue @() }
 Set-GameSensitivityInfo $game ([string]$game.HipSensitivityInfo) ([string]$game.AdsSensitivityInfo)
 Set-GameFovInfo $game ([string]$game.HipFovInfo) ([string]$game.AdsFovInfo)
 if (!$game.PSObject.Properties['UseRecoil']) { Set-GameRecoilEnabled $game $true }
 if (!$game.PSObject.Properties['ProcessPath']) { $game | Add-Member ProcessPath '' }
}
Initialize-RecoilSettings $script:state
[xml]$xml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'MainWindow.xaml') -Raw -Encoding UTF8
$reader = New-Object System.Xml.XmlNodeReader $xml
$window = [Windows.Markup.XamlReader]::Load($reader)
[xml]$themeXml=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Fluent.xaml') -Raw -Encoding UTF8
$script:fluentTheme=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($themeXml))
$window.Resources.MergedDictionaries.Add($script:fluentTheme)
$window.Add_SourceInitialized({ [MouseNative]::UseDarkTitleBar([Windows.Interop.WindowInteropHelper]::new($window).Handle) })
$iconStream = [IO.File]::OpenRead((Join-Path $PSScriptRoot 'App.ico'))
try {
 $window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create($iconStream, [Windows.Media.Imaging.BitmapCreateOptions]::None, [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
 $window.Icon.Freeze()
} finally { $iconStream.Dispose() }
$manager=[System.Xml.XmlNamespaceManager]::new($xml.NameTable)
$manager.AddNamespace('x','http://schemas.microsoft.com/winfx/2006/xaml')
foreach ($node in $xml.SelectNodes('//*[@x:Name]', $manager)) { $name=$node.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml'); Set-Variable -Name $name -Value $window.FindName($name) }
$logoStream = [IO.File]::OpenRead((Join-Path $PSScriptRoot 'BrandLogo.png'))
try {
 $BrandLogo.Source = [Windows.Media.Imaging.BitmapFrame]::Create($logoStream, [Windows.Media.Imaging.BitmapCreateOptions]::None, [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
 $BrandLogo.Source.Freeze()
} finally { $logoStream.Dispose() }
function Current-Profile { return @($script:state.Profiles | Where-Object Id -eq $script:state.ActiveId)[0] }
function Current-Game { return @($script:state.Games | Where-Object Id -eq $script:state.ActiveGameId)[0] }
function Stop-Recoil([string]$message = 'Gestoppt · Maustaste loslassen',[double]$now=-1) {
 $run=$script:recoilRun
 if ($run) {
  if ($script:state.RecoilOverlayEnabled -and $run.Point -ge 1) {
   $elapsed=$null
   if ($script:state.RecoilOverlayTimerEnabled) {
    if ($now -lt 0) { $now=[Diagnostics.Stopwatch]::GetTimestamp()*1000.0/[Diagnostics.Stopwatch]::Frequency }
    $elapsed=[Math]::Max(0.0,$now-$run.Start)
   }
   $script:lastRecoilOutput=[pscustomobject]@{
    Point=$run.Point; Speed=$run.Speed; ElapsedMs=$elapsed
   }
  }
  $RecoilStatus.Text=$message
 }
 $script:recoilRun=$null
}
function Send-RecoilMovement([int]$x, [int]$y) {
 if (![MouseNative]::MoveRelative($x,$y)) { throw 'Windows hat die Mausausgabe abgelehnt.' }
}
function Test-RecoilOutputAllowed {
 return [bool]($RecoilEnabled.IsChecked -and $ProfilesTab.IsSelected -and $RecoilTab.IsSelected -and !$window.IsActive -and !$script:changelogOpen -and !$script:capturingHotkey -and !$script:curveInputInvalid -and !$script:randomInputInvalid -and (Test-GameRecoilEnabled (Current-Game)) -and (Test-GameProcessForeground))
}
function Update-Recoil([bool]$bothHeld, [bool]$allowed, [IntPtr]$foreground, [double]$now) {
 if (!$bothHeld) {
  Stop-Recoil 'Bereit · Links + Rechts halten' -now $now
  if ($script:recoilLatched -and $RecoilEnabled.IsChecked) { $RecoilStatus.Text='Bereit · Links + Rechts halten' }
  $script:recoilLatched=$false
  return
 }
 if (!$allowed -or $foreground -eq [IntPtr]::Zero) {
  Stop-Recoil -now $now
  $script:recoilLatched=$true
  return
 }
 if (!$script:recoilLatched) {
  $script:recoilLatched=$true
  $profile=Current-Profile
  if (!$profile) { return }
  $scope=Get-ActiveScope
  $rows=@(Get-ScopeCurve $profile $script:stance $scope)
  if (!$rows.Count -or ($scope -ne 1 -and !@($rows | Where-Object Speed -gt 0).Count)) {
   $RecoilStatus.Text='Keine Bewegung für dieses Scope und diese Haltung eingestellt'
   return
  }
  $sample=Get-RandomizedCurve $rows $profile.Randomization
  $points=Convert-CurveToCounts $sample
  $script:recoilRun=[pscustomobject]@{
   ProfileId=$profile.Id; Stance=$script:stance; Scope=$scope; Foreground=$foreground; Start=$now
   Playback=(New-RecoilPlayback $points); Sample=$sample; Point=0; Speed=$null
  }
  $RecoilStatus.Text='Mausausgabe läuft · ' + $profile.Name
 }
 $run=$script:recoilRun
 if (!$run) { return }
 if ($run.ProfileId -ne $script:state.ActiveId -or $run.Stance -ne $script:stance -or $run.Scope -ne (Get-ActiveScope) -or $run.Foreground -ne $foreground) {
  Stop-Recoil -now $now
  return
 }
 $step=Get-RecoilStep $run.Playback ($now-$run.Start)
 if ($step.X -ne 0 -or $step.Y -ne 0) { Send-RecoilMovement $step.X $step.Y }
 if ($script:state.RecoilOverlayEnabled) {
  $index=if ($step.Finished) { $run.Sample.Count-1 } else { $step.SegmentIndex }
  $run.Point=$index+1
  $run.Speed=$run.Sample[$index].Speed
 }
 if ($step.Finished) {
  Stop-Recoil 'Kurve beendet · Maustaste loslassen' -now ($run.Start+$run.Playback.Duration)
 }
}
$RecoilEnabled.Add_Unchecked({ Stop-Recoil; $script:recoilLatched=$true; $RecoilStatus.Text='Mausausgabe pausiert' })
$RecoilEnabled.Add_Checked({
 $script:recoilLatched=$true
 $RecoilStatus.Text='Bereit · Links + Rechts halten'
})
$window.Add_Activated({ Stop-Recoil; $script:recoilLatched=$true })
. (Join-Path $PSScriptRoot 'CurveView.ps1')
. (Join-Path $PSScriptRoot 'StanceEditors.ps1')
. (Join-Path $PSScriptRoot 'WindowSizing.ps1')
. (Join-Path $PSScriptRoot 'ProfileScrolling.ps1')
. (Join-Path $PSScriptRoot 'Changelog.ps1')
. (Join-Path $PSScriptRoot 'AutoUpdateUI.ps1')
$script:appVersion=(Get-ReleaseNotes).Version
$BrandLogoButton.ToolTip='Version '+$script:appVersion+' · Changelog öffnen'
$BrandLogoButton.Add_Click({ Show-Changelog })
$window.Add_Loaded({ if (!$script:initialWindowSized) { $script:initialWindowSized=$true; $null=Set-InitialWindowSize } })
. (Join-Path $PSScriptRoot 'WeaponOverview.ps1')
function Refresh-Profile {
 $script:loadingCurve=$true
 try {
  $p=Current-Profile
  if ($p) { Initialize-Randomization $p }
  Refresh-RandomizationInputs $p
  Refresh-WeaponOverview
  Refresh-StanceEditors $p
  $FireRateInput.IsEnabled=$null -ne $p
  $FireRateInput.Text=if ($p -and $null -ne $p.FireRateRpm) { ([double]$p.FireRateRpm).ToString('R',[Globalization.CultureInfo]::InvariantCulture) } else { '' }
  $ShotIntervalOutput.Text='—'
  $FireRateStatus.Text='60.000 / RPM = Millisekunden pro Kugel'
  $FireRateStatus.Foreground='#92A4BD'
  if ($FireRateInput.Text) {
   try { $ShotIntervalOutput.Text=(Get-ShotInterval $FireRateInput.Text).ToString('0') } catch { $FireRateStatus.Text=$_.Exception.Message; $FireRateStatus.Foreground='#F4C77D' }
  }
  if (!$p) { $ProfileTitle.Text='Noch keine Waffe angelegt'; return }
  $ProfileTitle.Text=$p.Name
 } finally { $script:loadingCurve=$false }
}
function Set-ActiveWeapon([string]$id) {
 Close-NewWeaponForm
 Commit-CurveTable
 Stop-Recoil; $script:recoilLatched=$true
 $script:state.ActiveId=$id
 $p=Current-Profile
 $ActiveWeapon.Text=if ($p) { 'Aktiv: '+(Current-Game).Name+' / '+$p.Name } else { 'Keine Waffe aktiv' }
 Refresh-Profile
}
function Refresh-List {
 $script:refreshingProfiles=$true
 try {
  $profiles=@($script:state.Profiles | Where-Object GameId -eq $script:state.ActiveGameId)
  $script:state.ActiveId=Resolve-GameWeaponId (Current-Game) $profiles $script:state.ActiveId
  $ProfileList.ItemsSource=@(foreach ($p in $profiles) {
   [pscustomobject]@{ Id=$p.Id; Name=$p.Name; Image=(Get-WeaponProfileImage $p) }
  })
  $ProfileList.SelectedValue=$script:state.ActiveId
 } finally { $script:refreshingProfiles=$false }
 Set-ActiveWeapon $script:state.ActiveId
}
function Refresh-Games {
 $script:refreshingGames=$true
 try {
  $GameList.Items.Clear()
  foreach ($g in $script:state.Games) {
   $item=[Windows.Controls.ListBoxItem]::new(); $item.Tag=$g.Id; $item.ContextMenu=$script:gameProfileMenu
   $panel=[Windows.Controls.StackPanel]::new(); $panel.Orientation='Horizontal'
   $image=New-GameListImage $g
   $text=[Windows.Controls.TextBlock]::new(); $text.Text=$g.Name; $text.VerticalAlignment='Center'
   $panel.Children.Add($image) | Out-Null; $panel.Children.Add($text) | Out-Null; $item.Content=$panel
   $GameList.Items.Add($item) | Out-Null; if ($g.Id -eq $script:state.ActiveGameId) { $GameList.SelectedItem=$item }
  }
 } finally { $script:refreshingGames=$false }
 $g=Current-Game
 $GameTitle.Text=if ($g) { $g.Name } else { 'Noch kein Spiel angelegt' }
 $GameIcon.Source=Get-GameImage $g
 $OpenMapping.IsEnabled=$null -ne $g
 $OpenEqualizer.IsEnabled=$null -ne $g
 $hip=if ([string]::IsNullOrWhiteSpace($g.HipSensitivityInfo)) { '—' } else { $g.HipSensitivityInfo }
 $ads=if ([string]::IsNullOrWhiteSpace($g.AdsSensitivityInfo)) { '—' } else { $g.AdsSensitivityInfo }
 $SensitivityInfo.Text='Empfindlichkeit Hüfte: '+$hip+' · Empfindlichkeit ADS: '+$ads
 $hipFov=if ([string]::IsNullOrWhiteSpace($g.HipFovInfo)) { '—' } else { $g.HipFovInfo }
 $adsFov=if ([string]::IsNullOrWhiteSpace($g.AdsFovInfo)) { '—' } else { $g.AdsFovInfo }
 $FovInfo.Text='FOV Hüfte: '+$hipFov+' · FOV ADS: '+$adsFov
 if (!(Test-GameCrosshairEnabled $g)) {
  Hide-CrosshairOverlay
  $script:crosshairGameId=''
  $script:crosshairToggledHidden=$false
  $CrosshairLiveStatus.Text='Im Spielprofil deaktiviert'
 }
 Refresh-GameRecoilVisibility
 Refresh-List
 Refresh-Mapping
}
function Refresh-WeaponCardVisibility([bool]$recoilEnabled) {
 $WeaponCard.Visibility=if ($recoilEnabled -and $RecoilTab.IsSelected) { 'Visible' } else { 'Collapsed' }
}
function Refresh-GameRecoilVisibility {
 $game=Current-Game
 Sync-GameScope $game
 $enabled=Test-GameRecoilEnabled $game
 $visibility=if($enabled){[Windows.Visibility]::Visible}else{[Windows.Visibility]::Collapsed}
 foreach($control in @($RecoilTab.Content,$BackFromMapping,$ActiveWeapon,$RecoilEnabled,$RecoilStatus,$ActiveStancePanel)){$control.Visibility=$visibility}
 Refresh-WeaponCardVisibility $enabled
 if(!$enabled){
  Stop-Recoil;Close-NewWeaponForm;$script:recoilLatched=$true
  Hide-WeaponOverlay
  Hide-RecoilOverlay
  if (!$EqualizerTab.IsSelected) { $GameTabs.SelectedItem=$MappingTab }
 }
}
function Select-Game([string]$id) {
 Flush-EqualizerEdits
 Commit-CurveTable
 Hide-CrosshairOverlay
 Close-NewWeaponForm
 Stop-Recoil; $script:recoilLatched=$true
 $script:state.ActiveGameId=$id; $GameTabs.SelectedItem=$RecoilTab; Refresh-Games; Save-State
}
$StandingKeys.Add_TextChanged({ $StandingKeycaps.ItemsSource=@(Get-StanceKeycapLabels $StandingKeys.Text) })
$CrouchingKeys.Add_TextChanged({ $CrouchingKeycaps.ItemsSource=@(Get-StanceKeycapLabels $CrouchingKeys.Text) })
$StandingKeys.Text=Format-StanceKeyText $script:state.StandingKeys
$CrouchingKeys.Text=Format-StanceKeyText $script:state.CrouchingKeys
$AddStandingHotkey.Add_Click({try {Show-StanceKeyCapture 'Standing'} catch {Notify-Error $_}})
$AddCrouchingHotkey.Add_Click({try {Show-StanceKeyCapture 'Crouching'} catch {Notify-Error $_}})
$GameList.Add_SelectionChanged({ if (!$script:refreshingGames -and $GameList.SelectedItem) { try { Select-Game $GameList.SelectedItem.Tag } catch { Notify-Error $_ } } })
$ProfileList.Add_SelectionChanged({ if (!$script:refreshingProfiles -and $ProfileList.SelectedItem) { try { Set-ActiveWeapon $ProfileList.SelectedItem.Id; Save-State } catch { Notify-Error $_ } } })
. (Join-Path $PSScriptRoot 'WeaponProfileEditor.ps1')
. (Join-Path $PSScriptRoot 'GameEditor.ps1')
$AddGame.Add_Click({ try { Show-GameEditor $false } catch { Notify-Error $_ } })
foreach ($inputControl in @($RandomSpeedInput,$RandomAngleInput,$RandomDurationInput)) {
 $inputControl.Add_TextChanged({ Save-RandomizationInputs })
}
$FireRateInput.Add_TextChanged({
 if ($script:loadingCurve) { return }
 $profile=Current-Profile
 if (!$profile) { return }
 try {
  $interval=Get-ShotInterval $FireRateInput.Text
  $rpm=if ($null -ne $interval) { Read-CurveNumber $FireRateInput.Text 'Feuerrate (RPM)' } else { $null }
  $previous=$profile.FireRateRpm
  $profile | Add-Member -NotePropertyName FireRateRpm -NotePropertyValue $rpm -Force
  try { Save-State } catch { $profile.FireRateRpm=$previous; throw }
  $ShotIntervalOutput.Text=if ($null -ne $interval) { $interval.ToString('0') } else { '—' }
  $FireRateStatus.Text='Automatisch gespeichert · 60.000 / RPM = ms pro Kugel'
  $FireRateStatus.Foreground='#60CDFF'
 } catch {
  $ShotIntervalOutput.Text='—'
  $FireRateStatus.Text='Nicht gespeichert: '+$_.Exception.Message
  $FireRateStatus.Foreground='#F4C77D'
 }
})
$SaveKeys.Add_Click({ try {
 $standing=@(Read-Keys $StandingKeys.Text -DisplayNames); $crouching=@(Read-Keys $CrouchingKeys.Text -DisplayNames)
 foreach ($key in $standing) { if ($crouching -contains $key) { throw "Taste $(Get-KeyDisplayName $key) ist beiden Haltungen zugeordnet." } }
 $script:state.StandingKeys=$standing; $script:state.CrouchingKeys=$crouching; Save-State
 $StandingKeys.Text=Format-StanceKeyText $standing
 $CrouchingKeys.Text=Format-StanceKeyText $crouching
} catch { Notify-Error $_ } })
$GameTabs.Add_SelectionChanged({ param($sender,$eventArgs)
 if ([object]::ReferenceEquals($eventArgs.Source,$GameTabs)) {
  $recoilEnabled=Test-GameRecoilEnabled (Current-Game)
  if ($eventArgs.RemovedItems -contains $NewGameTab) { Close-GameCreation }
  if (!$recoilEnabled -and !$MappingTab.IsSelected -and !$EqualizerTab.IsSelected -and !$NewGameTab.IsSelected) { $GameTabs.SelectedItem=$MappingTab; return }
  $GameHeader.Visibility=if ($NewGameTab.IsSelected) { 'Collapsed' } else { 'Visible' }
  if ($eventArgs.RemovedItems -contains $NewWeaponTab -and $script:weaponDraft) { Close-NewWeaponForm }
  Refresh-WeaponCardVisibility $recoilEnabled
  Stop-Recoil; $script:recoilLatched=$true; Update-MappingContext
 }
})
$MainTabs.Add_SelectionChanged({ param($sender,$eventArgs)
 # Ignore bubbled selection events from lists and combo boxes inside a tab.
 if ([object]::ReferenceEquals($eventArgs.Source,$MainTabs) -and !$ProfilesTab.IsSelected) { Stop-Recoil; $script:recoilLatched=$true }
 if ([object]::ReferenceEquals($eventArgs.Source,$MainTabs)) {
  Commit-CurveTable
  Update-MappingContext
 }
})
. (Join-Path $PSScriptRoot 'WeaponOverlay.ps1')
. (Join-Path $PSScriptRoot 'Crosshair.ps1')
$window.Add_SourceInitialized({
 $handle=[System.Windows.Interop.WindowInteropHelper]::new($window).Handle
 # Override only the small title-bar icon; the large taskbar icon stays transparent.
 $script:titleIcon=[MouseNative]::SetTitleIcon($handle,(Join-Path $PSScriptRoot 'TitleBar.ico'))
 if (![MouseNative]::StartKeys()) { $HotkeysEnabled.IsChecked=$false; $Status.Text='Globale Tasten konnten nicht registriert werden.' }
})
function Invoke-GameManagerTick {
 try {
  $currentInputs=@([MouseNative]::CurrentInputs())
  $labels=@(Get-InputLabels $currentInputs)
  $game=Current-Game
  if ([RecoilStudio.KeyboardMapping]::HasRules) { Update-MappingContext $game }
  $gameActive=Test-GameProcessForeground
  if ($game.Equalizer.Enabled -or $script:eqApplied) { Update-GameEqualizer $game $gameActive }
  $gameUsesRecoil=Test-GameRecoilEnabled $game
  $GameProcessStatus.Text=if($gameActive){'Spielprozess aktiv'}elseif($game.ProcessPath){'Ausgabe pausiert · Spiel nicht im Vordergrund'}else{'Prozess zuordnen · Ausgabe gesperrt'}
  if ([RecoilStudio.KeyboardMapping]::LastError) { $MappingStatus.Text=[RecoilStudio.KeyboardMapping]::LastError; $MappingStatus.Foreground='#F4C77D' }
  $InputDisplay.Text=if ($labels.Count) { $labels -join ' + ' } else { 'Keine Taste gedrückt' }
  $pressed=@{}
  $inputEvents=[MouseNative]::DrainInputEvents()
  foreach ($code in $inputEvents) { if ($code -gt 0) { $pressed[$code]=$true } }
  $typing=$window.IsActive -and [Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.TextBox]
  if ($gameUsesRecoil -and $gameActive -and $inputEvents.Count) {
   $togglePressed=$pressed
   if ($inputEvents -contains [MouseNative]::ShiftPressedWhileAiming) {
    $togglePressed=$pressed.Clone()
    $togglePressed[16]=$true
   }
   if ($togglePressed.Count) { Update-GlobalToggleHotkeys $togglePressed }
   if ($HotkeysEnabled.IsChecked -and $pressed.Count) {
    Update-StanceHotkeys $pressed $typing ([MouseNative]::IsButtonHeld(2) -or ($currentInputs -contains 2))
   }
  }
  $now=[Diagnostics.Stopwatch]::GetTimestamp()*1000.0/[Diagnostics.Stopwatch]::Frequency
  $foreground=[MouseNative]::GetForegroundWindow()
  if ($inputEvents -contains [MouseNative]::ShiftPressedWhileAiming) { $pressed[16]=$true }
  if ($gameUsesRecoil -and $gameActive -and $inputEvents.Count -and ($game.UseSecondScope -or $game.UseSideScope)) {
   Update-ScopeHotkey $inputEvents $gameActive $typing
  }
  $autoclickerPressed=$pressed.Count -and $script:state.AutoclickerKey -and
   $pressed[[int]$script:keyMap[$script:state.AutoclickerKey]]
  if ($autoclickerPressed -or $script:autoclickerWindow -ne [IntPtr]::Zero -or $script:autoclickerDown) {
   Update-Autoclicker $pressed $gameActive $foreground
  }
  if ($script:state.AnalogMovement.Enabled -and ($gameActive -or $AnalogTab.IsSelected -or $script:analogKeysHeld.Count)) {
   Update-AnalogMovement $gameActive $foreground
  } elseif ($script:analogKeysHeld.Count) { Stop-AnalogMovement }
  if (Test-GameCrosshairEnabled $game) { Update-CrosshairOverlay $gameActive $foreground $now $pressed }
  if ($gameUsesRecoil -and $RecoilEnabled.IsChecked) {
   Update-Recoil ([MouseNative]::ButtonsHeld($script:autoclickerDown)) (Test-RecoilOutputAllowed) $foreground $now
  } elseif ($script:recoilRun) { Stop-Recoil -now $now }
  if ($gameUsesRecoil -and $script:state.WeaponOverlayEnabled) {
   Update-WeaponOverlay $gameActive $foreground $now
  }
  if ($gameUsesRecoil -and $script:state.RecoilOverlayEnabled) {
   Update-RecoilOverlay $gameActive $foreground $now
  }
 } catch {
  $failure=$_.Exception.Message
  Hide-CrosshairOverlay
  Hide-RecoilOverlay
  Stop-Autoclicker
  Stop-AnalogMovement
  Stop-Recoil; $script:recoilLatched=$true
  $Status.Text=$failure
 }
}
$script:timer = New-Object Windows.Threading.DispatcherTimer
$script:timer.Interval=[TimeSpan]::FromMilliseconds(16)
$script:timer.Add_Tick({ Invoke-GameManagerTick })
$window.Add_Closing({ try { Commit-CurveTable } catch { $Status.Text=$_.Exception.Message } })
$window.Add_Closed({ Close-GameEqualizer; Stop-AnalogMovement; Close-CrosshairOverlay; Close-WeaponOverlay; Stop-Autoclicker; Stop-Recoil; Close-RecoilOverlay; $script:timer.Stop(); [MouseNative]::StopKeys(); if ($script:titleIcon) { [MouseNative]::DestroyIcon($script:titleIcon) | Out-Null; $script:titleIcon=[IntPtr]::Zero } })
if (!@($script:state.Games | Where-Object Id -eq $script:state.ActiveGameId).Count) {
 $firstGame=$script:state.Games | Select-Object -First 1
 $script:state.ActiveGameId=[string]$firstGame.Id
}
Initialize-MappingUI
Initialize-Autoclicker
Initialize-AnalogMovement
Initialize-WeaponOverlay
Initialize-RecoilOverlay
Initialize-GlobalToggleHotkeys
Initialize-Crosshair
Initialize-GameEqualizer
Initialize-ScopeUI
$script:keyboardLabelLanguageChanged=[Windows.Input.InputLanguageEventHandler]{
 Refresh-MappingKeyChoices
 $editorKeys=@{}
 foreach($editor in $StandingKeys,$CrouchingKeys) {
  try { $editorKeys[$editor.Name]=@(Read-Keys $editor.Text -DisplayNames) } catch { }
 }
 $script:stanceKeyAliases=New-StanceKeyAliases
 foreach($editor in $StandingKeys,$CrouchingKeys) {
  if($editorKeys.ContainsKey($editor.Name)){$editor.Text=Format-StanceKeyText $editorKeys[$editor.Name]}
 }
 $StandingKeycaps.ItemsSource=@(Get-StanceKeycapLabels $StandingKeys.Text)
 $CrouchingKeycaps.ItemsSource=@(Get-StanceKeycapLabels $CrouchingKeys.Text)
 Refresh-AutoclickerKey
 Refresh-GlobalToggleHotkeys
 Refresh-CrosshairHotkey
 Refresh-AnalogSneakKeys
}
[Windows.Input.InputLanguageManager]::Current.Add_InputLanguageChanged($script:keyboardLabelLanguageChanged)
$window.Add_Closed({ [Windows.Input.InputLanguageManager]::Current.Remove_InputLanguageChanged($script:keyboardLabelLanguageChanged) })
$GameTabs.SelectedItem=$RecoilTab
Refresh-Games
Save-State
Remove-LegacyIconDirectory (Split-Path $script:storage -Parent)
if (!$Check) {
 Initialize-AutoUpdate
 $script:timer.Start()
 $null=$window.ShowDialog()
} else { $window.Close() }
