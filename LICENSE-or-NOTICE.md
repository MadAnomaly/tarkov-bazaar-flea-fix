# Notice

This project is an independent compatibility patch for the Overwolf application **Tarkov Bazaar** by Chaisoft.

## What this is

- A documented, reversible modification to **locally installed** JavaScript bundles.
- Patch tooling and technical documentation for developers and affected users.

## What this is not

- An official release from Chaisoft / Tarkov Bazaar developers.
- A redistribution of Tarkov Bazaar binaries, images, fonts, OPK packages, or full JS bundles.
- A modification to Escape from Tarkov or its game files.

## Third-party software

Tarkov Bazaar, Overwolf, and Escape from Tarkov are trademarks/properties of their respective owners. This package is not endorsed by them.

## Your responsibilities

- Use at your own risk.
- Verify hashes and scripts before applying.
- Restore originals with `Restore-Original.ps1` if needed.

## Patch scope

Only the `marketPrice` fallback chain in `js/desktop.js` and `js/in_game.js` is modified. Network endpoints, Redux behavior, OCR, caching logic, and vendor price calculation are not intentionally changed.
