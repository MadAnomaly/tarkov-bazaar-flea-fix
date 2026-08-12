# Shared helpers for Tarkov Bazaar flea-market compatibility patch scripts.

function Get-ProjectRoot {
    $root = Split-Path -Parent $PSScriptRoot
    if (-not (Test-Path (Join-Path $root "patch\patch-spec.json"))) {
        throw "Could not locate patch-spec.json. Run scripts from the tarkov-bazaar-flea-fix package."
    }
    return $root
}

function Get-PatchSpec {
    $specPath = Join-Path (Get-ProjectRoot) "patch\patch-spec.json"
    return Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Json
}

function Get-FileSha256 {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
  $hash = Get-FileHash -LiteralPath $Path -Algorithm SHA256
    return $hash.Hash.ToUpperInvariant()
}

function Expand-PatchSpecPath {
    param([string]$Pattern)
    if (-not $Pattern) { return $Pattern }
    $expanded = $Pattern
    if ($env:ProgramFiles) {
        $expanded = $expanded -replace '\$\{ProgramFiles\}', $env:ProgramFiles
    }
    if (${env:ProgramFiles(x86)}) {
        $expanded = $expanded -replace '\$\{ProgramFiles\(x86\)\}', ${env:ProgramFiles(x86)}
    }
    return [Environment]::ExpandEnvironmentVariables($expanded)
}

function Test-OverwolfLauncherCandidate {
    param([string]$Path)
    if (-not $Path) { return $null }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $leaf = Split-Path -Leaf $Path
    if ($leaf -ne 'OverwolfLauncher.exe') { return $null }
    return (Resolve-Path -LiteralPath $Path).ProviderPath
}

function Get-StandardOverwolfLauncherCandidates {
    param(
        [string[]]$AdditionalRoots = @(),
        [pscustomobject]$Spec = $null,
        [switch]$SearchRootsOnly
    )

    $candidates = [System.Collections.Generic.List[string]]::new()

    foreach ($root in $AdditionalRoots) {
        if ($root) {
            $candidates.Add((Join-Path $root 'OverwolfLauncher.exe'))
        }
    }

    if ($SearchRootsOnly) {
        return @($candidates | Where-Object { $_ } | Select-Object -Unique)
    }

    $programRoots = @()
    if (${env:ProgramFiles(x86)}) {
        $programRoots += (Join-Path ${env:ProgramFiles(x86)} 'Overwolf')
        $programRoots += (Join-Path ${env:ProgramFiles(x86)} 'overwolf')
    }
    if ($env:ProgramFiles) {
        $programRoots += (Join-Path $env:ProgramFiles 'Overwolf')
        $programRoots += (Join-Path $env:ProgramFiles 'overwolf')
    }

    foreach ($root in $programRoots) {
        $candidates.Add((Join-Path $root 'OverwolfLauncher.exe'))
    }

    if ($Spec -and $Spec.overwolfLauncherPaths) {
        foreach ($pattern in $Spec.overwolfLauncherPaths) {
            $candidates.Add((Expand-PatchSpecPath -Pattern $pattern))
        }
    }

    return @($candidates | Where-Object { $_ } | Select-Object -Unique)
}

function Get-OverwolfRegistryInstallRoots {
    $roots = [System.Collections.Generic.List[string]]::new()
    $keyPaths = @(
        'HKLM:\SOFTWARE\WOW6432Node\Overwolf',
        'HKLM:\SOFTWARE\Overwolf',
        'HKCU:\SOFTWARE\Overwolf',
        'HKCU:\SOFTWARE\WOW6432Node\Overwolf'
    )
    $valueNames = @('InstallPath', 'InstallDir', 'Path', 'AppPath', 'ExePath')

    foreach ($keyPath in $keyPaths) {
        if (-not (Test-Path -LiteralPath $keyPath)) { continue }
        try {
            $props = Get-ItemProperty -LiteralPath $keyPath -ErrorAction Stop
            foreach ($name in $valueNames) {
                $value = $props.$name
                if ($value -and (Test-Path -LiteralPath $value)) {
                    $roots.Add((Resolve-Path -LiteralPath $value).ProviderPath)
                }
            }
        }
        catch {
            # ignore unreadable registry keys
        }
    }

    return @($roots | Select-Object -Unique)
}

