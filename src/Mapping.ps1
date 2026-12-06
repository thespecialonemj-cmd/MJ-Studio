. (Join-Path $PSScriptRoot 'MappingSettings.ps1')
. (Join-Path $PSScriptRoot 'GlobalMappings.ps1')
$script:mappingNativeSource=@'
namespace RecoilStudio {
 using System;
 using System.Collections.Generic;
 using System.Runtime.InteropServices;

 // The routing engine has no Windows dependency; tests supply a recording sink.
 public sealed class KeyMappingEngine {
  readonly Func<int,bool,bool> emit;
  readonly Func<long> clock;
  readonly Dictionary<int,int> rules=new Dictionary<int,int>();
  readonly Dictionary<int,int> held=new Dictionary<int,int>();
  readonly Dictionary<int,int> references=new Dictionary<int,int>();
  readonly HashSet<int> blocked=new HashSet<int>();
  readonly HashSet<int> physical=new HashSet<int>();
  sealed class Pending { public int Target,Original,Delay; public long Start; }
  readonly Dictionary<int,Pending> pending=new Dictionary<int,Pending>();
  readonly Dictionary<int,int> delays=new Dictionary<int,int>();
  sealed class Tap { public int Target; public long Until; }
  readonly List<Tap> taps=new List<Tap>();
  const int ComboFlag=262144;
  public static int CombinationOutput(int modifiers,int key){return ComboFlag|(modifiers<<8)|key;}
  int tapHoldMs;
  public bool HasRules { get { return rules.Count != 0; } }
  public bool HasActiveOutput { get { return held.Count>0 || pending.Count>0 || taps.Count>0; } }
  public KeyMappingEngine(Func<int,bool,bool> output):this(output,()=>System.Diagnostics.Stopwatch.GetTimestamp()*1000/System.Diagnostics.Stopwatch.Frequency) {}
  public KeyMappingEngine(Func<int,bool,bool> output,Func<long> time) {emit=output;clock=time;}
  public void SetRules(int[] inputs,int[] outputs){SetRules(inputs,outputs,0);}
  public void SetRules(int[] inputs,int[] outputs,int delay) {
   var durations=new int[inputs.Length];for(int i=0;i<durations.Length;i++)durations[i]=delay;
   SetRules(inputs,outputs,durations);
  }
  public void SetRules(int[] inputs,int[] outputs,int[] durations) {
   SetRules(inputs,outputs,durations,0);
  }
  public void SetRules(int[] inputs,int[] outputs,int[] durations,int minimumTapMs) {
   if(inputs.Length!=outputs.Length || inputs.Length!=durations.Length) throw new ArgumentException("Invalid mapping settings.");
   if(minimumTapMs<0 || minimumTapMs>1000)throw new ArgumentException("Invalid tap duration.");
   var next=new Dictionary<int,int>();
   for(int i=0;i<inputs.Length;i++) {
    if(inputs[i]==outputs[i] || inputs[i]==119 || outputs[i]==119 || ((outputs[i]&ComboFlag)!=0 && (outputs[i]&255)==119)) throw new ArgumentException("Invalid mapping.");
    if(durations[i]<0 || durations[i]>60000)throw new ArgumentException("Invalid delay.");
    next.Add(inputs[i],outputs[i]);
   }
   Reset();rules.Clear();delays.Clear();foreach(var pair in next)rules.Add(pair.Key,pair.Value);for(int i=0;i<inputs.Length;i++)delays.Add(inputs[i],durations[i]);
   tapHoldMs=minimumTapMs;
  }
  public bool IsPhysicalDown(int key){return physical.Contains(key);}
  public bool IsPhysicalModifierDown(int bit){
   return bit==1?(physical.Contains(16)||physical.Contains(160)||physical.Contains(161)):bit==2?(physical.Contains(17)||physical.Contains(162)||physical.Contains(163)):(physical.Contains(18)||physical.Contains(164)||physical.Contains(165));
  }
  int Modifiers(){return (IsPhysicalModifierDown(1)?1:0)|(IsPhysicalModifierDown(2)?2:0)|(IsPhysicalModifierDown(4)?4:0);}
  bool Acquire(int target){
   int count;references.TryGetValue(target,out count);
   if(count==0 && !physical.Contains(target) && !emit(target,true))return false;
   references[target]=count+1;return true;
  }
  void Release(int target){
   int count=references[target]-1;
   if(count==0){references.Remove(target);if(!physical.Contains(target))emit(target,false);}else references[target]=count;
  }
  int[] CombinationKeys(int target){
   var keys=new List<int>(4);
   if((target&(2<<8))!=0)keys.Add(162);
   if((target&(1<<8))!=0)keys.Add(160);
   if((target&(4<<8))!=0)keys.Add(164);
   keys.Add(target&255);
   return keys.ToArray();
  }
  bool AcquireOutput(int target){
   if((target&ComboFlag)==0)return Acquire(target);
   int[] keys=CombinationKeys(target);
   for(int i=0;i<keys.Length;i++){
    if(Acquire(keys[i]))continue;
    for(int j=i-1;j>=0;j--)Release(keys[j]);
    return false;
   }
   return true;
  }
  void ReleaseOutput(int target){
   if((target&ComboFlag)==0){Release(target);return;}
   int[] keys=CombinationKeys(target);
   for(int i=keys.Length-1;i>=0;i--)Release(keys[i]);
  }
  void Pulse(int target){
   if(!AcquireOutput(target))return;
   if(tapHoldMs>0)taps.Add(new Tap{Target=target,Until=clock()+tapHoldMs});else ReleaseOutput(target);
  }
  public void Reset(){
   foreach(int target in held.Values)ReleaseOutput(target);
   foreach(Tap tap in taps)ReleaseOutput(tap.Target);
   foreach(var pair in held)blocked.Add(pair.Key);
   foreach(var pair in pending)blocked.Add(pair.Key);
   held.Clear();pending.Clear();references.Clear();taps.Clear();
  }
  public void Tick(bool allowed){
   if(!allowed){if(HasActiveOutput)Reset();return;}
   if(taps.Count==0 && pending.Count==0)return;
   long now=clock();
   foreach(Tap tap in new List<Tap>(taps))if(now>=tap.Until){taps.Remove(tap);ReleaseOutput(tap.Target);}
   foreach(int key in new List<int>(pending.Keys)){
    Pending item=pending[key];
    if(now-item.Start<item.Delay)continue;
    pending.Remove(key);
    // One pulse per physical press; repeats stay blocked until release.
    blocked.Add(key);Pulse(item.Target);
   }
  }
  public bool ObserveInactive(int key,bool down){
   // Preserve physical state across configuration changes and consume releases
   // for keys whose original down event was suppressed by an earlier mapping.
   if(blocked.Contains(key)){if(!down)blocked.Remove(key);return true;}
   if(down)physical.Add(key);else physical.Remove(key);
   return false;
  }
  public bool Handle(int key,bool down,bool injected,bool allowed){
   if(injected)return false;
   Tick(allowed);
   if(!allowed)return ObserveInactive(key,down);
   if(blocked.Contains(key)){if(!down)blocked.Remove(key);return true;}
   Pending item;
   if(pending.TryGetValue(key,out item)){
    if(!down){pending.Remove(key);Pulse(item.Original);}
    return true;
   }
   int target;
   if(held.TryGetValue(key,out target)){
    if(down){if((target&ComboFlag)==0 && target!=1 && target!=2 && target!=4 && target!=5 && target!=6)emit(target,true);}
    else{held.Remove(key);ReleaseOutput(target);}
    return true;
   }
   if(!down){physical.Remove(key);return references.ContainsKey(key);}
   if(physical.Contains(key))return false;
   int source=key,mods=Modifiers();
   if(mods!=0 && rules.ContainsKey(65536|(mods<<8)|key))source=65536|(mods<<8)|key;
   if(rules.TryGetValue(source,out target)){
    if(delays[source]>0){pending.Add(key,new Pending{Target=target,Original=source,Start=clock(),Delay=delays[source]});return true;}
    if(!AcquireOutput(target)){physical.Add(key);return false;}
    held.Add(key,target);return true;
   }
   physical.Add(key);return false;
  }
 }

