#Requires -Version 5.1
<#
.SYNOPSIS
    Creates a distributable ZIP of this patch package (no proprietary Tarkov Bazaar assets).
#>
[CmdletBinding()]
param(
    [string]$VersionLabel = "0.10.6-v1"
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $projectRoot 'release'
if (-not (Test-Path -LiteralPath $releaseDir)) {
    New-Item -ItemType Directory -Path $releaseDir | Out-Null
}

$zipName = "tarkov-bazaar-flea-fix-$VersionLabel.zip"
$zipPath = Join-Path $releaseDir $zipName
$checksumPath = "$zipPath.sha256"

if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

$excludePatterns = @(
    '*.opk',
    '*.bak',
    '*.preprobe',
    'desktop.js',
    'in_game.js',
    'bazaar_fix_debug.log',
    '.git',
    'release\*.zip',
    'release\*.sha256'
)

$items = Get-ChildItem -LiteralPath $projectRoot -Force |
    Where-Object {
        $name = $_.Name
        if ($name -eq 'release') { return $false }
        return $true
    }

$tempStage = Join-Path $env:TEMP "tarkov-bazaar-flea-fix-stage-$(Get-Random)"
New-Item -ItemType Directory -Path $tempStage | Out-Null

try {
    foreach ($item in $items) {
        Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $tempStage $item.Name) -Recurse -Force
    }

    # Remove release folder from stage if copied
    $stageRelease = Join-Path $tempStage 'release'
    if (Test-Path -LiteralPath $stageRelease) {
        Remove-Item -LiteralPath $stageRelease -Recurse -Force
    }

    Compress-Archive -Path (Join-Path $tempStage '*') -DestinationPath $zipPath -Force
}
finally {
    Remove-Item -LiteralPath $tempStage -Recurse -Force -ErrorAction SilentlyContinue
}

$hash = Get-FileHash -LiteralPath $zipPath -Algorithm SHA256
Set-Content -LiteralPath $checksumPath -Value "$($hash.Hash)  $zipName" -Encoding ASCII

Write-Host "Created: $zipPath"
Write-Host "SHA-256: $($hash.Hash)"
Write-Host "Checksum file: $checksumPath"

# Safety scan of staged content names in zip (via listing)
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
$blocked = @()
foreach ($entry in $zip.Entries) {
    $n = $entry.FullName.ToLowerInvariant()
    $leaf = Split-Path -Leaf $n
    if ($n -match '(^|/)desktop\.js$' -or $n -match '(^|/)in_game\.js$' -or $n.EndsWith('.opk') -or $n.EndsWith('.bak') -or $n.EndsWith('.preprobe') -or $leaf -eq 'bazaar_fix_debug.log') {
        $blocked += $entry.FullName
    }
}
$zip.Dispose()

if ($blocked.Count -gt 0) {
    Write-Error "Release ZIP contains blocked proprietary files: $($blocked -join ', ')"
}

Write-Host 'Release package contains only patch tooling and documentation.' -ForegroundColor Green
