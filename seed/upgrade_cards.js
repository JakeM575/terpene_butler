/**
 * seed/upgrade_cards.js
 * Adds/updates fields for all Butler Cards in Firestore.
 */
const admin = require("firebase-admin");
admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});
const db = admin.firestore();

(async () => {
  const cardsSnap = await db.collection("cards").get();
  const batch = db.batch();

  cardsSnap.forEach((doc) => {
    const d = doc.data();
    batch.update(doc.ref, {
      tierColor: d.rarity === "Butler" ? "#C5A253" : "#7C7C7C",
      collection: "Terpene Master Collection",
      series: "Gold Edition",
      rarityScore: d.rarity === "Butler" ? 100 : 75,
      release_date: "2025-10-06",
      version: (d.version ?? 1) + 1,
      updated_at: admin.firestore.FieldValue.serverTimestamp(),
    });
  });

  await batch.commit();
  console.log("✅ Butler cards upgraded with tier color and metadata!");
})();