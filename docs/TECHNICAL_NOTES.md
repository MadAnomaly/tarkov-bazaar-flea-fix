# Technical notes

## Patch detection

The patcher identifies state semantically:

- **Clean original:** known SHA-256 (optional) + anchored original substring + no patch marker
- **Patched:** unique marker containing `sellFor||[]` + `fleamarket` inside the `marketPrice` ternary
- **Unknown:** diagnostics artifacts, hash mismatch, or altered anchors

File size delta is approximately **+177 bytes per bundle** but must not be used as the sole detector.

## Overwolf runtime workaround

Signed bundles may be restored on full Overwolf startup. Proven workflow:

1. Start Overwolf normally and wait for initialization.
2. Apply patch to `desktop.js` and `in_game.js`.
3. Terminate only `OverwolfBrowser.exe` processes whose command line contains the extension ID.
4. Relaunch: `OverwolfLauncher.exe -launchapp fnnjifdjkpmdammelodcpfildlfobmoicbclpofl`.

## Cache layers (`ItemDataFetcher`)

| Layer | Key / path |
|-------|------------|
| Disk (IO appData) | `tmc_constants_{lang}_{mode}.json` |
| localStorage | `tmc:static-items:{lang}:{mode}` |
| In-memory | `constantCache[lang][mode].items` |

Hash validation: remote `.../constant/{mode}/hash` compared to SHA-256 of cached JSON. Matching hash skips re-download.

Separate OCR `ItemService` uses `tmc_constants_pvp.json` / `tmc_constants_pve.json` without language prefix — not modified by this patch.

## Separate suspected issue (not fixed here)

During investigation, persisted files such as `tmc_constants_en_pvp.json` were observed growing far beyond live API payload size (tens/hundreds of MB vs several MB). This may indicate repeated append behavior in persistence code.

**Status:** separate suspected issue requiring independent investigation. Not confirmed as the Flea Market display regression root cause.

## Integrity metadata

This package intentionally does **not** modify:

- `_metadata\verified_contents.json`
- `PackagesCache\app.opk`

## Node syntax check

When Node.js is available, scripts run `node --check` on patched bundles after modification.
