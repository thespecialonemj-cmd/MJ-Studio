function Clear-LegacyGameIcons($document) {
 $changed=$false
 foreach($game in $document.Games){
  if(([string]$game.Icon).Replace('\','/') -match '^icons/'){$game.Icon='';$changed=$true}
 }
 return $changed
}
function Remove-LegacyIconDirectory([string]$dataRoot) {
 $root=[IO.Path]::GetFullPath($dataRoot).TrimEnd('\')
 $path=[IO.Path]::GetFullPath((Join-Path $root 'icons'))
 if($path -ne ($root+'\icons')){throw 'Ungültiger alter Iconordner.'}
 if(!(Test-Path -LiteralPath $path)){return}
 function Assert-IconTree($entry){
  if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Verknüpfte Iconordner werden nicht automatisch gelöscht.'}
  if($entry.PSIsContainer){foreach($child in Get-ChildItem -LiteralPath $entry.FullName -Force){Assert-IconTree $child}}
 }
 Assert-IconTree (Get-Item -LiteralPath $path -Force)
 foreach($entry in @(Get-ChildItem -LiteralPath $path -Force -Recurse)+@(Get-Item -LiteralPath $path -Force)){
  if($entry.Attributes -band [IO.FileAttributes]::ReadOnly){[IO.File]::SetAttributes($entry.FullName,($entry.Attributes -band (-bnot [IO.FileAttributes]::ReadOnly)))}
 }
 [IO.Directory]::Delete($path,$true)
}
