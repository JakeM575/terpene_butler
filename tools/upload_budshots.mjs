// tools/upload_budshots.mjs
import fs from "fs";
import path from "path";
import { initializeApp, applicationDefault } from "firebase-admin/app";
import { getStorage } from "firebase-admin/storage";
import { getFirestore, FieldValue } from "firebase-admin/firestore";

initializeApp({ credential: applicationDefault(), storageBucket: process.env.FB_STORAGE_BUCKET });

const db = getFirestore();
const bucket = getStorage().bucket();

const FOLDER = "out_budshots";
const STORAGE_PREFIX = "strains/budshots";
const COLLECTION = "strains";

function sid(name) { return name.toLowerCase().replace(/\s+/g, "_").replace(/[^a-z0-9_]/g, ""); }

async function uploadOne(filePath) {
  const base = path.basename(filePath);
  const id = sid(base.replace(/\.png$/i, ""));
  const dest = `${STORAGE_PREFIX}/${id}.png`;

  console.log(`Uploading ${base} → gs://${bucket.name}/${dest}`);
  await bucket.upload(filePath, {
    destination: dest,
    contentType: "image/png",
    metadata: { cacheControl: "public, max-age=31536000" },
  });

  const [signedUrl] = await bucket.file(dest).getSignedUrl({
    action: "read",
    expires: "2099-01-01",
  });

  await db.collection(COLLECTION).doc(id).set({
    image: signedUrl,
    hasImage: true,
    imageUpdatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });

  console.log(`✓ ${id} updated`);
}

async function main() {
  const files = fs.readdirSync(FOLDER).filter(f => f.endsWith(".png"));
  for (const f of files) {
    await uploadOne(path.join(FOLDER, f));
  }
  console.log("All done.");
}
main().catch(e => { console.error(e); process.exit(1); });
