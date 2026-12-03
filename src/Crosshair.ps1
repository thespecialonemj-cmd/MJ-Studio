# Crosshair settings are global. Visibility follows the game selected in Spiele.
if (!('MJStudio.CrosshairNative' -as [type])) {
 Add-Type -ReferencedAssemblies @('System.dll','System.Core.dll','System.Drawing.dll') -TypeDefinition @'
namespace MJStudio {
 using System;
 using System.ComponentModel;
 using System.Drawing;
 using System.Drawing.Drawing2D;
 using System.Drawing.Imaging;
 using System.IO;
 using System.Runtime.InteropServices;
 public sealed class CrosshairDisplay {
  public int Left,Top,Width,Height; public string Device;
 }
 public static class CrosshairNative {
  [StructLayout(LayoutKind.Sequential)] struct Point { public int X,Y; public Point(int x,int y){X=x;Y=y;} }
  [StructLayout(LayoutKind.Sequential)] struct Size { public int Width,Height; public Size(int w,int h){Width=w;Height=h;} }
  [StructLayout(LayoutKind.Sequential)] struct Rect { public int Left,Top,Right,Bottom; }
  [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct MonitorInfo { public int Size; public Rect Monitor,Work; public uint Flags; [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string Device; }
  [StructLayout(LayoutKind.Sequential,Pack=1)] struct Blend { public byte Operation,Flags,Alpha,Format; }
  delegate IntPtr WindowProc(IntPtr window,uint message,IntPtr wParam,IntPtr lParam);
  [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct WindowClass { public uint Style; public WindowProc Procedure; public int ClassExtra,WindowExtra; public IntPtr Instance,Icon,Cursor,Background; public string Menu,ClassName; }
  [DllImport("user32.dll",SetLastError=true)] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr window,uint flags);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(Point point,uint flags);
  [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool GetMonitorInfo(IntPtr monitor,ref MonitorInfo info);
  [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern ushort RegisterClass(ref WindowClass windowClass);
  [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateWindowEx(uint extended,string className,string title,uint style,int x,int y,int width,int height,IntPtr parent,IntPtr menu,IntPtr instance,IntPtr parameter);
  [DllImport("user32.dll")] static extern IntPtr DefWindowProc(IntPtr window,uint message,IntPtr wParam,IntPtr lParam);
  [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr window);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window,int command);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr window);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint process);
  [DllImport("user32.dll",EntryPoint="GetWindowLongW")] public static extern int ReadStyle(IntPtr window,int index);
  [DllImport("user32.dll",SetLastError=true)] static extern bool SetWindowPos(IntPtr window,IntPtr order,int x,int y,int width,int height,uint flags);
  [DllImport("user32.dll",SetLastError=true)] static extern bool UpdateLayeredWindow(IntPtr window,IntPtr screen,ref Point destination,ref Size size,IntPtr source,ref Point origin,uint key,ref Blend blend,uint flags);
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr window);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr window,IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc,IntPtr value);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr value);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
  static readonly WindowProc procedure=Messages;
  static readonly string className="MJStudio.Crosshair."+System.Diagnostics.Process.GetCurrentProcess().Id;
  static bool registered; static IntPtr handle; static string paintedStyle="";
  public static IntPtr Handle { get { return handle; } }
  public static bool Visible { get { return handle!=IntPtr.Zero && IsWindowVisible(handle); } }
  sealed class PixelContext:IDisposable {
   IntPtr previous;
   public PixelContext(){ previous=SetThreadDpiAwarenessContext(new IntPtr(-4));if(previous==IntPtr.Zero)previous=SetThreadDpiAwarenessContext(new IntPtr(-3));if(previous==IntPtr.Zero)throw new Win32Exception(); }
   public void Dispose(){if(previous!=IntPtr.Zero)SetThreadDpiAwarenessContext(previous);}
  }
  static IntPtr Messages(IntPtr window,uint message,IntPtr wParam,IntPtr lParam){
   if(message==0x0084)return new IntPtr(-1); // HTTRANSPARENT
   if(message==0x0021)return new IntPtr(3); // MA_NOACTIVATE
   return DefWindowProc(window,message,wParam,lParam);
  }
  public static CrosshairDisplay DisplayForWindow(IntPtr window){
   using(new PixelContext()){
    IntPtr monitor=window==IntPtr.Zero?MonitorFromPoint(new Point(0,0),1):MonitorFromWindow(window,2);
    var info=new MonitorInfo{Size=Marshal.SizeOf(typeof(MonitorInfo))};
    if(!GetMonitorInfo(monitor,ref info))throw new Win32Exception();
    return new CrosshairDisplay{Left=info.Monitor.Left,Top=info.Monitor.Top,Width=info.Monitor.Right-info.Monitor.Left,Height=info.Monitor.Bottom-info.Monitor.Top,Device=info.Device};
   }
  }
  public static int BufferSize(int size,int stroke){return size+stroke+6;}
  public static int[] Bounds(int left,int top,int width,int height,int offsetX,int offsetY,int size,int stroke){
   int buffer=BufferSize(size,stroke);
   return new int[]{left+width/2+offsetX-buffer/2,top+height/2+offsetY-buffer/2,buffer,buffer};
  }
  public static Bitmap RenderBitmap(string shape,int size,int stroke,string hex){
   if(size<4 || size>80 || stroke<1 || stroke>8)throw new ArgumentOutOfRangeException();
   if(shape!="Cross" && shape!="Dot" && shape!="Circle" && shape!="CircleDot")throw new ArgumentException("Unknown crosshair shape.");
   int buffer=BufferSize(size,stroke),center=buffer/2;float radius=size/2f;
   var image=new Bitmap(buffer,buffer,PixelFormat.Format32bppPArgb);
   try {
    using(var graphics=Graphics.FromImage(image))using(var pen=new Pen(ColorTranslator.FromHtml(hex),stroke))using(var brush=new SolidBrush(pen.Color)){
     graphics.Clear(Color.Transparent);graphics.SmoothingMode=SmoothingMode.AntiAlias;
     if(shape=="Cross"){
      float gap=Math.Min(3f,radius/3);graphics.DrawLine(pen,center-radius,center,center-gap,center);graphics.DrawLine(pen,center+gap,center,center+radius,center);
      graphics.DrawLine(pen,center,center-radius,center,center-gap);graphics.DrawLine(pen,center,center+gap,center,center+radius);
     }
     if(shape=="Circle" || shape=="CircleDot"){float r=Math.Max(.5f,radius-stroke/2f);graphics.DrawEllipse(pen,center-r,center-r,2*r,2*r);}
     if(shape=="Dot" || shape=="CircleDot"){float r=shape=="Dot"?radius:Math.Max(1f,stroke);graphics.FillEllipse(brush,center-r,center-r,2*r,2*r);}
    }
    return image;
   }catch{image.Dispose();throw;}
  }
  public static byte[] RenderPng(string shape,int size,int stroke,string color){using(var image=RenderBitmap(shape,size,stroke,color))using(var stream=new MemoryStream()){image.Save(stream,ImageFormat.Png);return stream.ToArray();}}
  public static IntPtr EnsureHandle(){
   if(handle!=IntPtr.Zero)return handle;
   using(new PixelContext()){
    IntPtr instance=GetModuleHandle(null);
    if(!registered){var wc=new WindowClass{Procedure=procedure,Instance=instance,ClassName=className};if(RegisterClass(ref wc)==0)throw new Win32Exception();registered=true;}
    // Layered, click-through, tool window, no activation; no owner to prevent
    // minimizing the editor from also minimizing the crosshair.
    handle=CreateWindowEx(0x00080000|0x20|0x80|0x08000000,className,"MJ / Studio Crosshair",0x80000000,-10000,-10000,1,1,IntPtr.Zero,IntPtr.Zero,instance,IntPtr.Zero);
    if(handle==IntPtr.Zero)throw new Win32Exception();return handle;
   }
  }
  public static bool ShowForGame(IntPtr game,string shape,int size,int stroke,string color,int offsetX,int offsetY){
   uint process;GetWindowThreadProcessId(game,out process);
   if(game==IntPtr.Zero || GetForegroundWindow()!=game || !IsWindowVisible(game) || IsIconic(game) || process==(uint)System.Diagnostics.Process.GetCurrentProcess().Id){Hide();return false;}
   using(new PixelContext()){
    var display=DisplayForWindow(game);var bounds=Bounds(display.Left,display.Top,display.Width,display.Height,offsetX,offsetY,size,stroke);
    EnsureHandle();string style=shape+":"+size+":"+stroke+":"+color;
    if(paintedStyle!=style){
     using(var image=RenderBitmap(shape,size,stroke,color)){
      IntPtr screen=GetDC(IntPtr.Zero),source=IntPtr.Zero,bitmap=IntPtr.Zero,previous=IntPtr.Zero;
      try {
       source=CreateCompatibleDC(screen);bitmap=image.GetHbitmap(Color.FromArgb(0));previous=SelectObject(source,bitmap);
       var destination=new Point(bounds[0],bounds[1]);var dimensions=new Size(bounds[2],bounds[3]);var origin=new Point(0,0);var blend=new Blend{Alpha=255,Format=1};
       if(!UpdateLayeredWindow(handle,screen,ref destination,ref dimensions,source,ref origin,0,ref blend,2))throw new Win32Exception();
       paintedStyle=style;
      }finally{if(previous!=IntPtr.Zero)SelectObject(source,previous);if(bitmap!=IntPtr.Zero)DeleteObject(bitmap);if(source!=IntPtr.Zero)DeleteDC(source);if(screen!=IntPtr.Zero)ReleaseDC(IntPtr.Zero,screen);}
     }
    }
    if(GetForegroundWindow()!=game){Hide();return false;}
    if(!SetWindowPos(handle,new IntPtr(-1),bounds[0],bounds[1],bounds[2],bounds[3],0x0010|0x0040))throw new Win32Exception();
    return true;
   }
  }
  public static void Hide(){if(handle!=IntPtr.Zero)ShowWindow(handle,0);}
  public static void Close(){if(handle!=IntPtr.Zero)DestroyWindow(handle);handle=IntPtr.Zero;paintedStyle="";}
 }
}
'@
}
$script:crosshairSyncing=$false
$script:crosshairHotkeyWasDown=$false
$script:crosshairToggledHidden=$false
$script:crosshairGameId=''
$script:crosshairDisplay=$null
$script:crosshairNextUpdate=0.0
$script:crosshairFailed=$false
$script:crosshairImage=$null
$script:crosshairImageKey=''

