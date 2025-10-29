// scripts/storage_list.js
// Lists objects under app_images/edibles in the default bucket using serviceAccountKey.json
// Usage:
//   npm install firebase-admin --no-save
//   node scripts/storage_list.js

const fs = require('fs');
const path = require('path');
const keyPath = path.resolve(__dirname, '..', 'serviceAccountKey.json');
if (!fs.existsSync(keyPath)) {
  console.error('serviceAccountKey.json missing at', keyPath);
  process.exit(2);
}

const admin = require('firebase-admin');
const key = require(keyPath);
admin.initializeApp({ credential: admin.credential.cert(key), storageBucket: (key.project_id || 'terpene-butler') + '.appspot.com' });
const storage = admin.storage();

async function run() {
  try {
    const bucket = storage.bucket();
    console.log('Using bucket:', bucket.name);
    const [files] = await bucket.getFiles({ prefix: 'app_images/edibles/' });
    console.log('Found', files.length, 'files under app_images/edibles/');
    files.forEach(f => console.log(' -', f.name));
  } catch (e) {
    console.error('Error listing storage:', e && e.stack ? e.stack : e);
    process.exit(3);
  }
}

run();
