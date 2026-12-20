# Copyright (C) 2026 Pilipala
# SPDX-License-Identifier: GPL-3.0-only
<#
.SYNOPSIS
  One-click local official-signing release helper for MarcoMovie Android Mobile,
  Android TV, and Android Lite on Windows.
.DESCRIPTION
  Pulls main, builds officially signed APKs with MARCOMOVIE_RELEASE=1 (verifying
  the official signer fingerprint), archives matching source ZIPs + SHA-256 files,
  creates 72-hour delayed Draft GitHub Releases with clean release notes, and
  triggers mtv/sync-movie.yml for immediate website & netdisk sync.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\release_android_local.ps1
  powershell -ExecutionPolicy Bypass -File .\scripts\release_android_local.ps1 -Platforms mobile,tv
#>
[CmdletBinding()]
param(
  [string[]]$Platforms = @("mobile", "tv", "lite"),
  [int]$DelayHours = 72,
  [switch]$SkipPull,
  [switch]$SkipSync
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $RepoRoot

function Invoke-Checked {
  param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string[]]$CmdArgs
  )
  Write-Host ">> $Exe $($CmdArgs -join ' ')" -ForegroundColor Cyan
  & $Exe @CmdArgs
  if ($LASTEXITCODE -ne 0) {
    throw "Command failed with exit code ${LASTEXITCODE}: $Exe $($CmdArgs -join ' ')"
  }
}

function Write-Utf8NoBom {
  param([string]$Path, [string]$Content)
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($Path, $Content, $utf8)
}

function Write-Sha256File {
  param([string]$TargetPath)
  $hash = (Get-FileHash -Path $TargetPath -Algorithm SHA256).Hash.ToLowerInvariant()
  $name = [System.IO.Path]::GetFileName($TargetPath)
  $shaPath = "$TargetPath.sha256"
  [System.IO.File]::WriteAllText($shaPath, "$hash  $name`n", [System.Text.Encoding]::ASCII)
  return $shaPath
}

# Normalize comma-separated -Platforms input (e.g. "mobile,tv")
$Selected = @()
foreach ($item in $Platforms) {
  foreach ($part in ($item -split ",")) {
    $norm = $part.Trim().ToLowerInvariant()
    if ($norm) { $Selected += $norm }
  }
}
foreach ($p in $Selected) {
  if ($p -notin @("mobile", "tv", "lite")) {
    throw "Unsupported platform '$p'. Valid values: mobile, tv, lite."
  }
}

# Preflight tools
Invoke-Checked -Exe "gh" -CmdArgs @("auth", "status")
if (-not $SkipPull) {
  Invoke-Checked -Exe "git" -CmdArgs @("pull", "--ff-only", "origin", "main")
}

$env:MARCOMOVIE_RELEASE = "1"
$Sha = (& git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $Sha.Length -ne 40) {
  throw "Failed to resolve 40-char git HEAD commit."
}

$DueUtc = (Get-Date).ToUniversalTime().AddHours($DelayHours).ToString("yyyy-MM-ddTHH:mm:ssZ")
$Banner = "> 官网首发下载（夸克 / 百度网盘）：https://marco.pilipala9919.com/movie/ —— GitHub 只放源码与校验，国内下载认准官网，完全免费。"
$DistDir = Join-Path $RepoRoot "dist"
if (-not (Test-Path $DistDir)) { New-Item -ItemType Directory -Path $DistDir | Out-Null }

$Configs = @{
  mobile = @{
    ManifestPath = "android-mobile/edition-versions.json"
    ManifestKey  = "android-mobile"
    BuildScript  = "scripts/build_android_mobile.py"
    TagPrefix    = "android-mobile-v"
    TitlePrefix  = "Marco Movie Android 手机 / 平板"
    PrimaryFmt   = "MarcoMovie-{0}-android-mobile.apk"
    AliasFmt     = "MarcoMovie-{0}-mobile.apk"
    HasIdsig     = $true
  }
  tv = @{
    ManifestPath = "android-tv/edition-versions.json"
    ManifestKey  = "android-tv"
    BuildScript  = "scripts/build_android_tv.py"
    TagPrefix    = "android-tv-v"
    TitlePrefix  = "Marco Movie Android TV"
    PrimaryFmt   = "MarcoMovie-{0}-android-tv.apk"
    AliasFmt     = "MarcoMovie-{0}-preview.apk"
    HasIdsig     = $true
  }
  lite = @{
    ManifestPath = "lite/edition-versions.json"
    ManifestKey  = "android-lite"
    BuildScript  = "scripts/build_lite.py"
    TagPrefix    = "android-lite-v"
    TitlePrefix  = "Marco Movie Android Lite"
    PrimaryFmt   = "MarcoMovie-{0}-android-lite.apk"
    AliasFmt     = "MarcoMovie-{0}-lite.apk"
    HasIdsig     = $false
  }
}

