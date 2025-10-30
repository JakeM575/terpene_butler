/**
 * tools/backfill_edible_names.js
 * ----------------------------------------
 * Auto-fills missing product names in Firestore `products` collection
 * where `type == 'edible'` and `name` is empty or missing.
 *
 * Usage:
 *   unset GOOGLE_APPLICATION_CREDENTIALS   # optional, if you want to use gcloud auth
 *   node tools/backfill_edible_names.js
 */

import admin from "firebase-admin";

// Support both .js and .mjs execution
import { createRequire } from "module";
const require = createRequire(import.meta.url);

if (!admin.apps.length) {
  admin.initializeApp({
    credential: admin.credential.applicationDefault(),
  });
}

const db = admin.firestore();

function humanizeForm(form) {
  if (!form) return "";
  const f = form.toString().trim().toLowerCase();
  return f.charAt(0).toUpperCase() + f.slice(1);
}

function titleCase(str) {
  if (!str) return "";
  return str
    .split(/[\s_\-]+/)
    .map((s) => s.charAt(0).toUpperCase() + s.slice(1))
    .join(" ");
}

async function run() {
  const snap = await db
    .collection("products")
    .where("type", "==", "edible")
    .get();

  console.log(`Found ${snap.size} edible docs.`);
  let updated = 0;

  for (const doc of snap.docs) {
    const d = doc.data();
    const hasName = d.name && d.name.trim() !== "";

    if (hasName) continue;

    const form = humanizeForm(d.form || "Edible");
    let name = titleCase(d.slug || d.pid || d.id || "");

    // fallback to something readable like "Citrus Calm Gummies"
    if (name && !name.toLowerCase().includes(form.toLowerCase())) {
      name = `${name} ${form}s`;
    } else if (!name) {
      name = `${form} ${doc.id.slice(0, 4)}`;
    }

    await doc.ref.update({
      name,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    console.log(`✔ ${doc.id} → "${name}"`);
    updated++;
  }

  console.log(`\n✅ Done. Updated ${updated} products.`);
  process.exit(0);
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
