function Remove-RetiredSettings($document,$spec) {
 foreach ($name in $spec.RemoveProperties) { $document.PSObject.Properties.Remove($name) }
 foreach ($collection in $spec.Collections.PSObject.Properties) {
  foreach ($item in $document.($collection.Name)) { Remove-RetiredSettings $item $collection.Value }
 }
}
function Initialize-RecoilSettings($state) {
 $schema=Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'UpdateSchema.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 Remove-RetiredSettings $state $schema.Files[0]
 foreach ($profile in $state.Profiles) { Initialize-Randomization $profile }
}