 public static class GameProcess {
  public static void WriteIcon(string path,byte[] bytes){
   string folder=System.IO.Path.GetDirectoryName(path);System.IO.Directory.CreateDirectory(folder);
   string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
   try{System.IO.File.WriteAllBytes(temp,bytes);if(System.IO.File.Exists(path))System.IO.File.Replace(temp,path,null);else System.IO.File.Move(temp,path);}
   finally{if(System.IO.File.Exists(temp))System.IO.File.Delete(temp);}
  }
  [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,uint id);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool QueryFullProcessImageName(IntPtr process,uint flags,System.Text.StringBuilder name,ref uint size);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint process);
  public static string ImagePath(uint id){
   IntPtr handle=OpenProcess(0x1000,false,id);if(handle==IntPtr.Zero)return "";
   try{var name=new System.Text.StringBuilder(32768);uint size=32768;return QueryFullProcessImageName(handle,0,name,ref size)?name.ToString():"";}finally{CloseHandle(handle);}
  }
  public static bool PathsMatch(string configured,string actual){
   if(string.IsNullOrWhiteSpace(configured)||string.IsNullOrWhiteSpace(actual))return false;
   try{return System.IO.Path.IsPathRooted(configured)&&System.IO.Path.IsPathRooted(actual)&&string.Equals(System.IO.Path.GetFullPath(configured),System.IO.Path.GetFullPath(actual),StringComparison.OrdinalIgnoreCase);}catch{return false;}
  }
  public static bool IsForeground(string configured){
   if(string.IsNullOrWhiteSpace(configured))return false;
   IntPtr window=GetForegroundWindow();uint id;GetWindowThreadProcessId(window,out id);
   return window!=IntPtr.Zero&&id!=(uint)System.Diagnostics.Process.GetCurrentProcess().Id&&PathsMatch(configured,ImagePath(id));
  }
 }
 public sealed class MappingKeyChoice {
  public string Key { get; private set; }
  public string Label { get; private set; }
  public string Caption { get; private set; }
  public MappingKeyChoice(string key,string label,string caption){
   Key=key;Label=label;Caption=caption;
  }
 }
 public static class KeyboardMapping {
  [StructLayout(LayoutKind.Sequential)] public struct KeyboardInput { public ushort Key,Scan; public uint Flags,Time; public UIntPtr Extra; }
  [StructLayout(LayoutKind.Sequential)] public struct MouseInput { public int X,Y; public uint Data,Flags,Time; public UIntPtr Extra; }
  [StructLayout(LayoutKind.Explicit)] public struct InputData { [FieldOffset(0)] public KeyboardInput Keyboard; [FieldOffset(0)] public MouseInput Mouse; }
  [StructLayout(LayoutKind.Sequential)] public struct Input { public uint Type; public InputData Data; }
  [DllImport("user32.dll",SetLastError=true)] static extern uint SendInput(uint count,Input[] inputs,int size);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint process);
  [DllImport("user32.dll")] static extern short VkKeyScanEx(char character,IntPtr layout);
  [DllImport("user32.dll")] static extern uint MapVirtualKeyEx(uint key,uint type,IntPtr layout);
  [DllImport("user32.dll",ExactSpelling=true)] static extern uint MapVirtualKeyExW(uint key,uint type,IntPtr layout);
  [DllImport("user32.dll")] static extern IntPtr GetKeyboardLayout(uint thread);
  static readonly KeyMappingEngine engine=new KeyMappingEngine(SendKey);
  static readonly Dictionary<int,int> symbolCharacters=new Dictionary<int,int>();
  static readonly Dictionary<int,Input> heldInputs=new Dictionary<int,Input>();
  static readonly uint processId=(uint)System.Diagnostics.Process.GetCurrentProcess().Id;
  static IntPtr ownWindow,foreground;
  static bool enabled;
  static string gamePath="";
  public static string LastError="";
  public static int UnicodeKey(char value){return 131072|value;}
  public static string OemKeyLabel(int key){
   // MAPVK_VK_TO_CHAR returns the unshifted character and flags dead keys in the high bit.
   char character=(char)(MapVirtualKeyExW((uint)key,2,GetKeyboardLayout(0))&65535u);
   if(char.IsControl(character)||char.IsWhiteSpace(character))return "Taste 0x"+key.ToString("X2");
   return character.ToString();
  }
  public static int SymbolKey(char character){
   int scan=VkKeyScanEx(character,GetKeyboardLayout(0));if(scan<0)return -1;
   int mods=(scan>>8)&7,key=scan&255;
   int token=mods==0?key:65536|(mods<<8)|key;
   if(mods!=0)symbolCharacters[token]=character;
   return token;
  }
  public static Input CreateInput(int key,bool down){
   Input input=new Input();
   if((key&131072)!=0){
    input.Type=1;input.Data.Keyboard.Scan=(ushort)(key&65535);input.Data.Keyboard.Flags=4u|(down?0u:2u);return input;
   }
   if(key==1 || key==2 || key==4 || key==5 || key==6){
    input.Type=0;input.Data.Mouse.Flags=key==1?(down?2u:4u):key==2?(down?8u:16u):key==4?(down?32u:64u):(down?128u:256u);
    if(key==5 || key==6)input.Data.Mouse.Data=key==5?1u:2u;
   }else{
    uint process;uint thread=GetWindowThreadProcessId(GetForegroundWindow(),out process);
    uint scan=MapVirtualKeyEx((uint)key,4,GetKeyboardLayout(thread));
    input.Type=1;input.Data.Keyboard.Flags=down?0u:2u;
    if(scan!=0 && key!=19){
     input.Data.Keyboard.Scan=(ushort)(scan&255);input.Data.Keyboard.Flags|=8u;
     if((scan&65280)==57344)input.Data.Keyboard.Flags|=1u;
    }else{input.Data.Keyboard.Key=(ushort)key;}
   }
   return input;
  }
  static bool SendKey(int key,bool down){
   if((key&65536)!=0){
    int character;
    if(!symbolCharacters.TryGetValue(key,out character)){LastError="Sonderzeichen konnte nicht direkt aufgelöst werden.";return false;}
    key=UnicodeKey((char)character);
   }
   Input input;
   if(heldInputs.TryGetValue(key,out input)){
    if(input.Type==0)input=CreateInput(key,down);
    else if(!down)input.Data.Keyboard.Flags|=2u;
   }else{input=CreateInput(key,down);}
   if(SendInput(1,new Input[]{input},Marshal.SizeOf(typeof(Input)))==1){
    if(down)heldInputs[key]=input;else heldInputs.Remove(key);
    return true;
   }
   LastError="Windows hat die Eingabeausgabe abgelehnt ("+Marshal.GetLastWin32Error()+").";return false;
  }
  public static void Configure(int[] inputs,int[] outputs){engine.SetRules(inputs,outputs,new int[inputs.Length],50);LastError="";}
  public static void Configure(int[] inputs,int[] outputs,int[] delays){engine.SetRules(inputs,outputs,delays,50);LastError="";}
  public static void Configure(int[] inputs,int[] outputs,int delay){var delays=new int[inputs.Length];for(int i=0;i<delays.Length;i++)delays[i]=delay;Configure(inputs,outputs,delays);}
  public static bool HasRules { get { return engine.HasRules; } }
  public static void SetContext(IntPtr window,bool active){ownWindow=window;if(enabled && !active)engine.Reset();enabled=active;Tick();}
  public static void SetGameProcess(string path){path=path??"";if(!string.Equals(gamePath,path,StringComparison.OrdinalIgnoreCase)){engine.Reset();gamePath=path;}}
  public static bool IsGameForeground(){return GameProcess.IsForeground(gamePath);}
  static bool UpdateForeground(){
   IntPtr current=GetForegroundWindow();if(current!=foreground){engine.Reset();foreground=current;}
   if(ownWindow==IntPtr.Zero || current==IntPtr.Zero)return false;
   uint process;GetWindowThreadProcessId(foreground,out process);
   return process!=processId && GameProcess.IsForeground(gamePath);
  }
  public static void Tick(){
   if(enabled && engine.HasActiveOutput)engine.Tick(UpdateForeground());
  }
  public static bool Handle(int key,int message,int flags){
   if((flags&16)!=0)return false;
   bool down=message==256 || message==260;if(!down && message!=257 && message!=261)return false;
   return HandleButton(key,down,false);
  }
  public static bool HandleButton(int key,bool down,bool injected){
   if(injected)return false;
   if(!enabled || !HasRules)return engine.ObserveInactive(key,down);
   return engine.Handle(key,down,false,UpdateForeground());
  }
  public static void Stop(){enabled=false;engine.Reset();}
 }

}
'@

