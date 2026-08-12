# Patch specification

This directory contains machine-readable patch metadata only.

## `patch-spec.json`

Defines:

- supported extension version (`0.10.6`)
- original SHA-256 hashes for `js/desktop.js` and `js/in_game.js`
- anchored search/replace strings for the `marketPrice` fallback chain
- patch detection markers (semantic, not size-based)
- `suggestedPrice` guard strings used to prove the second `avg24hPrice` occurrence is untouched

The patcher applies replacements only when:

1. the `marketPrice` anchor is present;
2. the full before/after context matches a clean original baseline;
3. the patch marker is not already present.

No proprietary Tarkov Bazaar bundle contents are stored in this directory.
