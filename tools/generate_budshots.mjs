// tools/generate_budshots.mjs
// Generate luxe, photoreal “bud shots” for strains, brand them, and save PNGs.
// Requires: export REPLICATE_API_TOKEN="r8_..."; node >=18; npm i node-fetch@3 sharp

import fs from "fs";
import path from "path";
import fetch from "node-fetch";
import sharp from "sharp";

// ──────────────────────────────────────────────────────────────────────────────
// ENV & CONSTANTS
// ──────────────────────────────────────────────────────────────────────────────
const TOKEN = process.env.REPLICATE_API_TOKEN;
if (!TOKEN) throw new Error("Missing REPLICATE_API_TOKEN");

// Replicate predictions API requires a VERSION hash (not a model name).
// Override with REPLICATE_MODEL_VERSION if you want to pin a newer one later.
const MODEL_VERSION =
  process.env.REPLICATE_MODEL_VERSION ||
  "80a09d66baa990429c2f5ae8a4306bf778a1b3775afd01cc2cc8bdbe9033769c"; // Flux 1.1 Pro (current)

const JSONL       = process.env.STR_JSONL || "tools/strains_seed_catalog.jsonl"; // or tools/hero_strains.jsonl
const OUT_DIR     = process.env.STR_OUT   || "out_budshots";
const WIDTH       = Number(process.env.WIDTH       || 1024);
const HEIGHT      = Number(process.env.HEIGHT      || 1024);
const GUIDANCE    = Number(process.env.GUIDANCE    || 3.9);  // slightly higher for crisp macro
const NUM         = Number(process.env.NUM         || 1);
const CONCURRENCY = Number(process.env.CONCURRENCY || 2);
const SEED        = process.env.SEED !== undefined ? Number(process.env.SEED) : 12345; // lock for consistency
const STOP_AFTER  = process.env.STOP_AFTER ? Number(process.env.STOP_AFTER) : 0; // 0 = no cap

// Subtle brand overlay (Butler monogram)
const ADD_OVERLAY = (process.env.ADD_OVERLAY ?? "true") === "true";
const MONOGRAM    = process.env.MONOGRAM || "assets/images/monogram_leaf_only_dark.png";

// Optional include filter: comma-separated ids (e.g., "forbidden_fruit,alien_og")
const INCLUDE_IDS = (process.env.STR_INCLUDE || "")
  .split(",")
  .map(s => s.trim().toLowerCase())
  .filter(Boolean);

// ──────────────────────────────────────────────────────────────────────────────
// BRANDED PROMPTING (Luxury Butler look)
// ──────────────────────────────────────────────────────────────────────────────
function basePrompt(name) {
  return `
    premium cannabis product photography, ${name} dense frosty nug,
    shot on black velvet backdrop with gold rim lighting,
    cinematic studio setup, shallow depth of field (macro),
    ultra sharp trichomes, glossy resin sparkle,
    tasteful contrast, clean composition, high-end, exclusive
  `.trim();
}

// Strict negative prompt to avoid props/artifacts
function negativePrompt() {
  return [
    "text","watermark","logo","label","jar","hand","fingers","human",
    "package","bag","tin","scale","tray","pipe","grinder",
    "blurry","noisy","flat lighting","overexposed","underexposed",
    "collage","frame","border",
    "cartoon","anime","3d","cgi","illustration","painting",
    "leaves-only"
  ].join(", ");
}

// Hero strain cues layered on top of luxury base
function heroCues(name) {
  const n = name.toLowerCase();
  if (/(^|\b)forbidden\s+fruit\b/.test(n))
    return "purple + orange pistils, grape-cherry undertones, glossy resin";
  if (/(^|\b)alien\s*og\b/.test(n))
    return "lime-green bud, thick orange hairs, heavy trichome coverage, crisp micro-detail";
  if (/(^|\b)gelato\b/.test(n))
    return "dessert-sweet vibe, lavender frost tones, creamy highlights";
  if (/(^|\b)(girl\s*scout\s*cookies|gsc)\b/.test(n))
    return "earthy sweet dough vibe, dark green with subtle purple flecks, dense structure";
  return "";
}

// Final prompt builder: base + hero cues + subtle terp/flavor hints (optional)
function promptFor(name, type, terps = [], flavors = []) {
  const hero = heroCues(name);
  const terp = Array.isArray(terps)   ? terps.slice(0, 2).join(", ")   : "";
  const flav = Array.isArray(flavors) ? flavors.slice(0, 2).join(", ") : "";
  return [
    basePrompt(`${name} cannabis bud`),
    hero && `, ${hero}`,
    terp && `, hints of: ${terp}`,
    flav && `, flavor vibe: ${flav}`
  ].filter(Boolean).join("");
}

