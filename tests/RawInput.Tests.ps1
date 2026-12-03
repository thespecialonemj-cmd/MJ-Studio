$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
. (Join-Path $repo 'src\Mapping.ps1')
$app=Get-Content (Join-Path $repo 'src\App.ps1') -Raw -Encoding UTF8
$match=[regex]::Match($app,"(?s)\`$nativeSource=@'\r?\n(.*?)\r?\n'@")
if(!$match.Success){throw 'Native input source missing.'}
$references=@('System.dll','System.Core.dll',[Windows.Interop.HwndSource].Assembly.Location,[Windows.Threading.Dispatcher].Assembly.Location)
Add-Type -TypeDefinition ($match.Groups[1].Value+$script:mappingNativeSource) -ReferencedAssemblies $references
$helper=@'
using System;
using System.Reflection;
using System.Threading;
using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Management.Automation.Runspaces;
public static class RawInputRegression {
 [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr window,int message,IntPtr wparam,IntPtr lparam);
 public static int Exercise(Type native){
  Exception failure=null;int messages=0;
  Thread thread=new Thread(()=>{
   var previous=Runspace.DefaultRunspace;
   Runspace.DefaultRunspace=null;
   try{
    for(int cycle=0;cycle<20;cycle++){
     var options=new HwndSourceParameters("RawInput regression"){Width=1,Height=1,WindowStyle=0};
     using(var source=new HwndSource(options)){
       if(!(bool)native.GetMethod("StartRawInput").Invoke(null,new object[]{source.Handle}))throw new Exception("Raw input registration failed.");
       native.GetMethod("SetRawMeasurement").Invoke(null,new object[]{true});
       for(int i=0;i<100;i++){
        SendMessage(source.Handle,0,IntPtr.Zero,IntPtr.Zero);
        SendMessage(source.Handle,255,IntPtr.Zero,IntPtr.Zero);messages+=2;
       }
       native.GetMethod("SetRawMeasurement").Invoke(null,new object[]{false});
       long[] delta=(long[])native.GetMethod("DrainRawDelta").Invoke(null,null);
       if(delta[0]!=0 || delta[1]!=0)throw new Exception("Unconfigured game must not collect movement.");
       if(!string.IsNullOrEmpty((string)native.GetField("RawInputError").GetValue(null)))throw new Exception("Native callback reported an error.");
       if(cycle%2==0)native.GetMethod("StopRawInput").Invoke(null,null);
       // Alternate between explicit detach and native window disposal first.
     }
     native.GetMethod("StopRawInput").Invoke(null,null);
    }
   }catch(Exception error){failure=error;}
   finally{native.GetMethod("StopRawInput").Invoke(null,null);System.Windows.Threading.Dispatcher.CurrentDispatcher.InvokeShutdown();Runspace.DefaultRunspace=previous;}
  });
  thread.SetApartmentState(ApartmentState.STA);thread.IsBackground=true;thread.Start();
  if(!thread.Join(20000))throw new Exception("Raw input regression timed out.");
  if(failure!=null)throw new Exception("Raw input callback regression failed.",failure);
  return messages;
 }
}
'@
Add-Type -TypeDefinition $helper -ReferencedAssemblies ($references+@([System.Management.Automation.PowerShell].Assembly.Location))
$messages=[RawInputRegression]::Exercise([MouseNative])
if($messages -ne 4000){throw 'Not all messages processed.'}
[MouseNative]::SetRawMeasurement($false)
$delta=[MouseNative]::DrainRawDelta()
if($delta[0] -ne 0 -or $delta[1] -ne 0){throw 'Stopped measurement retained movement.'}
Write-Output "PASS: $messages window messages on an STA thread without PowerShell context, 20 register/dispose cycles, clean measurement shutdown."
