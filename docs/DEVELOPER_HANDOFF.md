# Developer handoff — Flea Market `marketPrice` regression (0.10.6)

## Problem statement

Tarkov Bazaar **0.10.6** fails to display Flea Market prices for many items. Trader prices may still appear. UI shows `"-"` for market price.

## Confirmed root cause

1. Normal bulk loading uses constant items only; mapper history argument is always `[]`.
2. Current constant API provides Flea price in `item.sellFor` (`vendor.name === "Flea Market"`).
3. Legacy bulk price fields used by the mapper are no longer present on constant items.
4. Client excludes Flea Market from `sellFor` when computing **vendor** price but never uses it for **market** price.
5. Result: `marketPrice === null`.

## Minimal conceptual fix

```js
function getFleaPrice(item) {
    const entry = (item.sellFor || []).find(entry =>
        entry &&
        entry.vendor &&
        typeof entry.vendor.name === 'string' &&
        entry.vendor.name.toLowerCase().replace(/\s/g, '') === 'fleamarket'
    );
    return normalize(entry?.price);
}

const marketPrice =
    latestHistory?.priceMin ??
    normalize(item.lastLowPrice) ??
    normalize(item.avg24hPrice) ??
    getFleaPrice(item) ??
    normalize(item.marketPrice) ??
    normalize(item.priceMin) ??
    normalize(item.price) ??
    null;
```

**Important:** Do not modify the separate `suggestedPrice` chain, which also references `avg24hPrice` later in the same mapper.

## Exact minified 0.10.6 replacements

### `js/desktop.js` — `marketPrice` chain

Anchor:

```text
const w=t[t.length-1],x=
```

Replace **only** the `marketPrice` occurrence of:

```js
f(e.avg24hPrice)
```

with:

```js
(null!=f(e.avg24hPrice)?f(e.avg24hPrice):f(((((e.sellFor||[]).find((e=>e&&e.vendor&&"string"==typeof e.vendor.name&&"fleamarket"===e.vendor.name.toLowerCase().replace(/\s/g,""))))||{}).price)))
```

### `js/in_game.js` — `marketPrice` chain

Anchor:

```text
const h=I[I.length-1],M=
```

Replace **only** the `marketPrice` occurrence of:

```js
G(A.avg24hPrice)
```

with:

```js
(null!=G(A.avg24hPrice)?G(A.avg24hPrice):G(((((A.sellFor||[]).find((A=>A&&A.vendor&&"string"==typeof A.vendor.name&&"fleamarket"===A.vendor.name.toLowerCase().replace(/\s/g,""))))||{}).price)))
```

## Known original hashes (0.10.6)

| File | SHA-256 |
|------|---------|
| `js/desktop.js` | `B97DDA4B354985B5C4AA68F6FDED9232ED0297360C83D0DA8F6A72CD46A93274` |
| `js/in_game.js` | `18C7D57147D328441C7EBF7DAD1AA788562CEAA4F63EA50597534E927761D452` |

Sizes: desktop **7,297,957** bytes; in_game **34,605,686** bytes.

## Runtime evidence

With backend constant data containing only Flea entries in `sellFor`:

- Unpatched mapper: `marketPrice = null`
- Patched mapper: `marketPrice = sellFor[Flea Market].price`
- UI renders numeric value instead of `-`

## Regression test recommendations

1. Item with only Flea + trader in `sellFor`, no legacy fields → `marketPrice` = Flea price; `vendorPrice` = best trader.
2. Item with `avg24hPrice` and Flea → `marketPrice` prefers `avg24hPrice`.
3. Item with history array populated → `latestHistory.priceMin` still wins.
4. PVP and PVE constant modes.
5. Desktop list, in-game overlay, and detected-item flows.
6. `suggestedPrice` chain unchanged.

## Distribution note

Community patch package applies these replacements locally with hash verification. Official fix should be implemented in source (not minified hand-edit) for next release.

## Extension metadata

- Extension ID: `fnnjifdjkpmdammelodcpfildlfobmoicbclpofl`
- Affected version: `0.10.6`
- Endpoint: `GET /{lang}/data/constant/{pvp|pve}`
