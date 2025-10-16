// tools/import_strains.mjs
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import fs from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

// Resolve this script's folder
const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

// Init Firebase Admin
initializeApp({ credential: applicationDefault() });
const db = getFirestore();

// Load JSONL file sitting next to this script
const filePath = join(__dirname, 'strains_seed_catalog.jsonl');
const lines = fs.readFileSync(filePath, 'utf8').trim().split('\n');

console.log(`🚀 Importing ${lines.length} strains from ${filePath} ...`);

let i = 0;
for (const line of lines) {
  i++;
  const doc = JSON.parse(line);
  const id = doc.id;

  await db.collection('strains').doc(id).set(
    {
      ...doc,
      createdAt: new Date(),
      updatedAt: new Date(),
    },
    { merge: true }
  );

  if (i % 10 === 0 || i === lines.length) {
    console.log(`✅ Imported ${i}/${lines.length}`);
  }
}

console.log('🎉 Done seeding strains into Firestore!');
