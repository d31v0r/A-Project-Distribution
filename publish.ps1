$ErrorActionPreference = "Stop"

$UserAgent = "A-Project-Admin/1.0 (codexdev.ru)"
$PackRoot = $PSScriptRoot
if (-not $PackRoot) { $PackRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
$DraftRoot = Join-Path $PackRoot "pack"
$AssetsRoot = Join-Path $PackRoot "upload-to-release"
$WorkRoot = Join-Path $PackRoot "_work"
$DistributionPath = Join-Path $PackRoot "_repos\distribution"
$SignerPath = Join-Path $PackRoot "tools\aproject-distribution-sign.exe"
$AprojectDir = [IO.Path]::Combine([Environment]::GetFolderPath('UserProfile'), '.aproject')
$PrivateKeyPath = [IO.Path]::Combine($AprojectDir, 'distribution-ed25519.private')
$PublicKeyPath = [IO.Path]::Combine($AprojectDir, 'distribution-ed25519.public')
$GhOwner = "d31v0r"
$GhRepo = "A-Project-Distribution"
$GhBranch = "main"
$SignerDownload = "https://raw.githubusercontent.com/d31v0r/A-Project-Admin/main/tools/aproject-distribution-sign.exe"

function Write-Info([string]$Message) { Write-Host $Message -ForegroundColor Cyan }
function Write-Ok([string]$Message) { Write-Host $Message -ForegroundColor Green }

function Ensure-Signer {
  if (Test-Path -LiteralPath $SignerPath) { return }
  Write-Info "Downloading signer (no Rust required)..."
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $SignerPath) | Out-Null
  Invoke-WebRequest -Uri $SignerDownload -OutFile $SignerPath -UserAgent $UserAgent -UseBasicParsing
  if (-not (Test-Path -LiteralPath $SignerPath)) { throw 'Failed to download aproject-distribution-sign.exe' }
}

function Ensure-DistributionRepo {
  $repoUrl = "https://github.com/{0}/{1}.git" -f $GhOwner, $GhRepo
  if (-not (Test-Path -LiteralPath (Join-Path $DistributionPath '.git'))) {
    Write-Info ("Cloning {0}/{1} into this pack folder..." -f $GhOwner, $GhRepo)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DistributionPath) | Out-Null
    if (Test-Path -LiteralPath $DistributionPath) { Remove-Item -LiteralPath $DistributionPath -Recurse -Force }
    git clone --branch $GhBranch --single-branch --depth 1 $repoUrl $DistributionPath
    if ($LASTEXITCODE -ne 0) { throw ('git clone failed: ' + $repoUrl) }
  } else {
    Write-Info ("Updating {0}/{1}..." -f $GhOwner, $GhRepo)
    git -C $DistributionPath fetch origin $GhBranch
    if ($LASTEXITCODE -ne 0) { throw ('git fetch failed for ' + $DistributionPath) }
    git -C $DistributionPath checkout $GhBranch
    git -C $DistributionPath reset --hard ('origin/' + $GhBranch)
    if ($LASTEXITCODE -ne 0) { throw ('git reset failed for ' + $DistributionPath) }
  }
}

function Sign-DistributionJson {
  if (-not (Test-Path -LiteralPath $PrivateKeyPath)) {
    throw ("Private signing key not found: $PrivateKeyPath`nPut distribution-ed25519.private and .public into %USERPROFILE%\.aproject\ (one-time setup on this PC). Wrong folder example: C:\Users\<you>.aproject\ — needs a slash before .aproject.")
  }
  if (-not (Test-Path -LiteralPath $PublicKeyPath)) {
    throw ("Public signing key not found: $PublicKeyPath`nExpected beside the private key in %USERPROFILE%\.aproject\")
  }
  $jsonFiles = @((Join-Path $DistributionPath "catalog\index.json"))
  $jsonFiles += @(Get-ChildItem (Join-Path $DistributionPath "manifests") -Filter "*.json" -File | ForEach-Object { $_.FullName })
  $newsJson = Join-Path $DistributionPath "news\index.json"
  if (Test-Path -LiteralPath $newsJson) { $jsonFiles += $newsJson }
  foreach ($jsonFile in $jsonFiles) {
    Write-Info ("Signing {0}" -f $jsonFile)
    & $SignerPath sign $PrivateKeyPath $jsonFile
    if ($LASTEXITCODE -ne 0) { throw ('Failed to sign ' + $jsonFile) }
    & $SignerPath verify $PublicKeyPath $jsonFile
    if ($LASTEXITCODE -ne 0) { throw ('Signature verification failed for ' + $jsonFile) }
  }
}

if (-not (Test-Path -LiteralPath $DraftRoot)) { throw "Missing pack/ folder next to script: $DraftRoot" }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'git is required' }

