$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$testRoot=Join-Path ([IO.Path]::GetTempPath()) ('RecoilStudio.Smoke-'+[guid]::NewGuid())
try {
 [IO.Directory]::CreateDirectory((Join-Path $testRoot 'src')) | Out-Null
 Copy-Item -Path (Join-Path $repo 'src\*') -Destination (Join-Path $testRoot 'src')
 Copy-Item -LiteralPath (Join-Path $repo 'UpdateSchema.json') -Destination $testRoot
 $app=Get-Content -LiteralPath (Join-Path $repo 'src\App.ps1') -Raw -Encoding UTF8
 $app.Replace('$null=$window.ShowDialog()','$script:timer.Stop()') | Set-Content -LiteralPath (Join-Path $testRoot 'src\App.ps1') -Encoding UTF8
 . (Join-Path $testRoot 'src\App.ps1')
 Write-Output ('Started: '+$state.Version+' / '+$GameTitle.Text+' / '+$ActiveWeapon.Text)
} finally {
 if ($window) { $window.Close() }
 $target=[IO.Path]::GetFullPath($testRoot)
 if ($target.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $target -Leaf) -like 'RecoilStudio.Smoke-*') { Remove-Item -LiteralPath $target -Recurse -Force }
}
