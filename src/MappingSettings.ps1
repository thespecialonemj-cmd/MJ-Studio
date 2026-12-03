function Initialize-MappingSettings($game) {
 if(!$game){return $false}
 $changed=$false
 $legacy=$game.PSObject.Properties['MappingHoldEnabled']
 foreach($row in $game.Mappings){
  if(!$row.PSObject.Properties['HoldEnabled']){
   $row | Add-Member -NotePropertyName HoldEnabled -NotePropertyValue ([bool]($legacy -and $legacy.Value))
   $changed=$true
  }
 }
 if(!$game.PSObject.Properties['MappingHoldMs']){$game | Add-Member -NotePropertyName MappingHoldMs -NotePropertyValue 300;$changed=$true}
 if($legacy){$game.PSObject.Properties.Remove('MappingHoldEnabled');$changed=$true}
 return $changed
}
function Read-MappingHoldMs($value) {
 $milliseconds=0
 if(![int]::TryParse(([string]$value).Trim(),[ref]$milliseconds) -or $milliseconds -lt 1 -or $milliseconds -gt 60000){throw 'Die Haltezeit muss eine ganze Zahl zwischen 1 und 60000 ms sein.'}
 return $milliseconds
}
