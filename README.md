# Tarkov Bazaar Flea Market Compatibility Patch

Community-maintained compatibility patch for **Tarkov Bazaar 0.10.6** (Overwolf extension ID `fnnjifdjkpmdammelodcpfildlfobmoicbclpofl`).

This package patches **your locally installed copy** of Tarkov Bazaar. It does **not** redistribute proprietary Tarkov Bazaar application files.

## What this fixes

Tarkov Bazaar receives current Flea Market prices from its backend inside `item.sellFor` (vendor name `"Flea Market"`), but version **0.10.6** does not map that value into `marketPrice` during normal bulk item loading. The UI then shows `"-"` even when trader prices work.

This patch adds a **Flea Market `sellFor` fallback** to the existing `marketPrice` priority chain in:

- `js/desktop.js`
- `js/in_game.js`

## Symptoms

- Trader / vendor prices may work.
- Flea Market price shows as `-`.
- Backend and network may still be healthy.

## Requirements

- Windows with Overwolf installed
- Tarkov Bazaar **0.10.6** installed
- PowerShell 5.1+
- Optional: Node.js (for `node --check` syntax validation)

## Quick start (recommended)

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd path\to\tarkov-bazaar-flea-fix
.\scripts\Launch-Patched-Bazaar.ps1
```

This:

1. ensures Overwolf is running;
2. applies the patch idempotently;
3. stops only Tarkov Bazaar `OverwolfBrowser.exe` renderer processes;
4. relaunches Bazaar through `OverwolfLauncher.exe`.

## Manual apply

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\Apply-Fix.ps1
```

Then use the proven relaunch workaround (see `Launch-Patched-Bazaar.ps1`) or restart only the Bazaar renderer.

## Restore originals

```powershell
.\scripts\Restore-Original.ps1
```

Restores from package backups (`*.fleafix.bak`) or verified legacy `*.bak` files when available.

## Verify (read-only)

```powershell
.\scripts\Verify-Installation.ps1
```

## Known limitation

A **full Overwolf restart** may restore signed original Tarkov Bazaar bundles from Overwolf's integrity mechanism.

After a full Overwolf restart, run:

```powershell
.\scripts\Launch-Patched-Bazaar.ps1
```

again.

## Security / transparency

- Does **not** replace the Bazaar backend URL
- Does **not** redirect network traffic
- Does **not** modify Escape from Tarkov
- Does **not** modify `_metadata\verified_contents.json` or `PackagesCache\app.opk`
- Only patches two local JavaScript bundles using readable PowerShell
- Verifies known original SHA-256 hashes before first modification
- Creates backups before patching

## Package contents

| Path | Purpose |
|------|---------|
| `scripts/Apply-Fix.ps1` | Idempotent patcher |
| `scripts/Restore-Original.ps1` | Rollback |
| `scripts/Launch-Patched-Bazaar.ps1` | Apply + relaunch workflow |
| `scripts/Verify-Installation.ps1` | Read-only status |
| `scripts/Create-Release.ps1` | Build distributable ZIP |
| `patch/patch-spec.json` | Machine-readable patch metadata |
| `docs/` | Root cause and developer handoff |

## For developers

See `docs/DEVELOPER_HANDOFF.md` and `docs/ROOT_CAUSE.md`.

## License / notice

See `LICENSE-or-NOTICE.md`.
