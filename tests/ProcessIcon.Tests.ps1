$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
. (Join-Path $repo 'src\ProcessIcon.ps1')
$assertions=0
function Assert($value,$message){if(!$value){throw "FAILED: $message"};$script:assertions++}
function Pixels($size,$red,$green,$blue){
 $pixels=New-Object byte[] ($size*$size*4)
 for($i=0;$i -lt $pixels.Length;$i+=4){$pixels[$i]=$blue;$pixels[$i+1]=$green;$pixels[$i+2]=$red;$pixels[$i+3]=255}
 return ,$pixels
}
function PngFrame($size,$red,$green,$blue){
 $pixels=Pixels $size $red $green $blue
 if($size -eq 256){$pixels[3]=0}
 $source=[Windows.Media.Imaging.BitmapSource]::Create($size,$size,96,96,[Windows.Media.PixelFormats]::Bgra32,$null,$pixels,$size*4)
 $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($source))
 $stream=[IO.MemoryStream]::new();try{$encoder.Save($stream);return [pscustomobject]@{Size=$size;Bytes=$stream.ToArray()}}finally{$stream.Dispose()}
}
function DibFrame($size){
 $pixels=Pixels $size 0 255 0
 $stream=[IO.MemoryStream]::new();$writer=[IO.BinaryWriter]::new($stream)
 try{
  $writer.Write([int]40);$writer.Write([int]$size);$writer.Write([int]($size*2));$writer.Write([uint16]1);$writer.Write([uint16]32)
  foreach($value in @(0,$pixels.Length,0,0,0,0)){$writer.Write([int]$value)}
  $writer.Write([byte[]]$pixels);$writer.Write((New-Object byte[] ([int]([math]::Floor(($size+31)/32))*4*$size)))
  $writer.Flush();return [pscustomobject]@{Size=$size;Bytes=$stream.ToArray()}
 }finally{$writer.Dispose();$stream.Dispose()}
}
function Write-Ico($frames,$path){
 $stream=[IO.File]::Create($path);$writer=[IO.BinaryWriter]::new($stream)
 try{
  $writer.Write([uint16]0);$writer.Write([uint16]1);$writer.Write([uint16]$frames.Count)
  $offset=6+16*$frames.Count
  foreach($frame in $frames){
   $dimension=if($frame.Size -eq 256){[byte]0}else{[byte]$frame.Size}
   $writer.Write($dimension);$writer.Write($dimension);$writer.Write([byte]0);$writer.Write([byte]0)
   $writer.Write([uint16]1);$writer.Write([uint16]32);$writer.Write([uint32]$frame.Bytes.Length);$writer.Write([uint32]$offset);$offset+=$frame.Bytes.Length
  }
  foreach($frame in $frames){$writer.Write([byte[]]$frame.Bytes)}
 }finally{$writer.Dispose();$stream.Dispose()}
}
function Decode-Png($bytes){
 $stream=[IO.MemoryStream]::new($bytes,$false)
 try{return [Windows.Media.Imaging.BitmapFrame]::Create($stream,[Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,[Windows.Media.Imaging.BitmapCacheOption]::OnLoad)}finally{$stream.Dispose()}
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('ProcessIcons.Tests-'+[guid]::NewGuid())
try{
 [IO.Directory]::CreateDirectory($root)|Out-Null
 $source=Join-Path $root 'Fixture.cs';'class Fixture {static void Main(){System.Environment.Exit(99);}}' | Set-Content -LiteralPath $source
 $compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
 $multiIco=Join-Path $root 'Multi.ico';$multiExe=Join-Path $root 'Multi frame.exe'
 Write-Ico @((PngFrame 16 0 0 255),(PngFrame 32 0 255 0),(PngFrame 256 255 0 0)) $multiIco
 & $compiler /nologo /target:winexe "/win32icon:$multiIco" "/out:$multiExe" $source
 if($LASTEXITCODE -ne 0){throw 'Multi-size fixture compilation failed.'}
 $frame=Decode-Png (Read-ProcessIconPng $multiExe)
 Assert ($frame.PixelWidth -eq 256 -and $frame.PixelHeight -eq 256) 'largest embedded 256 pixel variant is selected'
 $converted=[Windows.Media.Imaging.FormatConvertedBitmap]::new($frame,[Windows.Media.PixelFormats]::Bgra32,$null,0)
 $pixel=New-Object byte[] 4;$converted.CopyPixels([Windows.Int32Rect]::new(0,0,1,1),$pixel,4,0)
 Assert ($pixel[3] -eq 0) 'transparent pixels remain transparent in saved PNG'
 $converted.CopyPixels([Windows.Int32Rect]::new(1,0,1,1),$pixel,4,0)
 Assert ($pixel[2] -eq 255 -and $pixel[1] -eq 0 -and $pixel[0] -eq 0 -and $pixel[3] -eq 255) 'selected image is real red 256 frame rather than enlarged green 32 frame'
 $smallIco=Join-Path $root 'Small.ico';$smallExe=Join-Path $root 'Small.exe'
 Write-Ico @((DibFrame 48)) $smallIco
 & $compiler /nologo /target:winexe "/win32icon:$smallIco" "/out:$smallExe" $source
 if($LASTEXITCODE -ne 0){throw 'DIB fixture compilation failed.'}
 $frame=Decode-Png (Read-ProcessIconPng $smallExe)
 Assert ($frame.PixelWidth -eq 48 -and $frame.PixelHeight -eq 48) 'legacy DIB icon is decoded at original size without false upscaling'
 for($i=0;$i -lt 20;$i++){$bytes=Read-ProcessIconPng $multiExe;Assert ((Decode-Png $bytes).PixelWidth -eq 256) 'repeated extraction preserves largest frame'}
 $failed=$false;try{$null=Read-ProcessIconPng (Join-Path $root 'missing.exe')}catch{$failed=$true}
 Assert $failed 'missing executable fails before any icon can be saved'
}finally{
 $absolute=[IO.Path]::GetFullPath($root)
 if($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $absolute -Leaf) -like 'ProcessIcons.Tests-*'){Remove-Item -LiteralPath $absolute -Recurse -Force}
}
Write-Output "PASS: $assertions process icon assertions (real PE resources, largest PNG frame, native DIB size, repeated extraction)."
