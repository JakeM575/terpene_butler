const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const SERVICE_ACCOUNT = path.resolve(__dirname, '../serviceAccountKey.json');
if (!fs.existsSync(SERVICE_ACCOUNT)) {
  console.error('serviceAccountKey.json not found at repo root.');
  process.exit(2);
}
const sa = require(SERVICE_ACCOUNT);
admin.initializeApp({ credential: admin.credential.cert(sa), storageBucket: 'terpene-butler.firebasestorage.app' });

const bucket = admin.storage().bucket();

// 1x1 PNG (blue) base64 - simple placeholder
const pngBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAACXBIWXMAAAsTAAALEwEAmpwYAAABG0lEQVR4nO3XwQ2AIBBD0Yf//Z0bqQZpJY5nN6mQy4J8z7p3gEAAAAAAAAAAB4Jkwb6m7b9Xq9Xr9er1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1ev1eu1wEAAAAAAAAAADgW9wABAP//AwD0wqkBAAAAAElFTkSuQmCC';
const pngBuffer = Buffer.from(pngBase64, 'base64');

const paths = [
  'app_images/edibles/gummy/hero_ai.png',
  'app_images/edibles/chocolate/hero_ai.png',
  'app_images/edibles/mint/hero_ai.png',
];

(async () => {
  try {
    console.log('Uploading placeholders to bucket:', bucket.name);
    for (const p of paths) {
      const file = bucket.file(p);
      const token = (crypto.randomUUID) ? crypto.randomUUID() : ([1e7]+-1e3+-4e3+-8e3+-1e11).replace(/[018]/g, c=> (c ^ crypto.randomBytes(1)[0] & 15 >> c / 4).toString(16));
      const metadata = {
        metadata: {
          firebaseStorageDownloadTokens: token,
        },
        contentType: 'image/png',
      };
      console.log('-> Uploading', p);
      await file.save(pngBuffer, { metadata, resumable: false });
      console.log('   uploaded and set token');
    }

    console.log('\nVerifying existence:');
    for (const p of paths) {
      try {
        const [e] = await bucket.file(p).exists();
        console.log(p + ': ' + (e ? 'FOUND' : 'MISSING'));
      } catch (err) {
        console.log(p + ': ERROR ->', err.message);
      }
    }

    // regenerate report CSV
    const reportScript = path.resolve(__dirname, 'report_missing_hero_paths.js');
    if (fs.existsSync(reportScript)) {
      console.log('\nRegenerating CSV report...');
      const { execSync } = require('child_process');
      execSync('node ' + reportScript, { stdio: 'inherit' });
    }

    console.log('\nDone.');
    process.exit(0);
  } catch (err) {
    console.error('Failed:', err);
    process.exit(1);
  }
})();
