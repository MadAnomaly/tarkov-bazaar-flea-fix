#Requires -Version 5.1
<#
.SYNOPSIS
    Runs local patch package tests against temporary copies of clean originals.
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

$spec = Get-PatchSpec
$sourceInstall = Find-TarkovBazaarInstall -ExtensionId $spec.extensionId -PreferredVersion '0.10.6'
if (-not $sourceInstall) {
    Write-Error 'Local Tarkov Bazaar 0.10.6 install required for integration tests (reads .bak originals only).'
}

$tempRoot = Join-Path $env:TEMP "tarkov-bazaar-flea-fix-test-$(Get-Random)"
New-Item -ItemType Directory -Path $tempRoot | Out-Null
Write-Host "Test workspace: $tempRoot"

$failures = 0

function Test-Case {
    param([string]$Name, [scriptblock]$Action)
    Write-Host "`n--- $Name ---"
    try {
        & $Action
        Write-Host "PASS: $Name" -ForegroundColor Green
    }
    catch {
        Write-Host "FAIL: $Name - $($_.Exception.Message)" -ForegroundColor Red
        $script:failures++
    }
}

# Launcher discovery unit tests (mock filesystem; no dependency on live Overwolf install path)
$launcherTestRoot = Join-Path $env:TEMP "tarkov-bazaar-flea-fix-launcher-test-$(Get-Random)"
New-Item -ItemType Directory -Path $launcherTestRoot -Force | Out-Null

try {
    $siblingRoot = Join-Path $launcherTestRoot 'SiblingInstall'
    New-Item -ItemType Directory -Path $siblingRoot -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $siblingRoot 'Overwolf.exe') -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $siblingRoot 'OverwolfLauncher.exe') -Force | Out-Null

    Test-Case 'launcher next to main Overwolf executable' {
        $result = Find-OverwolfLauncher -SkipRunningProcessLookup -AdditionalSearchRoots @($siblingRoot)
        if (-not $result.LauncherPath) { throw 'launcher not found' }
        if ($result.LauncherPath -notlike '*OverwolfLauncher.exe') { throw "unexpected launcher path: $($result.LauncherPath)" }
        if ($result.OverwolfExePath -notlike '*Overwolf.exe') { throw "unexpected overwolf exe path: $($result.OverwolfExePath)" }
    }

    $pf86Root = Join-Path $launcherTestRoot 'ProgramFilesX86'
    $pf86Overwolf = Join-Path $pf86Root 'Overwolf'
    New-Item -ItemType Directory -Path $pf86Overwolf -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $pf86Overwolf 'OverwolfLauncher.exe') -Force | Out-Null

    Test-Case 'standard Program Files (x86) location' {
        $result = Find-OverwolfLauncher -SkipRunningProcessLookup -AdditionalSearchRoots @($pf86Overwolf)
        if (-not $result.LauncherPath) { throw 'launcher not found' }
        if ($result.LauncherPath -notlike '*OverwolfLauncher.exe') { throw "unexpected launcher path: $($result.LauncherPath)" }
    }

    $missingRoot = Join-Path $launcherTestRoot 'MissingLauncher'
    New-Item -ItemType Directory -Path $missingRoot -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $missingRoot 'Overwolf.exe') -Force | Out-Null

    Test-Case 'missing launcher' {
        $result = Find-OverwolfLauncher -SkipRunningProcessLookup -SearchRootsOnly -AdditionalSearchRoots @($missingRoot)
        if ($result.LauncherPath) { throw "expected null launcher, got $($result.LauncherPath)" }
        if (-not $result.CheckedPaths -or $result.CheckedPaths.Count -lt 1) { throw 'expected checked paths to be recorded' }
    }

    $priorityLow = Join-Path $launcherTestRoot 'PriorityLow'
    $priorityHigh = Join-Path $launcherTestRoot 'PriorityHigh'
    New-Item -ItemType Directory -Path $priorityLow -Force | Out-Null
    New-Item -ItemType Directory -Path $priorityHigh -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $priorityLow 'OverwolfLauncher.exe') -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $priorityHigh 'Overwolf.exe') -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $priorityHigh 'OverwolfLauncher.exe') -Force | Out-Null

    Test-Case 'multiple candidates with deterministic priority' {
        $result = Find-OverwolfLauncher -SkipRunningProcessLookup -AdditionalSearchRoots @($priorityHigh, $priorityLow)
        if (-not $result.LauncherPath) { throw 'launcher not found' }
        if ($result.LauncherPath -notlike '*PriorityHigh*OverwolfLauncher.exe') {
            throw "expected PriorityHigh launcher, got $($result.LauncherPath)"
        }
    }
}
finally {
    Remove-Item -LiteralPath $launcherTestRoot -Recurse -Force -ErrorAction SilentlyContinue
}