function Find-OverwolfExecutable {
    param(
        [switch]$SkipRunningProcessLookup,
        [string[]]$AdditionalSearchRoots = @(),
        [switch]$SearchRootsOnly
    )

    $checked = [System.Collections.Generic.List[string]]::new()

    if (-not $SkipRunningProcessLookup) {
        $proc = Get-Process -Name 'Overwolf' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($proc -and $proc.Path) {
            $checked.Add($proc.Path)
            if (Test-Path -LiteralPath $proc.Path -PathType Leaf) {
                return @{
                    Path = (Resolve-Path -LiteralPath $proc.Path).ProviderPath
                    Checked = @($checked)
                }
            }
        }
    }

    foreach ($root in $AdditionalSearchRoots) {
        if (-not $root) { continue }
        $candidate = Join-Path $root 'Overwolf.exe'
        $checked.Add($candidate)
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return @{
                Path = (Resolve-Path -LiteralPath $candidate).ProviderPath
                Checked = @($checked)
            }
        }
    }

    if ($SearchRootsOnly) {
        return @{
            Path = $null
            Checked = @($checked)
        }
    }

  foreach ($root in (Get-StandardOverwolfLauncherCandidates -AdditionalRoots @() | ForEach-Object { Split-Path -Parent $_ } | Select-Object -Unique)) {
        if (-not $root) { continue }
        $candidate = Join-Path $root 'Overwolf.exe'
        $checked.Add($candidate)
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return @{
                Path = (Resolve-Path -LiteralPath $candidate).ProviderPath
                Checked = @($checked)
            }
        }
    }

    foreach ($regRoot in Get-OverwolfRegistryInstallRoots) {
        $candidate = Join-Path $regRoot 'Overwolf.exe'
        $checked.Add($candidate)
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return @{
                Path = (Resolve-Path -LiteralPath $candidate).ProviderPath
                Checked = @($checked)
            }
        }
    }

    return @{
        Path = $null
        Checked = @($checked)
    }
}

function Find-OverwolfLauncher {
    param(
        [pscustomobject]$Spec = $null,
        [string[]]$AdditionalSearchRoots = @(),
        [switch]$SkipRunningProcessLookup,
        [switch]$SearchRootsOnly
    )

    $checked = [System.Collections.Generic.List[string]]::new()
    $overwolfExeResult = Find-OverwolfExecutable -SkipRunningProcessLookup:$SkipRunningProcessLookup -AdditionalSearchRoots $AdditionalSearchRoots -SearchRootsOnly:$SearchRootsOnly
    foreach ($p in $overwolfExeResult.Checked) { $checked.Add($p) }
    $overwolfExe = $overwolfExeResult.Path

    if ($overwolfExe) {
        $siblingDir = Split-Path -Parent $overwolfExe
        $sibling = Join-Path $siblingDir 'OverwolfLauncher.exe'
        $checked.Add($sibling)
        $resolvedSibling = Test-OverwolfLauncherCandidate -Path $sibling
        if ($resolvedSibling) {
            return @{
                LauncherPath = $resolvedSibling
                OverwolfExePath = $overwolfExe
                CheckedPaths = @($checked | Select-Object -Unique)
            }
        }

        try {
            $ciSibling = Get-ChildItem -LiteralPath $siblingDir -Filter 'OverwolfLauncher.exe' -File -ErrorAction Stop | Select-Object -First 1
            if ($ciSibling) {
                $checked.Add($ciSibling.FullName)
                $resolvedCi = Test-OverwolfLauncherCandidate -Path $ciSibling.FullName
                if ($resolvedCi) {
                    return @{
                        LauncherPath = $resolvedCi
                        OverwolfExePath = $overwolfExe
                        CheckedPaths = @($checked | Select-Object -Unique)
                    }
                }
            }
        }
        catch {
            # ignore directory access errors
        }
    }

    if ($SearchRootsOnly) {
        foreach ($candidate in (Get-StandardOverwolfLauncherCandidates -AdditionalRoots $AdditionalSearchRoots -Spec $Spec -SearchRootsOnly)) {
            $checked.Add($candidate)
            $resolved = Test-OverwolfLauncherCandidate -Path $candidate
            if ($resolved) {
                if (-not $overwolfExe) {
                    $owCandidate = Join-Path (Split-Path -Parent $resolved) 'Overwolf.exe'
                    $checked.Add($owCandidate)
                    if (Test-Path -LiteralPath $owCandidate -PathType Leaf) {
                        $overwolfExe = (Resolve-Path -LiteralPath $owCandidate).ProviderPath
                    }
                }
                return @{
                    LauncherPath = $resolved
                    OverwolfExePath = $overwolfExe
                    CheckedPaths = @($checked | Select-Object -Unique)
                }
            }
        }

        return @{
            LauncherPath = $null
            OverwolfExePath = $overwolfExe
            CheckedPaths = @($checked | Select-Object -Unique)
        }
    }

    foreach ($regRoot in Get-OverwolfRegistryInstallRoots) {
        $candidate = Join-Path $regRoot 'OverwolfLauncher.exe'
        $checked.Add($candidate)
        $resolved = Test-OverwolfLauncherCandidate -Path $candidate
        if ($resolved) {
            return @{
                LauncherPath = $resolved
                OverwolfExePath = $overwolfExe
                CheckedPaths = @($checked | Select-Object -Unique)
            }
        }
    }

    foreach ($candidate in (Get-StandardOverwolfLauncherCandidates -AdditionalRoots $AdditionalSearchRoots -Spec $Spec)) {
        $checked.Add($candidate)
        $resolved = Test-OverwolfLauncherCandidate -Path $candidate
        if ($resolved) {
            if (-not $overwolfExe) {
                $owCandidate = Join-Path (Split-Path -Parent $resolved) 'Overwolf.exe'
                $checked.Add($owCandidate)
                if (Test-Path -LiteralPath $owCandidate -PathType Leaf) {
                    $overwolfExe = (Resolve-Path -LiteralPath $owCandidate).ProviderPath
                }
            }
            return @{
                LauncherPath = $resolved
                OverwolfExePath = $overwolfExe
                CheckedPaths = @($checked | Select-Object -Unique)
            }
        }
    }

    $boundedRoots = @()
    if ($overwolfExe) { $boundedRoots += Split-Path -Parent $overwolfExe }
    if (${env:ProgramFiles(x86)}) {
        $boundedRoots += Join-Path ${env:ProgramFiles(x86)} 'Overwolf'
        $boundedRoots += Join-Path ${env:ProgramFiles(x86)} 'overwolf'
    }
    if ($env:ProgramFiles) {
        $boundedRoots += Join-Path $env:ProgramFiles 'Overwolf'
        $boundedRoots += Join-Path $env:ProgramFiles 'overwolf'
    }
    foreach ($extra in $AdditionalSearchRoots) {
        if ($extra) { $boundedRoots += $extra }
    }
    $boundedRoots = @($boundedRoots | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)

    foreach ($root in $boundedRoots) {
        try {
            $matches = Get-ChildItem -LiteralPath $root -Filter 'OverwolfLauncher.exe' -File -Recurse -Depth 2 -ErrorAction Stop
            foreach ($match in $matches) {
                $checked.Add($match.FullName)
                $resolved = Test-OverwolfLauncherCandidate -Path $match.FullName
                if ($resolved) {
                    if (-not $overwolfExe) {
                        $owCandidate = Join-Path (Split-Path -Parent $resolved) 'Overwolf.exe'
                        $checked.Add($owCandidate)
                        if (Test-Path -LiteralPath $owCandidate -PathType Leaf) {
                            $overwolfExe = (Resolve-Path -LiteralPath $owCandidate).ProviderPath
                        }
                    }
                    return @{
                        LauncherPath = $resolved
                        OverwolfExePath = $overwolfExe
                        CheckedPaths = @($checked | Select-Object -Unique)
                    }
                }
            }
        }
        catch {
            # ignore unreadable directories
        }
    }

    return @{
        LauncherPath = $null
        OverwolfExePath = $overwolfExe
        CheckedPaths = @($checked | Select-Object -Unique)
    }
}

