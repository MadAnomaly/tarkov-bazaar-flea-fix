# Root cause — Tarkov Bazaar 0.10.6 Flea Market display regression

## Summary

Flea Market prices stopped appearing because the **backend constant payload shape changed** while the **client `marketPrice` mapper** still expected legacy bulk price fields and never reused the Flea Market entry already present in `sellFor`.

## Original client flow (bulk load)

1. `ItemDataFetcher.ensureStaticItems()` loads `GET /{lang}/data/constant/{mode}` (with hash/cache).
2. `fetchItems()` maps each constant item through an inline mapper with **empty history** (`history = []`).
3. `marketPrice` is derived from a fallback chain.
4. Mapped items populate Redux (`setScrapedItems`) and UI.

Historical bulk merge (`/data/historical/...`) is **not** performed during normal initialization.

## Original `marketPrice` priority

```text
latestHistory.priceMin
-> lastLowPrice
-> avg24hPrice
-> legacy marketPrice (item.marketPrice)
-> priceMin
-> price
-> null
```

Because `fetchItems()` passes `[]` as history, `latestHistory.priceMin` is never available on the bulk path.

## Backend change (confirmed)

Current constant payloads include Flea Market price in:

```json
{
  "sellFor": [
    {
      "vendor": { "name": "Flea Market" },
      "price": 23000
    }
  ]
}
```

Legacy bulk fields (`avg24hPrice`, `historicalPrices`, `lastLowPrice`, etc.) are absent from constant items.

## Client behavior that caused null `marketPrice`

The mapper **filters out** `"Flea Market"` from `sellFor` when computing **vendor/trader price** (correct for `vendorPrice`).

It does **not** read the Flea Market `sellFor` entry for `marketPrice`.

With empty history and missing legacy fields:

```text
valid Flea price in sellFor -> marketPrice = null -> UI shows "-"
```

## Corrected priority

```text
latestHistory.priceMin
-> lastLowPrice
-> avg24hPrice
-> sellFor["Flea Market"].price
-> legacy marketPrice
-> priceMin
-> price
-> null
```

## Runtime evidence

With the compatibility patch applied and Bazaar relaunched after Overwolf startup:

- `sellFor` contains Flea Market entries at runtime
- mapper `resultingMarketPrice` matches Flea price when legacy fields are absent
- UI displays the numeric Flea price instead of `-`

## Not the root cause

- Bazaar backend unreachable (health and constant endpoints responded)
- `json.tarkov.dev` item ID resolution (separate on-demand history path)
- Vendor price calculation (continues to exclude Flea Market by design)

## Overwolf integrity note

Full Overwolf restart may restore signed originals. Patch must be reapplied using the documented relaunch workflow.