# Fixture logic test (no proprietary bundles)
Test-Case 'Fixture marketPrice priority' {
    $fixture = Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\market-price-fixture.js'
    $p = Start-Process -FilePath 'node' -ArgumentList @($fixture) -NoNewWindow -PassThru -Wait
    if ($p.ExitCode -ne 0) { throw 'fixture exited non-zero' }
}

foreach ($key in @('js/desktop.js', 'js/in_game.js')) {
    $fileSpec = Get-FileSpecEntry -Spec $spec -Key $key
    $srcBak = Join-Path $sourceInstall.InstallPath ($fileSpec.relativePath + '.bak')
    if (-not (Test-Path -LiteralPath $srcBak)) {
        throw "Missing reference backup: $srcBak"
    }
    $bakSha = Get-FileSha256 -Path $srcBak
    if ($bakSha -ne $fileSpec.originalSha256.ToUpperInvariant()) {
        throw "Reference .bak SHA-256 mismatch for $key"
    }

    $workFile = Join-Path $tempRoot ($key -replace '/', '_')
    Copy-Item -LiteralPath $srcBak -Destination $workFile -Force

    Test-Case "$key clean baseline hash" {
        $sha = Get-FileSha256 -Path $workFile
        if ($sha -ne $fileSpec.originalSha256.ToUpperInvariant()) { throw "hash $sha" }
        $content = Get-Content -LiteralPath $workFile -Raw -Encoding UTF8
        $state = Get-BundleFileState -Content $content -FileSpec $fileSpec
        if ($state -ne 'CleanOriginal') { throw "state $state" }
    }

    Test-Case "$key apply once" {
        $content = Get-Content -LiteralPath $workFile -Raw -Encoding UTF8
        $r = Apply-PatchToContent -Content $content -FileSpec $fileSpec
        if (-not $r.Changed) { throw 'expected change' }
        Set-Content -LiteralPath $workFile -Value $r.Content -Encoding UTF8 -NoNewline
        $syntax = Invoke-NodeSyntaxCheck -Path $workFile
        if ($syntax.Available -and -not $syntax.Success) { throw $syntax.Message }
    }

    Test-Case "$key idempotent second apply" {
        $content = Get-Content -LiteralPath $workFile -Raw -Encoding UTF8
        $r = Apply-PatchToContent -Content $content -FileSpec $fileSpec
        if ($r.Changed) { throw 'should not change again' }
    }

    Test-Case "$key suggestedPrice guard unchanged" {
        $content = Get-Content -LiteralPath $workFile -Raw -Encoding UTF8
        if (-not $content.Contains($fileSpec.suggestedPriceGuard)) { throw 'guard missing' }
    }

    Test-Case "$key wrong baseline refused" {
        $bad = Join-Path $tempRoot ("bad_" + ($key -replace '/', '_'))
        Copy-Item -LiteralPath $srcBak -Destination $bad -Force
        $content = Get-Content -LiteralPath $bad -Raw -Encoding UTF8
        $corrupted = $content.Replace($fileSpec.searchOriginal, 'INVALID_BASELINE_MARKER')
        if ($corrupted -eq $content) { throw 'failed to corrupt baseline marker' }
        try {
            Apply-PatchToContent -Content $corrupted -FileSpec $fileSpec
            throw 'should have refused'
        }
        catch {
            if ($_.Exception.Message -notmatch 'Refusing') { throw }
        }
    }

    Test-Case "$key restore hash" {
        Copy-Item -LiteralPath $srcBak -Destination $workFile -Force
        $sha = Get-FileSha256 -Path $workFile
        if ($sha -ne $fileSpec.originalSha256.ToUpperInvariant()) { throw "restore hash $sha" }
    }
}

Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "`n=== Test summary ==="
if ($failures -gt 0) {
    Write-Host "FAILED: $failures test(s)" -ForegroundColor Red
    exit 1
}
Write-Host 'All tests passed.' -ForegroundColor Green