function Initialize-MappingKeys {
 $script:mappingKeyMap=$script:keyMap.Clone()
 $script:mappingOutputMap=$script:keyMap.Clone()
 foreach($character in '!"#$%&''()*+,-./:;<=>?@[\]^_`{|}~§°€ß'.ToCharArray()){
  $token=[RecoilStudio.KeyboardMapping]::SymbolKey($character)
  if($token -ge 0){$script:mappingKeyMap[[string]$character]=$token}
  $script:mappingOutputMap[[string]$character]=[RecoilStudio.KeyboardMapping]::UnicodeKey($character)
 }
}
function Get-MappingOutputCode([string]$key,[switch]$AllowCombinations) {
 if ($script:mappingOutputMap.ContainsKey($key)) { return [int]$script:mappingOutputMap[$key] }
 if (!$AllowCombinations -or $key -notmatch '^(?:(Ctrl|Shift|Alt)\s*\+\s*)+[^+]+$') {
  throw 'Bitte eine gültige Ausgabetaste auswählen.'
 }
 $keys=$key -split '\s*\+\s*'
 $main=[int]$script:keyMap[$keys[-1]]
 if ($main -eq 119) { throw 'F8 bleibt für die Kalibrierung reserviert.' }
 if (!$main -or $main -in @(1,2,4,5,6,16,17,18,91,92,160,161,162,163,164,165)) {
  throw 'Eine Tastenkombination braucht Strg, Umschalt oder Alt und eine weitere Tastaturtaste.'
 }
 $mods=0
 foreach ($part in $keys[0..($keys.Count-2)]) {
  $mods=$mods -bor @{Shift=1;Ctrl=2;Alt=4}[$part]
 }
 return [RecoilStudio.KeyMappingEngine]::CombinationOutput($mods,$main)
}
function Get-MappingCombinationLabel([string]$key) {
 $parts=$key -split '\s*\+\s*'
 $labels=foreach ($part in $parts) {
  switch ($part) {
   Ctrl { 'Strg' }
   Shift { 'Umschalt' }
   default { Get-KeyDisplayName $part }
  }
 }
 return ($labels -join ' + ')
}
function Update-MappingRowOutputChoices($row) {
 $choices=$window.Resources['MappingOutputKeys']
 if ($row.Output -and !$script:mappingOutputMap.ContainsKey([string]$row.Output)) {
  $label=Get-MappingCombinationLabel $row.Output
  $choices=@($choices)+@([RecoilStudio.MappingKeyChoice]::new($row.Output,$label,$label))
 }
 $row.OutputChoices=$choices
}
function New-MappingRow($inputKey,$outputKey,$enabled,$holdEnabled) {
 $row=[pscustomobject]@{Input=$inputKey;Output=$outputKey;Enabled=[bool]$enabled;HoldEnabled=[bool]$holdEnabled;OutputChoices=$null}
 Update-MappingRowOutputChoices $row
 return $row
}
function Read-MappingRows($rows,[switch]$AllowCombinations) {
 $result=@(); $sources=@{}
 foreach ($row in $rows) {
  $inputKey=([string]$row.Input).Trim(); $outputKey=([string]$row.Output).Trim()
  if (!$inputKey -or !$outputKey) { continue }
  if (!$script:mappingKeyMap.ContainsKey($inputKey)) { throw 'Bitte eine gültige Eingabetaste auswählen.' }
  $outputCode=Get-MappingOutputCode $outputKey -AllowCombinations:$AllowCombinations
  if ($inputKey -eq 'F8' -or $outputKey -eq 'F8') { throw 'F8 bleibt für die Kalibrierung reserviert.' }
  if ($inputKey -eq $outputKey -or $script:mappingKeyMap[$inputKey] -eq $outputCode) { throw 'Eingabe und Ausgabe müssen unterschiedlich sein.' }
  if ($row.Enabled) {
   if ($sources.ContainsKey($script:mappingKeyMap[$inputKey])) { throw "Die Eingabe $(Get-KeyDisplayName $inputKey) ist mehrfach aktiv zugeordnet." }
   $sources[$script:mappingKeyMap[$inputKey]]=$true
  }
  $result+=@([pscustomobject]@{ Input=$inputKey; Output=$outputKey; Enabled=[bool]$row.Enabled; HoldEnabled=[bool]$row.HoldEnabled })
 }
 return ,$result
}
function Apply-GameMapping {
 $game=Current-Game;$null=Initialize-MappingSettings $game
 $inputs=[Collections.Generic.List[int]]::new(); $outputs=[Collections.Generic.List[int]]::new(); $durations=[Collections.Generic.List[int]]::new()
 Initialize-GlobalMappingSettings $script:state
 $script:mappingIncludesGame=[bool]$ProfilesTab.IsSelected
 $gameRows=if($script:mappingIncludesGame){$game.Mappings}else{@()}
 $effective=Get-EffectiveMappings $script:state.GlobalMappings $gameRows $script:state.GlobalMappingHoldMs $game.MappingHoldMs
 foreach ($row in $effective) {

  $source=[int]$script:mappingKeyMap[$row.Input]; $target=Get-MappingOutputCode $row.Output -AllowCombinations
  if ($target -eq 16) { $target=160 }; if ($target -eq 17) { $target=162 }; if ($target -eq 18) { $target=164 }
  $keys=switch ($source) { 16 { @(160,161) }; 17 { @(162,163) }; 18 { @(164,165) }; default { @($source) } }
  foreach ($key in $keys) { $inputs.Add($key); $outputs.Add($target); $durations.Add($row.DelayMs) }
 }
 [RecoilStudio.KeyboardMapping]::Configure($inputs.ToArray(),$outputs.ToArray(),$durations.ToArray())
 Update-MappingContext
}
function Update-MappingContext($game=(Current-Game)) {
 [RecoilStudio.KeyboardMapping]::SetGameProcess([string]$game.ProcessPath)
 if($null -ne $script:mappingIncludesGame -and $script:mappingIncludesGame -ne [bool]$ProfilesTab.IsSelected){Apply-GameMapping;return}
 if (![RecoilStudio.KeyboardMapping]::HasRules) { return }
 $handle=[Windows.Interop.WindowInteropHelper]::new($window).Handle
 $calibrationActive=$ProfilesTab.IsSelected -and $CalibrationTab.IsSelected
 $invalid=$script:globalMappingInvalid -or ($ProfilesTab.IsSelected -and $script:mappingInvalid)
 [RecoilStudio.KeyboardMapping]::SetContext($handle, [bool](!$calibrationActive -and !$script:measuring -and !$invalid -and !$script:capturingHotkey))
}
function Refresh-Mapping {
 $game=Current-Game
 $null=Initialize-MappingSettings $game
 if($game -and !$game.PSObject.Properties['Mappings']) {$game | Add-Member -NotePropertyName Mappings -NotePropertyValue @()}
 $script:loadingMapping=$true
 try {
  Set-MappingRowEditor $MappingTable $null
  $script:mappingRows.Clear()
  $MappingHoldInput.Text=[string]$game.MappingHoldMs
  $MappingHoldInput.IsEnabled=$null -ne $game
  foreach ($row in $game.Mappings) { $script:mappingRows.Add((New-MappingRow $row.Input $row.Output $row.Enabled $row.HoldEnabled)) }
  $script:mappingInvalid=$false
  $MappingTitle.Text=if ($game) { 'Mapping für '+$game.Name } else { 'Lege links über das Plus dein erstes Spiel an.' }
  $MappingStatus.Text='Änderungen werden automatisch gespeichert.'; $MappingStatus.Foreground='#92A4BD'
 } finally { $script:loadingMapping=$false }
 Apply-GameMapping
}
function Save-MappingRows {
 $g=Current-Game
 $null=Read-MappingHoldMs $MappingHoldInput.Text
 $parsed=Read-MappingRows $script:mappingRows -AllowCombinations
 $previous=$g.Mappings; $g.Mappings=$parsed
 try { Save-State } catch { $g.Mappings=$previous; throw }
 $script:mappingInvalid=$false
 Apply-GameMapping
 $incomplete=@($script:mappingRows | Where-Object { !$_.Input -or !$_.Output }).Count
 $MappingStatus.Text=if ($incomplete) { 'Bitte für die neue Zeile Eingabe und Ausgabe auswählen.' } else { 'Automatisch gespeichert · '+(Get-Date -Format 'HH:mm:ss') }
 $MappingStatus.Foreground='#66E0C2'
}
function Try-SaveMapping {
 try { Save-MappingRows } catch {
  $script:mappingInvalid=$true; [RecoilStudio.KeyboardMapping]::Stop()
  $MappingStatus.Text='Mapping pausiert: '+$_.Exception.Message; $MappingStatus.Foreground='#F4C77D'
 }
}
function New-MappingKeyChoices($keyMap) {
 foreach($key in ($keyMap.Keys | Where-Object { $_ -ne 'F8' } | Sort-Object)){
  $label=Get-KeyDisplayName $key
  $caption=if($label -ne $key -and $keyMap.ContainsKey($label)){"$label · Taste"}else{$label}
  [RecoilStudio.MappingKeyChoice]::new($key,$label,$caption)
 }
}
function Refresh-MappingKeyChoices {
 $previousGameLoading=$script:loadingMapping
 $previousGlobalLoading=$script:loadingGlobalMapping
 $script:loadingMapping=$true
 $script:loadingGlobalMapping=$true
 try {
  $window.Resources['MappingInputKeys']=@(New-MappingKeyChoices $script:mappingKeyMap)
  $window.Resources['MappingOutputKeys']=@(New-MappingKeyChoices $script:mappingOutputMap)
  foreach($table in $MappingTable,$GlobalMappingTable){
   if($table.Items.Count -eq 0){continue}
   $selected=$table.SelectedItem
   foreach ($row in $table.Items) { Update-MappingRowOutputChoices $row }
   $table.Items.Refresh()
   $table.SelectedItem=$selected
  }
 } finally {
  $script:loadingMapping=$previousGameLoading
  $script:loadingGlobalMapping=$previousGlobalLoading
 }
}
function Initialize-MappingUI {
 Initialize-MappingKeys
 $script:mappingRows=[Collections.ObjectModel.ObservableCollection[object]]::new()
 $script:loadingMapping=$false; $script:mappingInvalid=$false
 $window.Resources['MappingKeys']=@($script:mappingKeyMap.Keys | Where-Object { $_ -ne 'F8' } | Sort-Object)
 Refresh-MappingKeyChoices
 $MappingHoldInput.Add_TextChanged({Save-MappingHoldSettings})
 $MappingTable.ItemsSource=$script:mappingRows
 $OpenMapping.Add_Click({ Commit-CurveTable; Stop-Recoil; $script:recoilLatched=$true; $GameTabs.SelectedItem=$MappingTab; Refresh-Mapping })
 $BackFromMapping.Add_Click({ $GameTabs.SelectedItem=$RecoilTab })
 $AddMapping.Add_Click({
  $item=New-MappingRow '' '' $true $false
  $script:mappingRows.Add($item)
  Set-MappingRowEditor $MappingTable $item
  $MappingStatus.Text='Eingabe und Ausgabe auswählen, z. B. G → H.'
 })
 $DeleteMapping.Add_Click({
  $index=$MappingTable.SelectedIndex
  if($index -ge 0){
   if([object]::ReferenceEquals($MappingTable.SelectedItem,$MappingTable.Resources['EditingMapping'])){Set-MappingRowEditor $MappingTable $null}
   $script:mappingRows.RemoveAt($index);Try-SaveMapping
  }
 })
 Connect-MappingTable $MappingTable
 Initialize-GlobalMappingUI
}
function Save-MappingHoldSettings {
 if($script:loadingMapping){return}
 $game=Current-Game;if(!$game){return}
 $null=Initialize-MappingSettings $game
 try{
  $duration=Read-MappingHoldMs $MappingHoldInput.Text
  $null=Read-MappingRows $script:mappingRows -AllowCombinations
  $previousMs=$game.MappingHoldMs
  $game.MappingHoldMs=$duration
  try{Save-State}catch{$game.MappingHoldMs=$previousMs;throw}
  $script:mappingInvalid=$false;Apply-GameMapping
  $MappingStatus.Text='Haltezeit für alle Zuordnungen dieses Spiels gespeichert.';$MappingStatus.Foreground='#66E0C2'
 }catch{
  $script:mappingInvalid=$true;[RecoilStudio.KeyboardMapping]::Stop()
  $MappingStatus.Text='Mapping pausiert: '+$_.Exception.Message;$MappingStatus.Foreground='#F4C77D'
 }
}
