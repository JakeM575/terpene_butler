const admin = require("firebase-admin");

// Initialize with application default creds (make sure you’ve run `gcloud auth application-default login`)
admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

const db = admin.firestore();

const cards = {
  // --- Butler Tier (Unlimited) ---
  limonene: {
    name: "Butler Limonene",
    terpene: "Limonene",
    rarity: "Butler",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/limonene/butler/front.png",
    backPath: "cards/public/limonene/butler/back.png",
    artVersion: 1
  },
  caryophyllene: {
    name: "Butler Caryophyllene",
    terpene: "Caryophyllene",
    rarity: "Butler",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/caryophyllene/butler/front.png",
    backPath: "cards/public/caryophyllene/butler/back.png",
    artVersion: 1
  },
  myrcene: {
    name: "Butler Myrcene",
    terpene: "Myrcene",
    rarity: "Butler",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/myrcene/butler/front.png",
    backPath: "cards/public/myrcene/butler/back.png",
    artVersion: 1
  },
  ocimene: {
    name: "Butler Ocimene",
    terpene: "Ocimene",
    rarity: "Butler",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/ocimene/butler/front.png",
    backPath: "cards/public/ocimene/butler/back.png",
    artVersion: 1
  },
  pinene: {
    name: "Butler Pinene",
    terpene: "Pinene",
    rarity: "Butler",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/pinene/butler/front.png",
    backPath: "cards/public/pinene/butler/back.png",
    artVersion: 1
  },

  // --- Rare Tier (Limited) ---
  linalool: {
    name: "Rare Linalool",
    terpene: "Linalool",
    rarity: "Rare",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/linalool/rare/front.png",
    backPath: "cards/public/linalool/rare/back.png",
    artVersion: 1,
    supply: { total: 250, minted: 0, next_serial: 1 }
  },
  humulene: {
    name: "Rare Humulene",
    terpene: "Humulene",
    rarity: "Rare",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/humulene/rare/front.png",
    backPath: "cards/public/humulene/rare/back.png",
    artVersion: 1,
    supply: { total: 250, minted: 0, next_serial: 1 }
  },
  terpinolene: {
    name: "Rare Terpinolene",
    terpene: "Terpinolene",
    rarity: "Rare",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/terpinolene/rare/front.png",
    backPath: "cards/public/terpinolene/rare/back.png",
    artVersion: 1,
    supply: { total: 250, minted: 0, next_serial: 1 }
  },

  // --- Epic Tier (Ultra-Limited) ---
  epic_beta_tester: {
    name: "Epic Beta Tester",
    terpene: "Beta Tester",
    rarity: "Epic",
    enabled: true,
    drop_status: "live",
    frontPath: "cards/public/beta_tester/epic/front.png",
    backPath: "cards/public/beta_tester/epic/back.png",
    artVersion: 1,
    supply: { total: 25, minted: 0, next_serial: 1 }
  }
};

async function run() {
  for (const [id, data] of Object.entries(cards)) {
    await db.collection("cards").doc(id).set(data, { merge: true });
    console.log(`Updated cards/${id}`);
  }
}

run().then(() => process.exit());