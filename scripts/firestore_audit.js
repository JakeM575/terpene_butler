// scripts/firestore_audit.js
// Simple Firestore audit script to check `products` docs for edible + enabled
// Usage:
//   1) npm install firebase-admin --no-save
//   2) node scripts/firestore_audit.js

const fs = require('fs');
const path = require('path');

const keyPath = path.resolve(__dirname, '..', 'serviceAccountKey.json');
if (!fs.existsSync(keyPath)) {
  console.error('serviceAccountKey.json not found at repo root. Place your service account JSON at:', keyPath);
  process.exit(2);
}

const admin = require('firebase-admin');
const key = require(keyPath);

admin.initializeApp({ credential: admin.credential.cert(key) });
const db = admin.firestore();

async function run() {
  try {
    console.log('Query: type=="edible" AND enabled==true (collection: products)');
    const q = db.collection('products')
      .where('type', '==', 'edible')
      .where('enabled', '==', true);

    const snap = await q.get();
    console.log(`Found ${snap.size} documents matching (type==edible && enabled==true)`);

    const samples = [];
    snap.forEach(doc => {
      if (samples.length < 10) {
        const d = doc.data();
        samples.push({
          id: doc.id,
          name: d.name || null,
          type: d.type || null,
          enabled: d.enabled || null,
          form: d.form || null,
          heroAiPath: d.heroAiPath || null,
          heroAiUrl: d.heroAiUrl || null,
        });
      }
    });

    if (samples.length) {
      console.log('\nExamples (first up to 10):');
      samples.forEach(s => console.log(JSON.stringify(s, null, 2)));
    } else {
      console.log('\nNo sample documents to show.');
    }

    // Diagnostic: how many 'edible' regardless of enabled?
    const q2 = db.collection('products').where('type', '==', 'edible');
    const snap2 = await q2.get();
    console.log(`\nTotal documents with type=="edible" (regardless of enabled): ${snap2.size}`);

    // Find docs where type==edible and enabled==true but missing both hero fields
    const missingHero = [];
    snap.forEach(doc => {
      const d = doc.data();
      if (!d.heroAiPath && !d.heroAiUrl) missingHero.push(doc.id);
    });
    console.log(`\nProducts that match (edible+enabled) but have no heroAiPath/heroAiUrl: ${missingHero.length}`);
    if (missingHero.length && missingHero.length <= 20) console.log('IDs:', missingHero.join(', '));

    // Check for unexpected form values among edible docs
    const forms = new Map();
    snap2.forEach(doc => {
      const d = doc.data();
      const f = (d.form || '').toString();
      forms.set(f, (forms.get(f) || 0) + 1);
    });
    console.log('\nForm value distribution for all edible docs:');
    for (const [k, v] of forms.entries()) console.log(`  "${k}" => ${v}`);

    console.log('\nAudit complete. If the first query returned 0 results, the problem is data (no enabled edibles).');
    process.exit(0);
  } catch (e) {
    console.error('Error during audit:', e && e.stack ? e.stack : e);
    process.exit(3);
  }
}

run();