function Find-TarkovBazaarInstall {
    param(
        [Parameter(Mandatory)][string]$ExtensionId,
        [string]$PreferredVersion = "0.10.6"
    )

    $extensionsRoot = Join-Path $env:LOCALAPPDATA "Overwolf\Extensions"
    $extRoot = Join-Path $extensionsRoot $ExtensionId
    if (-not (Test-Path -LiteralPath $extRoot)) {
        return $null
    }

    $versions = Get-ChildItem -LiteralPath $extRoot -Directory | Sort-Object Name -Descending
    if (-not $versions) { return $null }

    $chosen = $versions | Where-Object { $_.Name -eq $PreferredVersion } | Select-Object -First 1
    if (-not $chosen) {
        $chosen = $versions | Select-Object -First 1
    }

    return @{
        ExtensionRoot = $extRoot
        Version       = $chosen.Name
        InstallPath   = $chosen.FullName
        AllVersions   = @($versions | ForEach-Object { $_.Name })
    }
}

function Get-BackupPath {
    param([string]$TargetPath, [string]$Suffix)
    return "$TargetPath$Suffix"
}

function Test-ContainsDiagnosticArtifacts {
    param([string]$Content)
    $patterns = @(
        'BazaarFixDebug',
        'BazaarDiskProbe',
        'bazaar_fix_debug\.log',
        'bazaarFixDebug\('
    )
    foreach ($p in $patterns) {
        if ($Content -match $p) { return $true }
    }
    return $false
}

