// scripts/seed_edibles.js
// Bulk seed Edible products with AI-image flags, idempotent (upsert by slug).
//
// Usage:
//   export GOOGLE_APPLICATION_CREDENTIALS=./serviceAccount.json
//   node scripts/seed_edibles.js

const admin = require('firebase-admin');
const slugify = require('slugify');

try {
  admin.initializeApp({ credential: admin.credential.applicationDefault() });
} catch (_) {}

const db = admin.firestore();

// ------- EDIT ME: your initial SKUs -------
const SEED = [
  {
    brand: 'Butler Atelier',
    name: 'Citrus Calm Gummies',
    form: 'gummy', // gummy | chocolate | mint | beverage | tincture | capsule
    flavor: ['citrus', 'vanilla'],
    terpenes: { limonene: 0.45, linalool: 0.25 },
    cannabinoids: { thc: 5, cbn: 2 }, // mg per piece
    piecesPerPack: 10,
    totalMg: 50,
    markets: ['CA'],
  },
  {
    brand: 'Butler Atelier',
    name: 'Nightcap Chocolate',
    form: 'chocolate',
    flavor: ['cacao', 'lavender'],
    terpenes: { linalool: 0.30, myrcene: 0.20 },
    cannabinoids: { thc: 5, cbn: 2 },
    piecesPerPack: 10,
    totalMg: 50,
    markets: ['CA'],
  },
  {
    brand: 'Butler Atelier',
    name: 'Zest Mint Micro',
    form: 'mint',
    flavor: ['mint', 'citrus'],
    terpenes: { limonene: 0.35, pinene: 0.10 },
    cannabinoids: { thc: 2.5 },
    piecesPerPack: 20,
    totalMg: 50,
    markets: ['CA'],
  },
];

// ------- helper to build product doc -------
function buildDoc(p) {
  return {
    type: 'edible',
    brand: p.brand,
    name: p.name,
    form: p.form,
    flavor: p.flavor || [],
    terpenes: p.terpenes || {},
    cannabinoids: p.cannabinoids || {},
    piecesPerPack: Number(p.piecesPerPack || 0),
    totalMg: Number(p.totalMg || 0),

    // AI-hero image flags (Cloud Function will generate + fill path)
    useAiImage: true,
    heroAiPath: null,
    artVersion: 0,
    regenerateAi: false,

    enabled: true,
    markets: p.markets || [],

    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
}

(async () => {
  const batch = db.batch();
  const col = db.collection('products');

  for (const p of SEED) {
    // Stable doc ID so re-runs update instead of duplicating
    const slug = slugify(`${p.name}-${p.form}`, { lower: true, strict: true });
    const ref = col.doc(slug);
    batch.set(ref, buildDoc(p), { merge: true });
    process.stdout.write(`Queue: ${slug}\n`);
  }

  await batch.commit();
  console.log(`✅ Seed committed: ${SEED.length} docs`);
  process.exit(0);
})().catch((e) => {
  console.error('❌ Seed failed:', e);
  process.exit(1);
});
