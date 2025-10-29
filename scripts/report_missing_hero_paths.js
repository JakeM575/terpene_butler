const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');

const SERVICE_ACCOUNT = path.resolve(__dirname, '../serviceAccountKey.json');
if (!fs.existsSync(SERVICE_ACCOUNT)) {
  console.error('serviceAccountKey.json not found at repo root.');
  process.exit(2);
}
const sa = require(SERVICE_ACCOUNT);
admin.initializeApp({ credential: admin.credential.cert(sa), storageBucket: 'terpene-butler.firebasestorage.app' });

const db = admin.firestore();
const bucket = admin.storage().bucket();

(async () => {
  try {
    const q = await db.collection('products').where('type', '==', 'edible').get();
    const rows = [['id', 'form', 'heroAiPathInDoc', 'expectedHeroAiPath', 'exists']];
    for (const doc of q.docs) {
      const d = doc.data();
      const id = doc.id;
      const rawForm = d.form;
      const form = rawForm ? String(rawForm).trim().toLowerCase() : '';
      const heroInDoc = d.heroAiPath ? String(d.heroAiPath).trim() : '';
      const expected = form ? `app_images/edibles/${form}/hero_ai.png` : '';
      const checkPath = heroInDoc || expected;
      let exists = 'UNKNOWN';
      if (!checkPath) {
        exists = 'MISSING';
      } else {
        try {
          const [e] = await bucket.file(checkPath).exists();
          exists = e ? 'FOUND' : 'MISSING';
        } catch (err) {
          exists = 'ERROR:' + err.message.replace(/\n/g, ' ');
        }
      }
      rows.push([id, form, heroInDoc, expected, exists]);
    }

    const csv = rows.map(r => r.map(c => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n');
    fs.writeFileSync('/tmp/missing_hero_paths.csv', csv);
    console.log('Wrote /tmp/missing_hero_paths.csv with', rows.length - 1, 'rows');
    process.exit(0);
  } catch (err) {
    console.error('Failed:', err);
    process.exit(1);
  }
})();
