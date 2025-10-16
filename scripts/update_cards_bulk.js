// scripts/update_cards_bulk.js
// Sync Firestore `cards/*` docs to match Storage paths under cards/public/<folder>/<tier>/front.png|back.png
// - Bumps artVersion so apps refresh cached art
// - Preserves minted/next_serial if they already exist for limited tiers
// - Uses Application Default Credentials (run: gcloud auth application-default login)

const admin = require("firebase-admin");
admin.initializeApp({ credential: admin.credential.applicationDefault() });
const db = admin.firestore();

// Edit this list as you add cards. `folder` is only needed when it differs from the doc ID.
const CARDS = [
  // Butler (unlimited)
  { id: "caryophyllene", tier: "Butler" },
  { id: "limonene",      tier: "Butler" },
  { id: "myrcene",       tier: "Butler" },
  { id: "ocimene",       tier: "Butler" },
  { id: "pinene",        tier: "Butler" },

  // Rare (limited)
  { id: "linalool",      tier: "Rare", total: 250 },
  { id: "humulene",      tier: "Rare", total: 250 },
  { id: "terpinolene",   tier: "Rare", total: 250 },

  // Epic (ultra-limited)
  { id: "epic_beta_tester", folder: "beta_tester", tier: "Epic", total: 25 },
];

function folderName(card) {
  return card.folder ? card.folder : card.id; // default folder = id
}
function title(s) {
  if (!s) return s;
  return s[0].toUpperCase() + s.slice(1);
}

// Optional: dry run (no writes) -> `node scripts/update_cards_bulk.js --dry`
const DRY = process.argv.includes("--dry");

async function upsertCard(card) {
  const { id, tier } = card;
  const folder = folderName(card);
  const frontPath = `cards/public/${folder}/${tier.toLowerCase()}/front.png`;
  const backPath  = `cards/public/${folder}/${tier.toLowerCase()}/back.png`;

  const ref = db.collection("cards").doc(id);
  const snap = await ref.get();
  const prev = snap.exists ? snap.data() : {};

  // Compute artVersion: bump whatever version field you were using
  const prevArt =
    typeof prev?.artVersion === "number"
      ? prev.artVersion
      : typeof prev?.version === "number"
      ? prev.version
      : 0;
  const artVersion = prevArt + 1;

  const payload = {
    name:
      tier +
      " " +
      (id === "epic_beta_tester" ? "Beta Tester" : title(id)),
    terpene: id === "epic_beta_tester" ? "Beta Tester" : title(id),
    rarity: tier, // you standardized on 'rarity' field
    enabled: true,
    drop_status: "live",
    frontPath,
    backPath,
    artVersion,
  };

  // Limited tiers keep supply; preserve minted/next_serial if present
  if (tier !== "Butler") {
    const supply = prev?.supply || {};
    payload.supply = {
      total:
        typeof card.total === "number"
          ? card.total
          : typeof supply.total === "number"
          ? supply.total
          : 0,
      minted: typeof supply.minted === "number" ? supply.minted : 0,
      next_serial:
        typeof supply.next_serial === "number" ? supply.next_serial : 1,
    };
  }

  if (DRY) {
    console.log(
      `[DRY] cards/${id} → ${frontPath} | artVersion ${prevArt}→${artVersion}`
    );
    return;
  }

  await ref.set(payload, { merge: true });
  console.log(`✅ cards/${id} → ${frontPath} | artVersion ${prevArt}→${artVersion}`);
}

(async function run() {
  try {
    for (const card of CARDS) {
      await upsertCard(card);
    }
    console.log("Done.");
  } catch (e) {
    console.error("❌ Error:", e);
    process.exit(1);
  }
  process.exit(0);
})();