Ensure-Signer
Ensure-DistributionRepo
Write-Info ("Pack:         {0}" -f $PackRoot)
Write-Info ("Distribution: {0}" -f $DistributionPath)
Write-Info ("Signer:       {0}" -f $SignerPath)

New-Item -ItemType Directory -Force -Path $WorkRoot | Out-Null
$catalogPath = Join-Path $DraftRoot "catalog\index.json"
$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json

function Get-FileSha256([string]$Path) {
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-CdnUrl([string]$Url) {
  try {
    $hostName = ([uri]$Url).Host.ToLowerInvariant()
    if (($hostName -eq "cdn.modrinth.com") -or $hostName.EndsWith(".modrinth.com")) { return $true }
    if (($hostName -eq "forgecdn.net") -or $hostName.EndsWith(".forgecdn.net")) { return $true }
    return $false
  } catch {
    return $false
  }
}

$localReleaseTags = New-Object 'System.Collections.Generic.HashSet[string]'

foreach ($build in $catalog.builds) {
  $manifestPath = Join-Path $DraftRoot ("manifests\" + $build.id + ".json")
  if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Missing manifest: $manifestPath" }
  $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $tag = "{0}-{1}" -f $build.id, $build.version

  foreach ($file in $manifest.files) {
    $isCdn = Test-CdnUrl ([string]$file.url)
    if ($isCdn) {
      Write-Info ("CDN hash: {0}" -f $file.path)
      $tmp = Join-Path $WorkRoot ("{0}.bin" -f [guid]::NewGuid().ToString("N"))
      try {
        Invoke-WebRequest -Uri $file.url -OutFile $tmp -UserAgent $UserAgent -UseBasicParsing
        $file | Add-Member -NotePropertyName sha256 -NotePropertyValue (Get-FileSha256 $tmp) -Force
      } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
      }
      continue
    }

    $filename = [IO.Path]::GetFileName($file.path)
    $asset = Join-Path $AssetsRoot (Join-Path $tag $filename)
    if (-not (Test-Path -LiteralPath $asset)) {
      if ([string]$file.sha256 -match "^[0-9a-f]{64}$") {
        Write-Info ("Keep existing release file: {0}" -f $file.path)
        continue
      }
      throw ("Missing local asset for {0}: {1}" -f $file.path, $asset)
    }
    $file | Add-Member -NotePropertyName sha256 -NotePropertyValue (Get-FileSha256 $asset) -Force
    $escaped = [uri]::EscapeDataString($filename).Replace('%2F','/')
    $releaseUrl = "https://github.com/{0}/{1}/releases/download/{2}/{3}" -f $GhOwner, $GhRepo, $tag, $escaped
    $file | Add-Member -NotePropertyName url -NotePropertyValue $releaseUrl -Force
    [void]$localReleaseTags.Add($tag)
  }

  $manifestJson = ($manifest | ConvertTo-Json -Depth 20)
  $manifestJson = $manifestJson -replace "`r`n", "`n" -replace "`r", "`n"
  if (-not $manifestJson.EndsWith("`n")) { $manifestJson += "`n" }
  $utf8NoBom = New-Object System.Text.UTF8Encoding $false
  [IO.File]::WriteAllText($manifestPath, $manifestJson, $utf8NoBom)
}

function Ensure-GitHubRelease([string]$Tag, [string]$RepoSlug) {
  $prevEap = $ErrorActionPreference
  $prevNative = $null
  if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
    $prevNative = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
  }
  $ErrorActionPreference = 'Continue'
  try {
    & gh release view $Tag --repo $RepoSlug 1>$null 2>$null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Info ("Creating GitHub Release {0}" -f $Tag)
    & gh release create $Tag --repo $RepoSlug --title $Tag --notes "A-Project Admin publish" 1>$null 2>$null
    if ($LASTEXITCODE -ne 0) {
      throw ("Failed to create GitHub Release {0} in {1}" -f $Tag, $RepoSlug)
    }
  } finally {
    $ErrorActionPreference = $prevEap
    if ($null -ne $prevNative) { $PSNativeCommandUseErrorActionPreference = $prevNative }
  }
}

