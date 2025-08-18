// functions/index.js
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

if (!admin.apps.length) admin.initializeApp();

/**
 * Demo catalog — feel free to tweak the lists.
 * Key names (lowercase) are the canonical effect keys we return in `effectKey`.
 */
const CATALOG = {
  euphoric: [
    "Blue Dream",
    "Green Crack",
    "Super Lemon Haze",
    "Pineapple Express",
    "Maui Wowie",
  ],
  relaxing: [
    "Granddaddy Purple",
    "Northern Lights",
    "Afghan Kush",
    "GMO",
    "LA Confidential",
  ],
  creative: ["Durban Poison", "Jack Herer", "Chocolope", "Tangie", "Cinex"],
  focus: ["Harlequin", "Cinex", "Sour Diesel", "Jack the Ripper", "ACDC"],
  talkative: [
    "Super Silver Haze",
    "Strawberry Cough",
    "Blue Dream",
    "XJ-13",
    "Green Crack",
  ],
  sleepy: [
    "Bubba Kush",
    "9 Pound Hammer",
    "God's Gift",
    "Skywalker OG",
    "Purple Kush",
  ],
  calm: [
    "Harle-Tsu",
    "Cannatonic",
    "Ringo's Gift",
    "Remedy",
    "Charlotte's Web",
  ],

  // NEW: keep “uplifted” distinct from “euphoric”
  uplifted: [
    "Blue Dream",
    "Super Lemon Haze",
    "Green Crack",
    "Pineapple Express",
    "Maui Wowie",
  ],
};

/**
 * Synonyms → canonical keys.
 * NOTE: we intentionally DO NOT map "uplifted" to "euphoric" anymore.
 */
const SYNONYMS = {
  happy: "euphoric",
  relaxed: "relaxing",
  chill: "relaxing",
  creative: "creative",
  focused: "focus",
  concentration: "focus",
  talkative: "talkative",
  social: "talkative",
  sleepy: "sleepy",
  sedated: "sleepy",
  calm: "calm",
  anxiety: "calm",
};

function titleCase(s) {
  return String(s || "")
    .toLowerCase()
    .replace(/\b\w/g, (m) => m.toUpperCase());
}

function normEffect(s) {
  const k = String(s || "")
    .trim()
    .toLowerCase();
  // If user typed a key we actually support, keep it as-is.
  if (Object.prototype.hasOwnProperty.call(CATALOG, k)) return k;
  // Otherwise fall back to synonyms…
  const mapped = SYNONYMS[k];
  if (mapped && Object.prototype.hasOwnProperty.call(CATALOG, mapped))
    return mapped;
  // …and finally a safe default.
  return "euphoric";
}

// tiny seeded RNG for stable-but-varied picks in short windows
function rngFrom(seedStr) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < seedStr.length; i++)
    h = Math.imul(h ^ seedStr.charCodeAt(i), 16777619);
  return function () {
    h += 0x6d2b79f5;
    let t = Math.imul(h ^ (h >>> 15), 1 | h);
    t ^= t + Math.imul(t ^ (t >>> 7), 61 | t);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function sampleDistinct(arr, n, rng) {
  const copy = arr.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy.slice(0, Math.min(n, copy.length));
}

exports.conciergeSuggest = onCall(
  { region: "us-central1" },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Please sign in.");

    const effectRaw = request.data?.effect;
    const key = normEffect(effectRaw);
    const pool = CATALOG[key] || CATALOG.euphoric;

    // Seed with uid + effect + minute for variety but stability in a short window
    const seed = `${uid}|${key}|${new Date().toISOString().slice(0, 16)}`;
    const rng = rngFrom(seed);
    const picks = sampleDistinct(pool, 3, rng);

    const list =
      picks.length === 1
        ? picks[0]
        : `${picks.slice(0, -1).join(", ")}, and ${picks[picks.length - 1]}`;
    const speechText = `Based on feeling ${titleCase(key)}, your Butler recommends ${list}.`;

    logger.info("conciergeSuggest", { uid, effectRaw, effectKey: key, picks });

    return {
      ok: true,
      effectRequested: effectRaw ?? "",
      effectKey: key, // <- will be "uplifted" when user selects Uplifted
      recommendations: picks.map((name) => ({ name })),
      speechText,
      transcript: speechText,
    };
  },
);
