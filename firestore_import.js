const admin = require("firebase-admin");
const fs = require("fs");

// Load your service account key
const serviceAccount = require("./serviceAccountKey.json");

// Load your JSON data
const data = JSON.parse(fs.readFileSync("./terpenes_firestore_import.json", "utf8"));

// Initialize Firebase Admin
admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
});

const db = admin.firestore();

async function seed() {
  const batch = db.batch();
  const terpenes = Object.entries(data);

  console.log(`🌿 Preparing to import ${terpenes.length} terpenes...`);

  for (const [id, terp] of terpenes) {
    const ref = db.collection("terpenes").doc(id.toLowerCase());
    batch.set(ref, terp);
    console.log(`→ Queued: ${id}`);
  }

  await batch.commit();
  console.log("✅ Terpenes imported successfully!");
}

seed().catch((err) => {
  console.error("🔥 Import failed:", err);
});