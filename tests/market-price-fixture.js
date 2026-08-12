// Synthetic logic test for Flea Market fallback priority.
// This fixture is owned by this project and does not copy proprietary Tarkov Bazaar code.

function normalize(value) {
    if (value == null) return null;
    const n = Number(value);
    return Number.isFinite(n) ? n : null;
}

function getFleaPrice(item) {
    const entry = (item.sellFor || []).find(entry =>
        entry &&
        entry.vendor &&
        typeof entry.vendor.name === 'string' &&
        entry.vendor.name.toLowerCase().replace(/\s/g, '') === 'fleamarket'
    );
    return normalize(entry?.price);
}

function getTopVendorPrice(sellFor) {
    const traders = (sellFor || []).filter(entry => {
        const name = entry?.vendor?.name?.toLowerCase().replace(/\s/g, '') || '';
        return name !== 'fleamarket';
    });
    if (!traders.length) return null;
    return Math.max(...traders.map(t => t.price || 0));
}

function computeMarketPrice(item, history = []) {
    const latest = history[history.length - 1];
    return (
        latest?.priceMin ??
        normalize(item.lastLowPrice) ??
        normalize(item.avg24hPrice) ??
        getFleaPrice(item) ??
        normalize(item.marketPrice) ??
        normalize(item.priceMin) ??
        normalize(item.price) ??
        null
    );
}

const itemFleaOnly = {
    sellFor: [
        { vendor: { name: 'Mechanic' }, price: 8278 },
        { vendor: { name: 'Flea Market' }, price: 23000 }
    ]
};

const itemAvgHigher = {
    avg24hPrice: 27000,
    sellFor: [
        { vendor: { name: 'Mechanic' }, price: 8278 },
        { vendor: { name: 'Flea Market' }, price: 23000 }
    ]
};

const market1 = computeMarketPrice(itemFleaOnly, []);
const vendor1 = getTopVendorPrice(itemFleaOnly.sellFor);
const market2 = computeMarketPrice(itemAvgHigher, []);

let failed = 0;

if (market1 !== 23000) {
    console.error('FAIL flea-only marketPrice expected 23000 got', market1);
    failed++;
}
if (vendor1 !== 8278) {
    console.error('FAIL vendorPrice expected 8278 got', vendor1);
    failed++;
}
if (market2 !== 27000) {
    console.error('FAIL avg24hPrice priority expected 27000 got', market2);
    failed++;
}

if (failed === 0) {
    console.log('ALL FIXTURE TESTS PASSED');
    process.exit(0);
}
console.error('FIXTURE TESTS FAILED:', failed);
process.exit(1);
