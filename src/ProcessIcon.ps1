if(!('RecoilStudio.IconResources' -as [type])) {
 Add-Type -TypeDefinition @'
namespace RecoilStudio {
 using System;
 using System.IO;
 using System.Runtime.InteropServices;
 public static class IconResources {
  [UnmanagedFunctionPointer(CallingConvention.Winapi)] delegate bool ResourceName(IntPtr module,IntPtr type,IntPtr name,IntPtr data);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr LoadLibraryEx(string path,IntPtr file,uint flags);
  [DllImport("kernel32.dll")] static extern bool FreeLibrary(IntPtr module);
  [DllImport("kernel32.dll",EntryPoint="EnumResourceNamesW",SetLastError=true)] static extern bool EnumResourceNames(IntPtr module,IntPtr type,ResourceName callback,IntPtr data);
  [DllImport("kernel32.dll",EntryPoint="FindResourceW",SetLastError=true)] static extern IntPtr FindResource(IntPtr module,IntPtr name,IntPtr type);
  [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr LoadResource(IntPtr module,IntPtr resource);
  [DllImport("kernel32.dll")] static extern IntPtr LockResource(IntPtr resource);
  [DllImport("kernel32.dll")] static extern uint SizeofResource(IntPtr module,IntPtr resource);
  static byte[] ReadResource(IntPtr module,IntPtr name,int type){
   IntPtr resource=FindResource(module,name,new IntPtr(type));
   if(resource==IntPtr.Zero)throw new InvalidDataException("Icon-Ressource fehlt.");
   uint length=SizeofResource(module,resource);
   if(length==0||length>32*1024*1024)throw new InvalidDataException("Ungültige Icon-Ressource.");
   IntPtr pointer=LockResource(LoadResource(module,resource));
   if(pointer==IntPtr.Zero)throw new InvalidDataException("Icon-Ressource ist nicht lesbar.");
   var bytes=new byte[(int)length];Marshal.Copy(pointer,bytes,0,bytes.Length);return bytes;
  }
  public static byte[] ReadLargest(string path){
   // Resource-only mapping: never execute code from the selected application.
   IntPtr module=LoadLibraryEx(Path.GetFullPath(path),IntPtr.Zero,0x22);
   if(module==IntPtr.Zero)throw new IOException("Prozessdatei kann nicht gelesen werden.",new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()));
   try{
    byte[] result=null;Exception failure=null;
    ResourceName callback=(m,t,n,d)=>{
     // This callback remains C#; it does not depend on a PowerShell runspace.
     try{
      byte[] group=ReadResource(m,n,14);
      if(group.Length<6||BitConverter.ToUInt16(group,2)!=1)throw new InvalidDataException("Ungültige Icongruppe.");
      int count=BitConverter.ToUInt16(group,4),best=-1,area=-1,depth=-1;
      if(count<1||6+count*14>group.Length)throw new InvalidDataException("Unvollständige Icongruppe.");
      for(int i=0;i<count;i++){
       int offset=6+i*14,width=group[offset]==0?256:group[offset],height=group[offset+1]==0?256:group[offset+1];
       int candidate=width*height,bits=BitConverter.ToUInt16(group,offset+6);
       if(candidate>area||(candidate==area&&bits>depth)){best=offset;area=candidate;depth=bits;}
      }
      byte[] image=ReadResource(m,new IntPtr(BitConverter.ToUInt16(group,best+12)),3);
      if(image.Length>=8&&image[0]==137&&image[1]==80&&image[2]==78&&image[3]==71&&image[4]==13&&image[5]==10&&image[6]==26&&image[7]==10){result=image;}
      else{
       // Wrap the selected DIB frame in a one-frame ICO for the WPF decoder.
       result=new byte[22+image.Length];result[2]=1;result[4]=1;
       Array.Copy(group,best,result,6,8);Array.Copy(BitConverter.GetBytes(image.Length),0,result,14,4);result[18]=22;
       Array.Copy(image,0,result,22,image.Length);
      }
     }catch(Exception error){failure=error;}
     return false; // Use the application's primary icon group, as before.
    };
    EnumResourceNames(module,new IntPtr(14),callback,IntPtr.Zero);GC.KeepAlive(callback);
    if(failure!=null)throw new InvalidDataException("Prozess-Icon kann nicht gelesen werden.",failure);
    return result;
   }finally{FreeLibrary(module);}
  }
 }
}
'@
}
function Read-ProcessIconPng([string]$path) {
 $bytes=[RecoilStudio.IconResources]::ReadLargest($path)
 if($bytes){
  $inputStream=[IO.MemoryStream]::new($bytes,$false)
  try{
   $frame=[Windows.Media.Imaging.BitmapFrame]::Create($inputStream,[Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,[Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
   $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add($frame)
   $outputStream=[IO.MemoryStream]::new();try{$encoder.Save($outputStream);return ,$outputStream.ToArray()}finally{$outputStream.Dispose()}
  }finally{$inputStream.Dispose()}
 }
 # Some applications expose no embedded icon group. Keep the previous Windows
 # associated-icon fallback rather than failing a previously supported program.
 Add-Type -AssemblyName System.Drawing
 $icon=[Drawing.Icon]::ExtractAssociatedIcon($path)
 if(!$icon){throw 'Der Prozess enthält kein auslesbares Icon. Bitte ein Bild hochladen.'}
 try{$bitmap=$icon.ToBitmap();try{
  $stream=[IO.MemoryStream]::new();try{$bitmap.Save($stream,[Drawing.Imaging.ImageFormat]::Png);return ,$stream.ToArray()}finally{$stream.Dispose()}
 }finally{$bitmap.Dispose()}}finally{$icon.Dispose()}
}