function Get-CrosshairSettings($value) {
 $defaults=[ordered]@{Shape='Cross';Size=24;Stroke=2;Color='#60FF90';OffsetX=0;OffsetY=0;HideKey='MouseRight';HideMode='Hold'}
 foreach($key in @($defaults.Keys)) {if($null -ne $value -and $value.PSObject.Properties[$key]){$defaults[$key]=$value.$key}}
 if($defaults.Shape -notin @('Cross','Dot','Circle','CircleDot')){$defaults.Shape='Cross'}
 foreach($range in @(@('Size',4,80,24),@('Stroke',1,8,2),@('OffsetX',-32768,32768,0),@('OffsetY',-32768,32768,0))){
  $number=0; if(![int]::TryParse([string]$defaults[$range[0]],[ref]$number) -or $number -lt $range[1] -or $number -gt $range[2]){$number=$range[3]};$defaults[$range[0]]=$number
 }
 if([string]$defaults.Color -notmatch '^#[0-9a-fA-F]{6}$'){$defaults.Color='#60FF90'}
 if(!$script:keyMap.ContainsKey([string]$defaults.HideKey) -or $script:keyMap[[string]$defaults.HideKey] -eq 119){$defaults.HideKey='MouseRight'}
 if($defaults.HideMode -notin @('Hold','Toggle')){$defaults.HideMode='Hold'}
 [pscustomobject]$defaults
}
function Set-CrosshairSettings($settings) {
 $previous=$script:state.Crosshair
 $script:state | Add-Member -NotePropertyName Crosshair -NotePropertyValue (Get-CrosshairSettings $settings) -Force
 try{Save-State}catch{$script:state.Crosshair=$previous;throw}
 $script:crosshairFailed=$false;$script:crosshairToggledHidden=$false;$script:crosshairNextUpdate=0.0
}
function Hide-CrosshairOverlay { [MJStudio.CrosshairNative]::Hide() }
function Close-CrosshairOverlay { [MJStudio.CrosshairNative]::Close() }
function Test-GameCrosshairEnabled($game) {
 return [bool]($game -and $game.ShowCrosshair -is [bool] -and $game.ShowCrosshair)
}
function Initialize-GameCrosshairSettings {
 $legacy=$script:state.Crosshair.Enabled -is [bool] -and $script:state.Crosshair.Enabled
 foreach($game in $script:state.Games){
  $property=$game.PSObject.Properties['ShowCrosshair']
  if(!$property -or $null -eq $property.Value){$game | Add-Member -NotePropertyName ShowCrosshair -NotePropertyValue ([bool]($legacy -and $game.Id -eq $script:state.ActiveGameId)) -Force}
  elseif($property.Value -isnot [bool]){$game.ShowCrosshair=$false}
 }
}
function Update-CrosshairHotkey([bool]$down,[bool]$pressed,[bool]$active) {
 if($script:state.Crosshair.HideMode -eq 'Toggle' -and $active -and ($pressed -or ($down -and !$script:crosshairHotkeyWasDown))){$script:crosshairToggledHidden=!$script:crosshairToggledHidden}
 $script:crosshairHotkeyWasDown=$down
 return [bool]($(if($script:state.Crosshair.HideMode -eq 'Hold'){$down}else{$script:crosshairToggledHidden}))
}
function Read-CrosshairForm {
 $x=0;$y=0
 if(![int]::TryParse($CrosshairOffsetX.Text,[ref]$x) -or ![int]::TryParse($CrosshairOffsetY.Text,[ref]$y) -or [math]::Abs([long]$x) -gt 32768 -or [math]::Abs([long]$y) -gt 32768){throw 'X und Y müssen ganze Pixelwerte zwischen -32768 und 32768 sein.'}
 $color=$CrosshairColor.Text.Trim();if($color -notmatch '^#[0-9a-fA-F]{6}$'){throw 'Farbe bitte als #RRGGBB angeben, z. B. #60FF90.'}
 [pscustomobject]@{Shape=[string]$CrosshairShape.SelectedItem.Tag;Size=[int]$CrosshairSize.Value;Stroke=[int]$CrosshairStroke.Value;Color=$color.ToUpperInvariant();OffsetX=$x;OffsetY=$y;HideKey=$script:state.Crosshair.HideKey;HideMode=[string]$CrosshairHideMode.SelectedItem.Tag}
}
function Save-CrosshairForm {
 if($script:crosshairSyncing){return}
 try {Set-CrosshairSettings (Read-CrosshairForm);$CrosshairSaveStatus.Text='Automatisch gespeichert';$CrosshairSaveStatus.Foreground='#A4B4C9';Refresh-CrosshairPreview}
 catch{$CrosshairSaveStatus.Text='Nicht gespeichert · '+$_.Exception.Message;$CrosshairSaveStatus.Foreground='#F4C77D'}
}
function Refresh-CrosshairHotkey {
 $CrosshairHideKey.Text=Get-KeyDisplayName $script:state.Crosshair.HideKey
}
function Set-CrosshairHideKey([string]$key) {
 if(!$script:keyMap.ContainsKey($key) -or $script:keyMap[$key] -eq 119){throw 'F8 ist für die Kalibrierung reserviert. Bitte eine andere Taste wählen.'}
 $settings=Get-CrosshairSettings $script:state.Crosshair;$settings.HideKey=$key;Set-CrosshairSettings $settings
 Refresh-CrosshairHotkey
}
function Get-CrosshairPreviewImage {
 $s=$script:state.Crosshair;$key="$($s.Shape):$($s.Size):$($s.Stroke):$($s.Color)"
 if($script:crosshairImageKey -ne $key -or !$script:crosshairImage){
  $bytes=[MJStudio.CrosshairNative]::RenderPng($s.Shape,$s.Size,$s.Stroke,$s.Color);$stream=[IO.MemoryStream]::new($bytes,$false)
  try{$image=[Windows.Media.Imaging.BitmapImage]::new();$image.BeginInit();$image.CacheOption='OnLoad';$image.StreamSource=$stream;$image.EndInit();$image.Freeze();$script:crosshairImage=$image;$script:crosshairImageKey=$key}finally{$stream.Dispose()}
 }
 return $script:crosshairImage
}
function Refresh-CrosshairPreview {
 if(!$script:crosshairDisplay){return}
 $d=$script:crosshairDisplay;$s=$script:state.Crosshair
 $CrosshairSizeValue.Text="$($s.Size) px";$CrosshairStrokeValue.Text="$($s.Stroke) px"
 $CrosshairStroke.IsEnabled=$s.Shape -ne 'Dot'
 $CrosshairColorMark.Background=[Windows.Media.BrushConverter]::new().ConvertFromString($s.Color)
 $CrosshairMonitorInfo.Text="$($d.Width) × $($d.Height) px · automatisch ermittelt"
 $CrosshairPositionInfo.Text="Position: X $([math]::Floor($d.Width/2)+$s.OffsetX) · Y $([math]::Floor($d.Height/2)+$s.OffsetY) px"
 $image=Get-CrosshairPreviewImage;$CrosshairDetail.Source=$image
 $zoom=[math]::Min(4,104.0/$image.PixelWidth);$CrosshairDetail.Width=$image.PixelWidth*$zoom;$CrosshairDetail.Height=$image.PixelHeight*$zoom
 $CrosshairDetailLabel.Text=('Detailansicht · {0:0.#}× vergrößert' -f $zoom)
 $canvas=$CrosshairPreviewCanvas;$canvas.Children.Clear();$w=$canvas.ActualWidth;$h=$canvas.ActualHeight
 if($w -lt 30 -or $h -lt 30){return}
 $scale=[math]::Min(($w-12)/$d.Width,($h-12)/$d.Height);$sw=$d.Width*$scale;$sh=$d.Height*$scale;$left=($w-$sw)/2;$top=($h-$sh)/2
 $screen=[Windows.Shapes.Rectangle]::new();$screen.Width=$sw;$screen.Height=$sh;$screen.RadiusX=6;$screen.RadiusY=6;$screen.Fill='#101B23';$screen.Stroke='#354252'
 [Windows.Controls.Canvas]::SetLeft($screen,$left);[Windows.Controls.Canvas]::SetTop($screen,$top);$canvas.Children.Add($screen)|Out-Null
 foreach($axis in @('X','Y')){$line=[Windows.Shapes.Line]::new();$line.Stroke='#536479';$line.StrokeThickness=1;$line.StrokeDashArray=[Windows.Media.DoubleCollection]::new([double[]]@(3.0,5.0));if($axis -eq 'X'){$line.X1=$left+$sw/2;$line.X2=$line.X1;$line.Y1=$top;$line.Y2=$top+$sh}else{$line.Y1=$top+$sh/2;$line.Y2=$line.Y1;$line.X1=$left;$line.X2=$left+$sw};$canvas.Children.Add($line)|Out-Null}
 $preview=[Windows.Controls.Image]::new();$preview.Source=$image;$preview.Width=$image.PixelWidth*$scale;$preview.Height=$image.PixelHeight*$scale
 [Windows.Controls.Canvas]::SetLeft($preview,$left+([math]::Floor($d.Width/2)+$s.OffsetX-[math]::Floor($image.PixelWidth/2))*$scale)
 [Windows.Controls.Canvas]::SetTop($preview,$top+([math]::Floor($d.Height/2)+$s.OffsetY-[math]::Floor($image.PixelHeight/2))*$scale);$canvas.Children.Add($preview)|Out-Null
}
function Update-CrosshairOverlay([bool]$gameActive,[IntPtr]$foreground,[double]$now,$pressed) {
 $enabled=Test-GameCrosshairEnabled (Current-Game)
 if (!$enabled) {
  $script:crosshairGameId=''
  $script:crosshairToggledHidden=$false
  $CrosshairLiveStatus.Text='Im Spielprofil deaktiviert'
  Hide-CrosshairOverlay
  return
 }
 $s=$script:state.Crosshair
 $code=[int]$script:keyMap[$s.HideKey]
 $down=[MouseNative]::IsButtonHeld($code)
 $gameId=[string]$script:state.ActiveGameId
 if ($script:crosshairGameId -ne $gameId) {
  $script:crosshairToggledHidden=$false
  $script:crosshairHotkeyWasDown=$down
  $script:crosshairGameId=$gameId
  $script:crosshairNextUpdate=0.0
 }
 $active=$gameActive -and !$script:capturingHotkey -and !(($window.IsActive))
 $hidden=Update-CrosshairHotkey $down ([bool]$pressed[$code]) $active
 $CrosshairLiveStatus.Text=if(!$gameActive){'Spiel nicht im Vordergrund'}elseif($hidden){'Per Hotkey ausgeblendet'}else{'Overlay aktiv'}
 if(!$active -or $hidden -or $foreground -eq [IntPtr]::Zero -or $script:crosshairFailed){Hide-CrosshairOverlay;return}
 if($now -lt $script:crosshairNextUpdate -and [MJStudio.CrosshairNative]::Visible){return}
 try {
  if(!(Test-GameProcessForeground)){Hide-CrosshairOverlay;return}
  $display=[MJStudio.CrosshairNative]::DisplayForWindow($foreground)
  $changed=!$script:crosshairDisplay -or "$($display.Left),$($display.Top),$($display.Width),$($display.Height)" -ne "$($script:crosshairDisplay.Left),$($script:crosshairDisplay.Top),$($script:crosshairDisplay.Width),$($script:crosshairDisplay.Height)"
  $script:crosshairDisplay=$display
  $null=[MJStudio.CrosshairNative]::ShowForGame($foreground,$s.Shape,$s.Size,$s.Stroke,$s.Color,$s.OffsetX,$s.OffsetY)
  $script:crosshairNextUpdate=$now+125.0
  if($changed){Refresh-CrosshairPreview}
 } catch{Hide-CrosshairOverlay;$script:crosshairFailed=$true;$CrosshairLiveStatus.Text='Overlay nicht verfügbar';$Status.Text='Crosshair: '+$_.Exception.Message}
}
function Initialize-Crosshair {
 Initialize-GameCrosshairSettings
 $script:state | Add-Member -NotePropertyName Crosshair -NotePropertyValue (Get-CrosshairSettings $script:state.Crosshair) -Force
 $script:crosshairSyncing=$true
 try {
  $s=$script:state.Crosshair;$CrosshairSize.Value=$s.Size;$CrosshairStroke.Value=$s.Stroke;$CrosshairColor.Text=$s.Color;$CrosshairOffsetX.Text=[string]$s.OffsetX;$CrosshairOffsetY.Text=[string]$s.OffsetY
  $CrosshairShape.SelectedItem=@($CrosshairShape.Items | Where-Object Tag -eq $s.Shape)[0];$CrosshairHideMode.SelectedItem=@($CrosshairHideMode.Items | Where-Object Tag -eq $s.HideMode)[0]
 } finally{$script:crosshairSyncing=$false}
 try{$script:crosshairDisplay=[MJStudio.CrosshairNative]::DisplayForWindow([Windows.Interop.WindowInteropHelper]::new($window).Handle)}catch{$script:crosshairDisplay=[pscustomobject]@{Left=0;Top=0;Width=1920;Height=1080};$CrosshairSaveStatus.Text='Monitorauflösung wird beim Aktivieren des Spiels erneut geprüft.'}
 Refresh-CrosshairHotkey;Refresh-CrosshairPreview
 $CrosshairShape.Add_SelectionChanged({Save-CrosshairForm});$CrosshairHideMode.Add_SelectionChanged({Save-CrosshairForm})
 $CrosshairSize.Add_ValueChanged({Save-CrosshairForm});$CrosshairStroke.Add_ValueChanged({Save-CrosshairForm})
 foreach($field in @($CrosshairColor,$CrosshairOffsetX,$CrosshairOffsetY)){$field.Add_LostKeyboardFocus({Save-CrosshairForm});$field.Add_PreviewKeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Enter){Save-CrosshairForm;$eventArgs.Handled=$true}})}
 $CrosshairCenter.Add_Click({$script:crosshairSyncing=$true;try{$CrosshairOffsetX.Text='0';$CrosshairOffsetY.Text='0'}finally{$script:crosshairSyncing=$false};Save-CrosshairForm})
 $CrosshairPickColor.Add_Click({
  Add-Type -AssemblyName System.Windows.Forms
  $picker=[Windows.Forms.ColorDialog]::new();$picker.FullOpen=$true;$picker.Color=[Drawing.ColorTranslator]::FromHtml($script:state.Crosshair.Color)
  try{if($picker.ShowDialog() -eq [Windows.Forms.DialogResult]::OK){$CrosshairColor.Text=('#{0:X2}{1:X2}{2:X2}' -f $picker.Color.R,$picker.Color.G,$picker.Color.B);Save-CrosshairForm}}finally{$picker.Dispose()}
 })
 $CrosshairCaptureKey.Add_Click({try{$null=Show-KeyCapture 'Crosshair'}catch{Notify-Error $_}})
 $CrosshairResetKey.Add_Click({try{Set-CrosshairHideKey 'MouseRight'}catch{Notify-Error $_}})
 $CrosshairPreviewCanvas.Add_SizeChanged({Refresh-CrosshairPreview})
}
