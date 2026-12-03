$script:gitHubPackageLimit=128MB

function Get-GitHubUpdateFeed {
 $feed=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'GitHubUpdateFeed.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if ($feed.Repository -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$' -or $feed.Private -isnot [bool]) {
  throw 'Der GitHub-Update-Kanal ist ungültig.'
 }
 $feed
}

function Get-GitHubUpdateStore([string]$installation) {
 $folder=[IO.Path]::GetFullPath($installation).TrimEnd('\').ToUpperInvariant()
 $sha=[Security.Cryptography.SHA256]::Create()
 try { $identity=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($folder))).Replace('-','') }
 finally { $sha.Dispose() }
 Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('GameManager\Updates\'+$identity)
}

function Get-GitHubUpdateCandidate($release,[version]$installedVersion) {
 if ($release.draft -or $release.prerelease) { return }
 $tag=[string]$release.tag_name
 if ($tag -notmatch '^v?(\d{1,5}\.\d{1,5}\.\d{1,5})$') { throw 'Der GitHub-Release-Tag hat kein gültiges Versionsformat.' }
 $number=[version]$Matches[1]
 if ($number -le $installedVersion) { return }
 $filename='Release-'+$number.ToString(3)+'.zip'
 $assets=@($release.assets | Where-Object { $_.name -ceq $filename -and $_.state -eq 'uploaded' })
 if ($assets.Count -ne 1) { throw ('Im GitHub-Release fehlt das eindeutige Paket '+$filename+'.') }
 $asset=$assets[0]
 $id=0L
 $size=0L
 $digest=[regex]::Match([string]$asset.digest,'^sha256:([a-fA-F0-9]{64})$')
 if (![long]::TryParse([string]$asset.id,[ref]$id) -or $id -le 0 -or
     ![long]::TryParse([string]$asset.size,[ref]$size) -or $size -le 0 -or $size -gt $script:gitHubPackageLimit -or !$digest.Success) {
  throw 'Das Update-Paket hat keine gültige Größe oder SHA-256-Prüfsumme.'
 }
 [pscustomobject]@{Version=$number.ToString(3); AssetId=$id; Size=$size; Sha256=$digest.Groups[1].Value}
}

function Open-GitHubUpdateResponse([uri]$uri,[string]$accept,[string]$token='') {
 # The request is made in the update worker. Never forward the token to a CDN.
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 $request=[Net.HttpWebRequest][Net.WebRequest]::Create($uri)
 $request.UserAgent='MJ-Studio-GameManager-Updater'
 $request.Timeout=15000
 $request.ReadWriteTimeout=15000
 $request.AllowAutoRedirect=$false
 $request.Accept=$accept
 if ($token) { $request.Headers['Authorization']='Bearer '+$token }
 return $request.GetResponse()
}