if ($localReleaseTags.Count -gt 0) {
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw "GitHub CLI (gh) is required to upload local assets to Release"
  }
  foreach ($tag in $localReleaseTags) {
    $folder = Join-Path $AssetsRoot $tag
    $assetFiles = @(Get-ChildItem -LiteralPath $folder -File)
    if ($assetFiles.Count -eq 0) { continue }
    Write-Info ("GitHub Release {0} ({1} files)" -f $tag, $assetFiles.Count)
    $repoSlug = "{0}/{1}" -f $GhOwner, $GhRepo
    Ensure-GitHubRelease -Tag $tag -RepoSlug $repoSlug
    $prevEap = $ErrorActionPreference
    $prevNative = $null
    if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
      $prevNative = $PSNativeCommandUseErrorActionPreference
      $PSNativeCommandUseErrorActionPreference = $false
    }
    $ErrorActionPreference = 'Continue'
    try {
      foreach ($assetFile in $assetFiles) {
        & gh release upload $tag $assetFile.FullName --repo $repoSlug --clobber
        if ($LASTEXITCODE -ne 0) {
          throw ("Failed to upload {0} to release {1}" -f $assetFile.Name, $tag)
        }
      }
    } finally {
      $ErrorActionPreference = $prevEap
      if ($null -ne $prevNative) { $PSNativeCommandUseErrorActionPreference = $prevNative }
    }
  }
}

$destCatalog = Join-Path $DistributionPath "catalog"
$destManifests = Join-Path $DistributionPath "manifests"
New-Item -ItemType Directory -Force -Path $destCatalog, $destManifests | Out-Null
Copy-Item -LiteralPath $catalogPath -Destination (Join-Path $destCatalog "index.json") -Force
Get-ChildItem -LiteralPath (Join-Path $DraftRoot "manifests") -Filter *.json | ForEach-Object {
  Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $destManifests $_.Name) -Force
}

$packedManifestNames = @(Get-ChildItem -LiteralPath (Join-Path $DraftRoot "manifests") -Filter *.json -File | ForEach-Object { $_.Name })
$staleManifestPaths = New-Object System.Collections.Generic.List[string]
Get-ChildItem -LiteralPath $destManifests -File | ForEach-Object {
  $jsonName = $null
  if ($_.Name.EndsWith(".json.sig", [StringComparison]::OrdinalIgnoreCase)) {
    $jsonName = $_.Name.Substring(0, $_.Name.Length - 4)
  } elseif ($_.Name.EndsWith(".json", [StringComparison]::OrdinalIgnoreCase)) {
    $jsonName = $_.Name
  } else {
    return
  }
  if ($packedManifestNames -contains $jsonName) { return }
  $rel = "manifests/{0}" -f $_.Name
  $tracked = @(git -C $DistributionPath ls-files -- $rel | Where-Object { $_ })
  if ($tracked.Count -gt 0) { [void]$staleManifestPaths.Add($rel) }
  Write-Info ("Removing stale manifest: {0}" -f $rel)
  Remove-Item -LiteralPath $_.FullName -Force
}

Write-Info "Signing with bundled signer (no Rust)..."
Sign-DistributionJson

Push-Location $DistributionPath
try {
  $paths = New-Object System.Collections.Generic.List[string]
  $paths.Add("catalog/index.json") | Out-Null
  $paths.Add("catalog/index.json.sig") | Out-Null
  if (-not (Test-Path -LiteralPath "catalog/index.json.sig")) { throw "Missing catalog/index.json.sig after signing" }
  Get-ChildItem -LiteralPath "manifests" -Filter *.json | ForEach-Object {
    $sigName = "{0}.sig" -f $_.Name
    $sigPath = Join-Path "manifests" $sigName
    if (-not (Test-Path -LiteralPath $sigPath)) { throw "Missing $sigPath after signing" }
    $paths.Add(("manifests/{0}" -f $_.Name)) | Out-Null
    $paths.Add(("manifests/{0}" -f $sigName)) | Out-Null
  }
  if (Test-Path -LiteralPath "news/index.json") {
    $paths.Add("news/index.json") | Out-Null
    $paths.Add("news/index.json.sig") | Out-Null
    if (-not (Test-Path -LiteralPath "news/index.json.sig")) { throw "Missing news/index.json.sig after signing" }
  }
  foreach ($staleRel in $staleManifestPaths) {
    if (-not $paths.Contains($staleRel)) { [void]$paths.Add($staleRel) }
  }
  $pathArray = @($paths)
  git add -- $pathArray
  $pending = git status --porcelain -- $pathArray
  if (-not $pending) {
    Write-Ok "Nothing to commit; JSON already up to date."
  } else {
    git commit -m "Publish builds from A-Project Admin"
    Write-Ok "Local commit created."
  }
  Write-Host ""
  Write-Ok "Signed. Push yourself:"
  Write-Host ("  cd `"{0}`"" -f $DistributionPath)
  Write-Host "  git push origin HEAD"
} finally {
  Pop-Location
}

Remove-Item -LiteralPath $WorkRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Ok "Done. No Rust, no auto-push."