// ──────────────────────────────────────────────────────────────────────────────
function sid(nameOrId) {
  return (nameOrId || "")
    .toString()
    .toLowerCase()
    .replace(/\s+/g, "_")
    .replace(/[^a-z0-9_]/g, "");
}

const sleep = (ms) => new Promise(r => setTimeout(r, ms));

// ──────────────────────────────────────────────────────────────────────────────
// REPLICATE API (predictions)
// ──────────────────────────────────────────────────────────────────────────────
async function runReplicate(prompt) {
  const body = {
    version: MODEL_VERSION,
    input: {
      prompt,
      negative_prompt: negativePrompt(),
      width: WIDTH,
      height: HEIGHT,
      num_outputs: NUM,
      guidance_scale: GUIDANCE,
      ...(SEED !== undefined ? { seed: SEED } : {})
    }
  };

  const res = await fetch("https://api.replicate.com/v1/predictions", {
    method: "POST",
    headers: {
      Authorization: `Token ${TOKEN}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify(body)
  });

  if (!res.ok) {
    const txt = await res.text();
    throw new Error(`Replicate create failed: ${res.status} ${txt}`);
  }
  const pred = await res.json();

  // Poll until complete
  const url = pred.urls.get;
  let tries = 0;
  while (true) {
    const r = await fetch(url, { headers: { Authorization: `Token ${TOKEN}` } });
    const p = await r.json();

    if (p.status === "succeeded") return p.output;      // array of URLs
    if (p.status === "failed" || p.status === "canceled")
      throw new Error(`Generation failed: ${p.status}`);

    // backoff a bit while waiting
    await sleep(Math.min(4000, 1000 + tries * 250));
    tries++;
  }
}

async function downloadToBuffer(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`download failed ${r.status}`);
  const ab = await r.arrayBuffer();
  return Buffer.from(ab);
}

async function brandImage(buf) {
  let img = sharp(buf).resize(WIDTH, HEIGHT, { fit: "cover" });

  if (ADD_OVERLAY && fs.existsSync(MONOGRAM)) {
    const overlay = await sharp(MONOGRAM)
      .resize(WIDTH, HEIGHT)
      .ensureAlpha()
      .png()
      .toBuffer();

    img = img.composite([
      { input: overlay, gravity: "center", blend: "overlay", opacity: 0.18 }
    ]);
  }

  return await img.png().toBuffer();
}

// ──────────────────────────────────────────────────────────────────────────────
// MAIN
// ──────────────────────────────────────────────────────────────────────────────
async function main() {
  fs.mkdirSync(OUT_DIR, { recursive: true });

  // Load JSONL
  const lines = fs.readFileSync(JSONL, "utf8")
    .split("\n")
    .map(l => l.trim())
    .filter(Boolean);

  // Parse jobs
  let jobs = lines.map((line) => {
    const doc = JSON.parse(line);
    const id  = sid(doc.id || doc.name);
    return { id, doc };
  });

  // Optional include filter
  if (INCLUDE_IDS.length) {
    jobs = jobs.filter(j => INCLUDE_IDS.includes(j.id));
  }

  // Optional stop-after cap
  if (STOP_AFTER > 0) {
    jobs = jobs.slice(0, STOP_AFTER);
  }

  console.log(
    `Generating ${jobs.length} strains → version=${MODEL_VERSION.slice(0, 12)}…, guidance=${GUIDANCE}, concurrency=${CONCURRENCY}${SEED !== undefined ? `, seed=${SEED}` : ""}, overlay=${ADD_OVERLAY}`
  );

  // Create striped queues for concurrency
  const queues = Array.from({ length: CONCURRENCY }, (_, n) =>
    jobs.filter((_, i) => i % CONCURRENCY === n)
  );

  let counter = 0;
  let saved   = 0;

  async function worker(queue, idx) {
    for (const { id, doc } of queue) {
      counter++;
      const name   = doc.name || id;
      const prompt = promptFor(name, doc.type || "", doc.terpenes || [], doc.flavors || []);

      console.log(`(${counter}/${jobs.length}) [w${idx}] ${name} → generating…`);
      try {
        const outputs  = await runReplicate(prompt);
        const firstUrl = Array.isArray(outputs) ? outputs[0] : outputs;
        const raw      = await downloadToBuffer(firstUrl);
        const branded  = await brandImage(raw);
        const outPath  = path.join(OUT_DIR, `${id}.png`);
        fs.writeFileSync(outPath, branded);
        saved++;
        console.log(`✓ saved ${outPath}`);
      } catch (e) {
        console.error(`✗ ${name}: ${e.message}`);
      }

      // brief yield to avoid hammering
      await sleep(80);
    }
  }

  await Promise.all(queues.map((q, i) => worker(q, i)));
  console.log(`Done. Saved ${saved}/${jobs.length} → ${path.resolve(OUT_DIR)}`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