function Save-GitHubUpdateAsset([string]$api,$candidate,[string]$token,[string]$destination) {
 $uri=[uri]($api+'/releases/assets/'+$candidate.AssetId)
 $response=Open-GitHubUpdateResponse $uri 'application/octet-stream' $token
 try {
  if ([int]$response.StatusCode -eq 302) {
   $cdn=[uri]$response.Headers['Location']
   if (!$cdn.IsAbsoluteUri -or $cdn.Scheme -ne 'https' -or !$cdn.IsDefaultPort -or $cdn.UserInfo -or
       $cdn.Host -notin @('release-assets.githubusercontent.com','objects.githubusercontent.com','github-releases.githubusercontent.com')) {
    throw 'GitHub hat auf eine unerwartete Download-Adresse verwiesen.'
   }
   $response.Dispose()
   $response=Open-GitHubUpdateResponse $cdn 'application/octet-stream'
  }
  if ([int]$response.StatusCode -ne 200) { throw 'GitHub hat kein Update-Paket zurückgegeben.' }
  $inputStream=$response.GetResponseStream()
  $outputStream=[IO.File]::Open($destination,[IO.FileMode]::CreateNew)
  try {
   $buffer=[byte[]]::new(65536)
   $total=0L
   while (($count=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0) {
    $total+=$count
    if ($total -gt $candidate.Size) { throw 'Das Update-Paket ist größer als von GitHub angegeben.' }
    $outputStream.Write($buffer,0,$count)
   }
   if ($total -ne $candidate.Size) { throw 'Das Update-Paket ist unvollständig.' }
  } finally { $outputStream.Dispose(); $inputStream.Dispose() }
 } finally { $response.Dispose() }
}

function Expand-VerifiedGitHubUpdate([string]$archive,[string]$destination,$candidate) {
 if ((Get-Item -LiteralPath $archive).Length -ne $candidate.Size -or
     (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $candidate.Sha256) {
  throw 'Die Prüfsumme des Update-Pakets stimmt nicht mit GitHub überein.'
 }
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $root=[IO.Path]::GetFullPath($destination)+'\'
 [IO.Directory]::CreateDirectory($destination) | Out-Null
 $zip=[IO.Compression.ZipFile]::OpenRead($archive)
 try {
  $seen=@{}
  $total=0L
  foreach ($entry in $zip.Entries) {
   $relative=$entry.FullName.Replace('/','\')
   if (!$entry.Name -or $relative -like 'data\*') { continue }
   if ($relative -notlike 'src\*' -and $relative -notin @('GameManager.exe','Updater.exe','Start.cmd','LIESMICH.txt','UpdateSchema.json','manifest.json')) {
    throw 'Das Paket enthält eine unbekannte Programmdatei.'
   }
   if ($relative -match '(^|\\)\.{1,2}(\\|$)|:' -or $seen.ContainsKey($relative)) { throw 'Das Paket enthält einen ungültigen Dateipfad.' }
   $seen[$relative]=$true
   $path=[IO.Path]::GetFullPath((Join-Path $destination $relative))
   if (!$path.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) { throw 'Eine Paketdatei liegt außerhalb des Update-Ordners.' }
   $total+=$entry.Length
   if ($total -gt $script:gitHubPackageLimit) { throw 'Das entpackte Update-Paket ist zu groß.' }
   [IO.Directory]::CreateDirectory((Split-Path -Parent $path)) | Out-Null
   [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path)
  }
  foreach ($required in @('GameManager.exe','Updater.exe','manifest.json','UpdateSchema.json','src\App.ps1','src\Update.ps1','src\ReleaseNotes.json')) {
   if (!$seen.ContainsKey($required)) { throw 'Das Update-Paket ist unvollständig.' }
  }
  $manifest=Get-Content -LiteralPath (Join-Path $destination 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $previouslyVerified=@{}
  foreach ($file in $manifest.Files) {
   $relative=([string]$file.Path).Replace('/','\')
   if ($relative -like 'data\*') { continue }
   if ($relative -eq 'manifest.json' -or !$seen.ContainsKey($relative) -or $previouslyVerified.ContainsKey($relative) -or
       (Get-FileHash -LiteralPath (Join-Path $destination $relative) -Algorithm SHA256).Hash -ne $file.SHA256) {
    throw 'Eine Programmdatei fehlt oder stimmt nicht mit dem Manifest überein.'
   }
   $previouslyVerified[$relative]=$true
  }
  if ($previouslyVerified.Count -ne ($seen.Count-1)) { throw 'Das Paket enthält Programmdateien ohne Prüfsumme.' }
  $notes=Get-Content -LiteralPath (Join-Path $destination 'src\ReleaseNotes.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $version=[string]$candidate.Version
  if ($manifest.Version -ne $version -or $notes.Version -ne $version -or
      [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $destination 'GameManager.exe')).ProductVersion -ne $version -or
      [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $destination 'Updater.exe')).ProductVersion -ne $version) {
   throw 'Die Version im Paket stimmt nicht mit dem GitHub-Release überein.'
  }
 } finally { $zip.Dispose() }
}

function Get-GitHubUpdatePackage([version]$installedVersion,[string]$tokenPath,[string]$work) {
 $feed=Get-GitHubUpdateFeed
 $api='https://api.github.com/repos/'+$feed.Repository
 $token=''
 if ($feed.Private) {
  $secure=Get-Content -LiteralPath $tokenPath -Raw | ConvertTo-SecureString
  $token=([Net.NetworkCredential]::new('',$secure)).Password
 }
 $response=$null
 try {
  $response=Open-GitHubUpdateResponse ([uri]($api+'/releases/latest')) 'application/vnd.github+json' $token
  if ([int]$response.StatusCode -ne 200) { throw 'Die GitHub-Release-Abfrage wurde umgeleitet.' }
  $reader=[IO.StreamReader]::new($response.GetResponseStream())
  try { $release=$reader.ReadToEnd() | ConvertFrom-Json }
  finally { $reader.Dispose() }
 } finally { if ($response) { $response.Dispose() } }
 $candidate=Get-GitHubUpdateCandidate $release $installedVersion
 if (!$candidate) { return }
 [IO.Directory]::CreateDirectory($work) | Out-Null
 $archive=Join-Path $work 'release.zip'
 Save-GitHubUpdateAsset $api $candidate $token $archive
 Expand-VerifiedGitHubUpdate $archive (Join-Path $work 'package') $candidate
 return $candidate
}
