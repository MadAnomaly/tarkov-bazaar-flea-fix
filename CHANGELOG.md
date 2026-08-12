# Changelog

## v1 (0.10.6-v1)

- Added Flea Market `sellFor` fallback to desktop `marketPrice` calculation.
- Added equivalent fallback to in-game `marketPrice` calculation.
- Added original-file SHA-256 verification for `js/desktop.js` and `js/in_game.js`.
- Added semantic/idempotent patch detection (not size-based).
- Added safe backup/restore tooling (`*.fleafix.bak`).
- Added Overwolf runtime relaunch helper (`Launch-Patched-Bazaar.ps1`).
- Added read-only installation verifier.
- Added developer root-cause documentation.
- Added release packaging script and checksum generation.
- Added synthetic market-price priority fixture tests.

### Investigation-only artifacts (not in production patch)

Earlier debugging used temporary console/file diagnostics (`BazaarFixDebug`, disk probes, M4A1 logging). Those are **excluded** from this package's patch output.
