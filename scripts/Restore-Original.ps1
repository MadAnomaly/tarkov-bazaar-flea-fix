#Requires -Version 5.1
<#
.SYNOPSIS
    Restores original Tarkov Bazaar JS bundles from package backups or verified signed originals.
#>
[CmdletBinding()]
param(
    [string]$Version = "0.10.6"
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

$spec = Get-PatchSpec
$install = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
if (-not $install) {
    Write-Error "Tarkov Bazaar extension not found."
}

if ($install.Version -notin $spec.supportedVersions) {
    Write-Error "Unsupported version $($install.Version)."
}

foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $targetPath = Join-Path $install.InstallPath $fileSpec.relativePath
    $backupPath = Get-BackupPath -TargetPath $targetPath -Suffix $spec.backupSuffix
    $legacyBak = "$targetPath.bak"

    Write-Host "`n=== Restoring $key ===" -ForegroundColor Cyan

    $sourcePath = $null
    $sourceLabel = $null

    if (Test-Path -LiteralPath $backupPath) {
        $backupSha = Get-FileSha256 -Path $backupPath
        if ($backupSha -eq $fileSpec.originalSha256.ToUpperInvariant()) {
            $sourcePath = $backupPath
            $sourceLabel = 'package backup (.fleafix.bak)'
        }
        else {
            Write-Warning "Package backup exists but SHA-256 mismatch ($backupSha). Skipping."
        }
    }

    if (-not $sourcePath -and (Test-Path -LiteralPath $legacyBak)) {
        $legacySha = Get-FileSha256 -Path $legacyBak
        Write-Host "Validating legacy backup: $legacyBak"
        Write-Host "Legacy backup SHA-256: $legacySha"
        Write-Host "Expected original SHA-256: $($fileSpec.originalSha256)"
        if ($legacySha -eq $fileSpec.originalSha256.ToUpperInvariant()) {
            $sourcePath = $legacyBak
            $sourceLabel = 'legacy .bak file (SHA-256 verified)'
        }
        else {
            Write-Warning "Legacy .bak rejected: SHA-256 does not match known clean original."
        }
    }

    if (-not $sourcePath) {
        $currentSha = Get-FileSha256 -Path $targetPath
        if ($currentSha -eq $fileSpec.originalSha256.ToUpperInvariant()) {
            Write-Host "Current file already matches known original SHA-256. No restore needed."
            continue
        }
        Write-Error "No valid restore source for $key. Refusing ambiguous restore."
    }

    Copy-Item -LiteralPath $sourcePath -Destination $targetPath -Force
    $restoredSha = Get-FileSha256 -Path $targetPath
    Write-Host "Restored from $sourceLabel"
    Write-Host "SHA-256: $restoredSha"

    if ($restoredSha -ne $fileSpec.originalSha256.ToUpperInvariant()) {
        Write-Error "Restore verification failed for $key."
    }

    $syntax = Invoke-NodeSyntaxCheck -Path $targetPath
    Write-Host $syntax.Message
}

Write-Host "`nRestore complete." -ForegroundColor Green