function Get-BundleFileState {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][pscustomobject]$FileSpec
    )

    if (Test-ContainsDiagnosticArtifacts -Content $Content) {
        return 'Unknown'
    }

    if (-not $Content.Contains($FileSpec.marketPriceAnchor)) {
        return 'Unknown'
    }

    if (-not $Content.Contains($FileSpec.suggestedPriceGuard)) {
        return 'Unknown'
    }

    if ($Content.Contains($FileSpec.patchMarker)) {
        return 'Patched'
    }

    $search = $FileSpec.patchContextBefore + $FileSpec.searchOriginal
    if ($Content.Contains($search)) {
        return 'CleanOriginal'
    }

    return 'Unknown'
}

function Get-BundleFileStateFromPath {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][pscustomobject]$FileSpec,
        [string]$ExpectedSha256
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @{ State = 'Missing'; Sha256 = $null; Size = 0 }
    }

    $bytes = (Get-Item -LiteralPath $Path).Length
    $sha = Get-FileSha256 -Path $Path
    $content = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $state = Get-BundleFileState -Content $content -FileSpec $FileSpec

    if ($sha -eq $ExpectedSha256.ToUpperInvariant() -and $state -eq 'CleanOriginal') {
        $state = 'CleanOriginal'
    }
    elseif ($sha -eq $ExpectedSha256.ToUpperInvariant() -and $state -eq 'Patched') {
        # hash match original but marker says patched - inconsistent
        $state = 'Unknown'
    }

    return @{
        State  = $state
        Sha256 = $sha
        Size   = $bytes
        Path   = $Path
    }
}

function Test-NodeAvailable {
    $node = Get-Command node -ErrorAction SilentlyContinue
    return [bool]$node
}

function Invoke-NodeSyntaxCheck {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-NodeAvailable)) {
        return @{ Available = $false; Success = $false; Message = 'Node.js not found; syntax check skipped.' }
    }
    $proc = Start-Process -FilePath "node" -ArgumentList @('--check', $Path) -NoNewWindow -PassThru -Wait
    if ($proc.ExitCode -eq 0) {
        return @{ Available = $true; Success = $true; Message = 'node --check passed.' }
    }
    return @{ Available = $true; Success = $false; Message = "node --check failed with exit code $($proc.ExitCode)." }
}

function Apply-PatchToContent {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][pscustomobject]$FileSpec
    )

    $state = Get-BundleFileState -Content $Content -FileSpec $FileSpec
    if ($state -eq 'Patched') {
        return @{ Content = $Content; Changed = $false; Message = 'Already patched.' }
    }
    if ($state -ne 'CleanOriginal') {
        throw "Refusing to patch: file baseline is '$state' (expected CleanOriginal)."
    }

    $search = $FileSpec.patchContextBefore + $FileSpec.searchOriginal
    $replace = $FileSpec.patchContextBefore + $FileSpec.replacePatched
    $count = ([regex]::Matches($Content, [regex]::Escape($search))).Count
    if ($count -ne 1) {
        throw "Refusing to patch: expected exactly 1 anchored match, found $count."
    }

    $newContent = $Content.Replace($search, $replace)
    if (-not $newContent.Contains($FileSpec.patchMarker)) {
        throw 'Patch application failed: patch marker not found after replacement.'
    }
    if (-not $newContent.Contains($FileSpec.suggestedPriceGuard)) {
        throw 'Patch application failed: suggestedPrice guard was altered.'
    }

    $markerCount = ([regex]::Matches($newContent, [regex]::Escape($FileSpec.patchMarker))).Count
    if ($markerCount -ne 1) {
        throw "Patch application failed: expected exactly 1 patch marker, found $markerCount."
    }

    return @{ Content = $newContent; Changed = $true; Message = 'Patched successfully.' }
}

function Wait-Until {
    param(
        [Parameter(Mandatory)][scriptblock]$Condition,
        [int]$TimeoutSeconds = 120,
        [int]$IntervalMs = 500,
        [string]$Description = 'condition'
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (& $Condition) { return $true }
        Start-Sleep -Milliseconds $IntervalMs
    }
    throw "Timed out waiting for $Description (${TimeoutSeconds}s)."
}

function Get-FileSpecEntry {
    param(
        [Parameter(Mandatory)][pscustomobject]$Spec,
        [Parameter(Mandatory)][string]$Key
    )
    foreach ($prop in $Spec.files.PSObject.Properties) {
        if ($prop.Name -eq $Key) { return $prop.Value }
    }
    throw "Missing patch spec entry for '$Key'"
}

function Get-BazaarRendererProcesses {
    param([Parameter(Mandatory)][string]$ExtensionId)
    return Get-CimInstance Win32_Process -Filter "Name = 'OverwolfBrowser.exe'" |
        Where-Object { $_.CommandLine -and $_.CommandLine -like "*$ExtensionId*" }
}
