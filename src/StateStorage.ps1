if(!('RecoilStudio.StateFiles' -as [type])) {
 Add-Type -TypeDefinition @'
namespace RecoilStudio {
 using System;
 using System.IO;
 using System.Text;
 using System.Threading;
 public static class StateFiles {
  static T Retry<T>(Func<T> operation) {
   for(int attempt=0;;attempt++) {
    try{return operation();}
    catch(IOException error){
     int code=error.HResult&65535;
     if((code!=32 && code!=33) || attempt>=12)throw;
     Thread.Sleep(Math.Min(100,20*(attempt+1)));
    }
   }
  }
  static FileStream Lock(string directory){
   Directory.CreateDirectory(directory);
   return Retry(()=>new FileStream(Path.Combine(directory,".state-write.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None));
  }
  public static string ReadText(string path){return Retry(()=>File.ReadAllText(path,Encoding.UTF8));}
  static bool Same(string path,string text){return File.Exists(path) && ReadText(path)==text;}
  static string Stage(string path,string text){
   string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
   byte[] data=new UTF8Encoding(true).GetBytes(text),preamble=new UTF8Encoding(true).GetPreamble();
   using(var stream=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
    stream.Write(preamble,0,preamble.Length);stream.Write(data,0,data.Length);stream.Flush(true);
   }
   return temp;
  }
  static void Commit(string temp,string path){
   Retry(()=>{if(File.Exists(path))File.Replace(temp,path,path+".bak");else File.Move(temp,path);return true;});
  }
  public static void WriteJson(string path,string text){
   using(Lock(Path.GetDirectoryName(path))){if(Same(path,text))return;Commit(Stage(path,text),path);}
  }
  public static void SavePair(string libraryPath,string library,string profilesPath,string profiles){
   using(Lock(Path.GetDirectoryName(libraryPath))){
    string previousLibrary=File.Exists(libraryPath)?ReadText(libraryPath):null;
    bool libraryChanged=previousLibrary!=library,profilesChanged=!Same(profilesPath,profiles);
    // Prepare both complete files before replacing either destination.
    string libraryTemp=libraryChanged?Stage(libraryPath,library):null;
    string profilesTemp=profilesChanged?Stage(profilesPath,profiles):null;
    if(libraryChanged)Commit(libraryTemp,libraryPath);
    try{if(profilesChanged)Commit(profilesTemp,profilesPath);}
    catch(Exception saveError){
     if(libraryChanged && previousLibrary!=null){
      try{Commit(Stage(libraryPath,previousLibrary),libraryPath);}
      catch(Exception rollbackError){throw new AggregateException("Speichern und Wiederherstellen fehlgeschlagen; Konfigurationsdateien und Sicherungen bleiben erhalten.",saveError,rollbackError);}
     }
     throw;
    }
   }
  }
 }
}
'@
}
function Restore-MissingStateFile([string]$path,[string]$kind) {
 if(Test-Path -LiteralPath $path){return}
 $directory=Split-Path $path -Parent
 if(!(Test-Path -LiteralPath $directory)){return}
 $name=Split-Path $path -Leaf
 $candidates=@()
 if(Test-Path -LiteralPath ($path+'.tmp')){$candidates+=Get-Item -LiteralPath ($path+'.tmp')}
 $candidates+=@(Get-ChildItem -LiteralPath $directory -File -Filter ($name+'.*.tmp') | Sort-Object LastWriteTimeUtc -Descending)
 if(Test-Path -LiteralPath ($path+'.bak')){$candidates+=Get-Item -LiteralPath ($path+'.bak')}
 if(!$candidates.Count){return}
 foreach($candidate in $candidates){
  $text=[RecoilStudio.StateFiles]::ReadText($candidate.FullName)
  try{
   $document=ConvertFrom-Json -InputObject $text -ErrorAction Stop
   $valid=if($kind -eq 'Calibration'){$document.Version -eq 1 -and $null -ne $document.Calibrations}else{$document.Version -in @(1,2,3,4) -and ($null -ne $document.Profiles -or $null -ne $document.Games)}
   if(!$valid){continue}
  }catch{continue}
  # Copy through a fresh atomic write; preserve the recovery source itself.
  [RecoilStudio.StateFiles]::WriteJson($path,$text)
  return
 }
 throw "Die Datei $name fehlt. Vorhandene temporäre Dateien oder Sicherungen konnten nicht als gültige Daten gelesen werden. Die Dateien wurden nicht überschrieben."
}
