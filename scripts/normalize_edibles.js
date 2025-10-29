#!/usr/bin/env node
// scripts/normalize_edibles.js
// Usage:
//   node scripts/normalize_edibles.js --dry-run
//   node scripts/normalize_edibles.js --apply

const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');

const SERVICE_ACCOUNT = path.resolve(__dirname, '../serviceAccountKey.json');
if (!fs.existsSync(SERVICE_ACCOUNT)) {
  console.error('serviceAccountKey.json not found at repo root. Place your service account JSON at that path.');
  process.exit(2);
}

const serviceAccount = require(SERVICE_ACCOUNT);
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });

const db = admin.firestore();

const allowedForms = new Set(['gummy', 'chocolate', 'tincture', 'beverage', 'capsule']);
const args = process.argv.slice(2);
const doApply = args.includes('--apply');
const dryRun = !doApply;

(async () => {
  console.log(`Connecting to Firestore project: ${serviceAccount.project_id}`);
  const q = db.collection('products').where('type', '==', 'edible').where('enabled', '==', true);
  const snapshot = await q.get();
  console.log(`Found ${snapshot.size} edible documents (enabled==true)`);

  let toUpdate = [];

  snapshot.forEach(doc => {
    const d = doc.data();
    const id = doc.id;
    const rawForm = d.form;
    const parsedForm = (rawForm == null) ? null : String(rawForm).trim().toLowerCase();

    const rawFlavor = d.flavor;
    let parsedFlavor = [];
    if (rawFlavor == null) parsedFlavor = [];
    else if (Array.isArray(rawFlavor)) parsedFlavor = rawFlavor.map(x => String(x).trim()).filter(Boolean);
    else parsedFlavor = String(rawFlavor).split(',').map(s => s.trim()).filter(Boolean);

    const needs = {};
    if (parsedForm && !allowedForms.has(parsedForm)) {
      // form present but not in allowed set -> warn but DO NOT overwrite the stored form
      needs._formWarning = parsedForm;
    } else {
      // Only write normalized form if it maps to an allowed form (safe to change)
      if (d.form !== parsedForm) needs.form = parsedForm;
    }
    if (d.enabled !== true) needs.enabled = true;
    if (!Array.isArray(d.flavor) || d.flavor.length === 0) needs.flavor = parsedFlavor.length ? parsedFlavor : ['signature'];

    // heroAiPath: ensure it looks like app_images/edibles/<form>/hero_ai.png
    const hero = d.heroAiPath ? String(d.heroAiPath).trim() : '';
    const expectedHero = parsedForm ? `app_images/edibles/${parsedForm}/hero_ai.png` : '';
    if (hero !== expectedHero && expectedHero) needs.heroAiPath = expectedHero;

    if (Object.keys(needs).length > 0) {
      toUpdate.push({ id, needs, docRef: doc.ref });
    }
  });

  console.log(`Documents to normalize: ${toUpdate.length}`);
  for (const item of toUpdate) {
    console.log('---');
    console.log('doc:', item.id);
    console.log('changes:', JSON.stringify(item.needs, null, 2));

    if (doApply) {
      const updatePayload = {};
      if (item.needs.form !== undefined) updatePayload.form = item.needs.form;
      if (item.needs.enabled !== undefined) updatePayload.enabled = item.needs.enabled;
      if (item.needs.flavor !== undefined) updatePayload.flavor = item.needs.flavor;
      if (item.needs.heroAiPath !== undefined) updatePayload.heroAiPath = item.needs.heroAiPath;
      updatePayload.updatedAt = admin.firestore.FieldValue.serverTimestamp();

      try {
        await item.docRef.update(updatePayload);
        console.log('Updated', item.id);
      } catch (err) {
        console.error('Failed to update', item.id, err);
      }
    }
  }

  if (dryRun) {
    console.log('\nDry run complete. Re-run with --apply to push changes (requires serviceAccount key).');
  } else {
    console.log('\nApplied changes.');
  }

  process.exit(0);
})();
