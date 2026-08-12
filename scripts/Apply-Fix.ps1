#Requires -Version 5.1
<#
.SYNOPSIS
    Applies the Flea Market marketPrice compatibility patch to a local Tarkov Bazaar installation.
#>
[CmdletBinding()]
param(
    [string]$Version = "0.10.6",
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

$spec = Get-PatchSpec
$install = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
if (-not $install) {
    Write-Error "Tarkov Bazaar extension '$($spec.extensionId)' not found under %LOCALAPPDATA%\Overwolf\Extensions."
}

if ($install.Version -notin $spec.supportedVersions) {
    Write-Error "Unsupported Tarkov Bazaar version '$($install.Version)'. Supported: $($spec.supportedVersions -join ', ')."
}

if ($install.Version -ne $Version) {
    Write-Warning "Preferred version $Version not found. Using detected version $($install.Version)."
}

$summary = @()
$anyChanged = $false
$allSyntaxOk = $true

foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $targetPath = Join-Path $install.InstallPath $fileSpec.relativePath
    $backupPath = Get-BackupPath -TargetPath $targetPath -Suffix $spec.backupSuffix

    Write-Host "`n=== $key ===" -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath $targetPath)) {
        Write-Error "Missing file: $targetPath"
    }

    $sha = Get-FileSha256 -Path $targetPath
    $content = Get-Content -LiteralPath $targetPath -Raw -Encoding UTF8
    $state = Get-BundleFileState -Content $content -FileSpec $fileSpec

  Write-Host "Path: $targetPath"
    Write-Host "Size: $((Get-Item -LiteralPath $targetPath).Length)"
    Write-Host "SHA-256: $sha"
    Write-Host "Detected state: $state"

    if ($state -eq 'Patched') {
        $summary += [pscustomobject]@{ File = $key; Action = 'No change (already patched)'; Sha256 = $sha }
        $syntax = Invoke-NodeSyntaxCheck -Path $targetPath
        Write-Host $syntax.Message
        if ($syntax.Available -and -not $syntax.Success) { $allSyntaxOk = $false }
        continue
    }

    if ($state -ne 'CleanOriginal') {
        if (Test-ContainsDiagnosticArtifacts -Content $content) {
            Write-Error "Unsafe baseline for $key ($state): investigation diagnostics detected. Run Restore-Original.ps1 or restore from js\$($fileSpec.relativePath).bak, then re-run Apply-Fix.ps1."
        }
        Write-Error "Unsafe baseline for $key ($state). Refusing to patch."
    }

    if ($sha -ne $fileSpec.originalSha256.ToUpperInvariant()) {
        if (-not $Force) {
            Write-Error "SHA-256 mismatch for $key. Expected $($fileSpec.originalSha256), got $sha."
        }
        Write-Warning "SHA-256 mismatch overridden by -Force."
    }

    if (-not (Test-Path -LiteralPath $backupPath)) {
        Copy-Item -LiteralPath $targetPath -Destination $backupPath -Force
        Write-Host "Created backup: $backupPath"
    }
    else {
        $backupSha = Get-FileSha256 -Path $backupPath
        if ($backupSha -ne $fileSpec.originalSha256.ToUpperInvariant()) {
            Write-Warning "Existing backup SHA-256 does not match known original ($backupSha). Backup was not overwritten."
        }
        else {
            Write-Host "Backup already exists: $backupPath"
        }
    }

    $result = Apply-PatchToContent -Content $content -FileSpec $fileSpec
    if ($result.Changed) {
        Set-Content -LiteralPath $targetPath -Value $result.Content -Encoding UTF8 -NoNewline
        $anyChanged = $true
        Write-Host $result.Message -ForegroundColor Green
    }
    else {
        Write-Host $result.Message
    }

    $newSha = Get-FileSha256 -Path $targetPath
    $syntax = Invoke-NodeSyntaxCheck -Path $targetPath
    Write-Host $syntax.Message
    if ($syntax.Available -and -not $syntax.Success) { $allSyntaxOk = $false }

    $summary += [pscustomobject]@{
        File   = $key
        Action = if ($result.Changed) { 'Patched' } else { 'No change' }
        Sha256 = $newSha
    }
}

Write-Host "`n=== Summary ===" -ForegroundColor Cyan
Write-Host "Extension ID: $($spec.extensionId)"
Write-Host "Version: $($install.Version)"
Write-Host "Install path: $($install.InstallPath)"
$summary | Format-Table -AutoSize

if (-not $allSyntaxOk) {
    Write-Error "Syntax validation failed for at least one bundle."
}

if ($anyChanged) {
    Write-Host "Patch applied. Relaunch Tarkov Bazaar using Launch-Patched-Bazaar.ps1 or restart only the Bazaar renderer." -ForegroundColor Yellow
}
else {
    Write-Host "No files modified." -ForegroundColor Green
}
