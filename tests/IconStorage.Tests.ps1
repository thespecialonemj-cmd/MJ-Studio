$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\IconStorage.ps1')
$assertions=0
function Assert($value,$message){if(!$value){throw "FAILED: $message"};$script:assertions++}
$document=[pscustomobject]@{Games=@([pscustomobject]@{Icon='icons/old.png'},[pscustomobject]@{Icon='ICONS\other.png'},[pscustomobject]@{Icon='My Game/icon/icon.png'})}
Assert (Clear-LegacyGameIcons $document) 'old assigned icons are removed rather than migrated'
Assert ($document.Games[0].Icon -eq '' -and $document.Games[1].Icon -eq '' -and $document.Games[2].Icon -eq 'My Game/icon/icon.png') 'only global icon references are cleared'
Assert (!(Clear-LegacyGameIcons $document)) 'repeated cleanup is idempotent'
$root=Join-Path ([IO.Path]::GetTempPath()) ('GameIcons.Tests-'+[guid]::NewGuid())
try{
 [IO.Directory]::CreateDirectory((Join-Path $root 'icons\nested'))|Out-Null
 [IO.Directory]::CreateDirectory((Join-Path $root 'My Game\icon'))|Out-Null
 'old icon' | Set-Content -LiteralPath (Join-Path $root 'icons\nested\old.png')
 'keep' | Set-Content -LiteralPath (Join-Path $root 'My Game\icon\icon.png')
 [IO.File]::SetAttributes((Join-Path $root 'icons'),([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReadOnly))
 Remove-LegacyIconDirectory $root
 Assert (!(Test-Path -LiteralPath (Join-Path $root 'icons')) -and (Test-Path -LiteralPath (Join-Path $root 'My Game\icon\icon.png'))) 'read-only legacy folder and nested content are deleted without touching game folders'
 Remove-LegacyIconDirectory $root
 Assert (!(Test-Path -LiteralPath (Join-Path $root 'icons'))) 'missing legacy directory is safe'
}finally{
 $absolute=[IO.Path]::GetFullPath($root)
 if($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $absolute -Leaf) -like 'GameIcons.Tests-*'){Remove-Item -LiteralPath $absolute -Recurse -Force}
}
Write-Output "PASS: $assertions icon storage assertions."