$CreatedTags = @()

foreach ($p in $Selected) {
  $cfg = $Configs[$p]
  $manifestJson = Get-Content -Raw -Encoding UTF8 (Join-Path $RepoRoot $cfg.ManifestPath) | ConvertFrom-Json
  $version = [string]$manifestJson.($cfg.ManifestKey).versionName
  if (-not $version) { throw "Missing versionName in $($cfg.ManifestPath)" }

  $tag = "$($cfg.TagPrefix)$version"
  $title = "$($cfg.TitlePrefix) $version"
  $notesDoc = Join-Path $RepoRoot "docs/releases/$tag.md"
  if (-not (Test-Path $notesDoc)) {
    throw "Missing release notes file: $notesDoc"
  }

  # Refuse to overwrite an existing tag
  & gh release view $tag -R Pilipala9919/MarcoMovie *> $null
  if ($LASTEXITCODE -eq 0) {
    throw "Release $tag already exists on GitHub; refusing to overwrite."
  }

  Write-Host "`n=== Building officially signed $title ($tag) ===" -ForegroundColor Green
  Invoke-Checked -Exe "python" -CmdArgs @("-X", "utf8", $cfg.BuildScript)

  $primaryApk = Join-Path $DistDir ($cfg.PrimaryFmt -f $version)
  $aliasApk   = Join-Path $DistDir ($cfg.AliasFmt -f $version)
  if (-not (Test-Path $primaryApk)) { throw "Missing built APK: $primaryApk" }
  if (-not (Test-Path $aliasApk))   { throw "Missing compatibility alias APK: $aliasApk" }

  $assets = @(
    $primaryApk,
    (Write-Sha256File -TargetPath $primaryApk),
    $aliasApk,
    (Write-Sha256File -TargetPath $aliasApk)
  )

  if ($cfg.HasIdsig) {
    $idsigPath = "$primaryApk.idsig"
    if (-not (Test-Path $idsigPath)) { throw "Missing required v4 signature (.idsig): $idsigPath" }
    $assets += $idsigPath
    $assets += (Write-Sha256File -TargetPath $idsigPath)
  }

  $srcZip = Join-Path $DistDir "MarcoMovie-$tag-source.zip"
  Invoke-Checked -Exe "git" -CmdArgs @("archive", "--format=zip", "--prefix=MarcoMovie-$tag/", $Sha, "-o", $srcZip)
  $assets += $srcZip
  $assets += (Write-Sha256File -TargetPath $srcZip)

  $docBody = (Get-Content -Raw -Encoding UTF8 $notesDoc).Trim()
  $notesOut = Join-Path $DistDir "$tag-release-notes.md"
  $marker = if ($DelayHours -gt 0) { "<!-- publish-after: $DueUtc -->`n`n" } else { "" }
  $fullNotes = "$Banner`n`n$marker$docBody`n"
  Write-Utf8NoBom -Path $notesOut -Content $fullNotes

  Write-Host "=== Uploading 72h Draft Release $tag ===" -ForegroundColor Green
  $createArgs = @(
    "release", "create", $tag,
    "-R", "Pilipala9919/MarcoMovie",
    "--draft", "--latest=false",
    "--target", $Sha,
    "--title", $title,
    "--notes-file", $notesOut
  ) + $assets
  Invoke-Checked -Exe "gh" -CmdArgs $createArgs
  $CreatedTags += $tag

  # Remove superseded unpublished draft android-tv-v0.7.25 once a newer TV draft exists
  if ($p -eq "tv" -and $tag -ne "android-tv-v0.7.25") {
    $oldDraft = & gh release view android-tv-v0.7.25 -R Pilipala9919/MarcoMovie --json isDraft --jq ".isDraft" 2>$null
    if ($LASTEXITCODE -eq 0 -and $oldDraft.Trim() -eq "true") {
      Write-Host "Removing superseded unpublished draft android-tv-v0.7.25..." -ForegroundColor Yellow
      & gh release delete android-tv-v0.7.25 -R Pilipala9919/MarcoMovie -y
    }
  }
}

if (-not $SkipSync) {
  Write-Host "`n=== Triggering mtv sync-movie.yml ===" -ForegroundColor Green
  Invoke-Checked -Exe "gh" -CmdArgs @("workflow", "run", "sync-movie.yml", "-R", "Pilipala9919/mtv", "--ref", "main")
}

Write-Host "`nDONE! Created 72h Draft Releases: $($CreatedTags -join ', ')" -ForegroundColor Green
Write-Host "Publish-after (UTC): $DueUtc" -ForegroundColor Green
