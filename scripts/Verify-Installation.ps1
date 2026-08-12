#Requires -Version 5.1
<#
.SYNOPSIS
    Read-only verification of Tarkov Bazaar installation and patch state.
#>
[CmdletBinding()]
param(
    [string]$Version = "0.10.6"
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

$spec = Get-PatchSpec
$extensionsRoot = Join-Path $env:LOCALAPPDATA 'Overwolf\Extensions'
$overwolfInfo = Find-OverwolfLauncher -Spec $spec
$launcher = $overwolfInfo.LauncherPath
$overwolfExe = $overwolfInfo.OverwolfExePath

Write-Host "=== Tarkov Bazaar Flea Fix - Verification ===" -ForegroundColor Cyan
Write-Host "Overwolf Extensions root: $extensionsRoot"
Write-Host "Overwolf installed: $(if ($overwolfExe) { 'True' } else { 'False' })"
Write-Host "Overwolf.exe: $(if ($overwolfExe) { $overwolfExe } else { 'not found' })"
Write-Host "OverwolfLauncher: $(if ($launcher) { $launcher } else { 'not found' })"

$install = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
if (-not $install) {
    Write-Host "Tarkov Bazaar found: NO" -ForegroundColor Red
    exit 1
}

Write-Host "Tarkov Bazaar found: YES"
Write-Host "Detected version: $($install.Version)"
Write-Host "All versions: $($install.AllVersions -join ', ')"
Write-Host "Install path: $($install.InstallPath)"

$renderers = Get-BazaarRendererProcesses -ExtensionId $spec.extensionId
Write-Host "Bazaar OverwolfBrowser renderer(s): $($renderers.Count)"
foreach ($p in $renderers) {
    Write-Host "  PID $($p.ProcessId)"
}

foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $targetPath = Join-Path $install.InstallPath $fileSpec.relativePath
    Write-Host "`n--- $key ---"

    if (-not (Test-Path -LiteralPath $targetPath)) {
        Write-Host "Status: MISSING"
        continue
    }

    $sha = Get-FileSha256 -Path $targetPath
    $content = Get-Content -LiteralPath $targetPath -Raw -Encoding UTF8
    $state = Get-BundleFileState -Content $content -FileSpec $fileSpec
    $hasDiag = Test-ContainsDiagnosticArtifacts -Content $content

    Write-Host "Path: $targetPath"
    Write-Host "Size: $((Get-Item -LiteralPath $targetPath).Length) (expected original $($fileSpec.originalSize))"
    Write-Host "SHA-256: $sha"
    Write-Host "Expected original SHA-256: $($fileSpec.originalSha256)"
    Write-Host "Semantic state: $state"
    Write-Host "Patch marker present: $($content.Contains($fileSpec.patchMarker))"
    Write-Host "suggestedPrice guard present: $($content.Contains($fileSpec.suggestedPriceGuard))"
    Write-Host "Diagnostic artifacts: $(if ($hasDiag) { 'YES (not clean production patch)' } else { 'no' })"

    $syntax = Invoke-NodeSyntaxCheck -Path $targetPath
    Write-Host "Syntax: $($syntax.Message)"
}

Write-Host "`nDone." -ForegroundColor Green
