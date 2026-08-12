#Requires -Version 5.1
<#
.SYNOPSIS
    Applies the flea-market patch and relaunches Tarkov Bazaar using the proven Overwolf workaround.
#>
[CmdletBinding()]
param(
    [string]$Version = "0.10.6",
    [int]$OverwolfStartupTimeoutSeconds = 180,
    [int]$RendererExitTimeoutSeconds = 30,
    [int]$PostLaunchVerifyDelaySeconds = 5
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

$spec = Get-PatchSpec

function Test-OverwolfRunning {
    return [bool](Get-Process -Name 'Overwolf' -ErrorAction SilentlyContinue)
}

function Test-BundlePatchMarkers {
    param(
        [Parameter(Mandatory)][hashtable]$Install,
        [Parameter(Mandatory)][pscustomobject]$Spec
    )

    foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
        $fileSpec = Get-FileSpecEntry -Spec $Spec -Key $key
        $path = Join-Path $Install.InstallPath $fileSpec.relativePath
        $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        if (-not $content.Contains($fileSpec.patchMarker)) {
            throw "Patch marker missing for $key"
        }
    }
}

function Report-BundleStates {
    param(
        [Parameter(Mandatory)][hashtable]$Install,
        [Parameter(Mandatory)][pscustomobject]$Spec
    )

    foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
        $fileSpec = Get-FileSpecEntry -Spec $Spec -Key $key
        $path = Join-Path $Install.InstallPath $fileSpec.relativePath
        $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $state = Get-BundleFileState -Content $content -FileSpec $fileSpec
        Write-Host "$key`: $state"
    }
}

# 1. Resolve Overwolf installation.
Write-Host 'Resolving Overwolf installation...'
$overwolfInfo = Find-OverwolfLauncher -Spec $spec
$launcher = $overwolfInfo.LauncherPath
$overwolfExe = $overwolfInfo.OverwolfExePath

if (-not $launcher) {
    Write-Host 'OverwolfLauncher.exe not found. Locations checked:' -ForegroundColor Red
    foreach ($checked in $overwolfInfo.CheckedPaths) {
        Write-Host "  - $checked"
    }
    exit 1
}

Write-Host "Overwolf.exe: $(if ($overwolfExe) { $overwolfExe } else { 'not found (launcher only)' })"
Write-Host "OverwolfLauncher: $launcher"

# 2. Resolve OverwolfLauncher.exe (validated above).
# 3. Resolve Bazaar installation/version.
Write-Host 'Resolving Tarkov Bazaar installation...'
$install = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
if (-not $install) {
    Write-Error "Tarkov Bazaar extension not found under %LOCALAPPDATA%\Overwolf\Extensions."
}

if ($install.Version -notin $spec.supportedVersions) {
    Write-Error "Unsupported Tarkov Bazaar version '$($install.Version)'."
}

Write-Host "Detected version: $($install.Version)"
Write-Host "Install path: $($install.InstallPath)"

# 4. Validate files/baseline before any runtime or destructive actions.
Write-Host 'Validating bundle baselines...'
foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $targetPath = Join-Path $install.InstallPath $fileSpec.relativePath
    if (-not (Test-Path -LiteralPath $targetPath)) {
        Write-Error "Missing required file: $targetPath"
    }

    $content = Get-Content -LiteralPath $targetPath -Raw -Encoding UTF8
    $state = Get-BundleFileState -Content $content -FileSpec $fileSpec
    $hasDiag = Test-ContainsDiagnosticArtifacts -Content $content

    if ($state -eq 'Patched') {
        Write-Host "$key already patched; will verify after relaunch."
        continue
    }

    if ($state -eq 'CleanOriginal') {
        Write-Host "$key baseline: CleanOriginal"
        continue
    }

    if ($hasDiag) {
        Write-Error "$key has investigation/diagnostic artifacts. Run Restore-Original.ps1 before launching a clean production patch."
    }

    Write-Error "$key baseline is '$state'. Run Restore-Original.ps1 if needed, then retry."
}

# 5. Start Overwolf if necessary.
if (-not (Test-OverwolfRunning)) {
    if (-not $overwolfExe) {
        Write-Error 'Overwolf is not running and Overwolf.exe could not be resolved.'
    }
    Write-Host 'Starting Overwolf...'
    Start-Process -FilePath $overwolfExe
}

# 6. Wait for startup/repair to settle.
Write-Host 'Waiting for Overwolf to start...'
Wait-Until -Condition { Test-OverwolfRunning } -TimeoutSeconds $OverwolfStartupTimeoutSeconds -Description 'Overwolf process'

Write-Host 'Waiting for Tarkov Bazaar installation to become available...'
Wait-Until -Condition {
    $i = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
    return [bool]$i
} -TimeoutSeconds $OverwolfStartupTimeoutSeconds -Description 'Tarkov Bazaar install folder'

$install = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion $Version
Start-Sleep -Seconds 3

# 7. Apply patch.
Write-Host 'Applying patch...'
& (Join-Path $PSScriptRoot 'Apply-Fix.ps1') -Version $Version
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 8. Verify patch.
Write-Host 'Verifying patch markers...'
Test-BundlePatchMarkers -Install $install -Spec $spec
Report-BundleStates -Install $install -Spec $spec

# 9. Kill only Bazaar renderer processes.
$renderers = @(Get-BazaarRendererProcesses -ExtensionId $spec.extensionId)
Write-Host "Found $($renderers.Count) Tarkov Bazaar OverwolfBrowser renderer process(es)."

foreach ($proc in $renderers) {
    Write-Host "Stopping PID $($proc.ProcessId)..."
    Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
}

if ($renderers.Count -gt 0) {
    Wait-Until -Condition {
        -not (Get-BazaarRendererProcesses -ExtensionId $spec.extensionId)
    } -TimeoutSeconds $RendererExitTimeoutSeconds -Description 'Bazaar renderer exit'
    Write-Host 'Bazaar renderer restarted'
}

# 10. Relaunch Bazaar.
Write-Host 'Launching Tarkov Bazaar via OverwolfLauncher...'
Start-Process -FilePath $launcher -ArgumentList @('-launchapp', $spec.extensionId) -PassThru -Wait:$false | Out-Null
Start-Sleep -Seconds $PostLaunchVerifyDelaySeconds

# 11. Verify patched files remain patched.
foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $path = Join-Path $install.InstallPath $fileSpec.relativePath
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    if (-not $content.Contains($fileSpec.patchMarker)) {
        Write-Warning "Patch marker missing after relaunch for $key. Overwolf may have restored signed originals."
        Write-Warning 'Re-run this script after Overwolf has finished starting.'
        exit 2
    }
}

$newRenderers = @(Get-BazaarRendererProcesses -ExtensionId $spec.extensionId)
Write-Host "Bazaar renderer process count after launch: $($newRenderers.Count)"
Write-Host 'Bazaar relaunched successfully' -ForegroundColor Green
Write-Host 'Launch-Patched-Bazaar completed successfully.' -ForegroundColor Green
Write-Host 'Flea Market prices should appear if the backend provides sellFor Flea Market entries.'
