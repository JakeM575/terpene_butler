import 'dotenv/config';
import fs from 'node:fs';
import { parse } from 'csv-parse/sync';
import OpenAI from 'openai';
import { Storage } from '@google-cloud/storage';
import admin from 'firebase-admin';

const [,, csvPath] = process.argv;
if (!csvPath || !fs.existsSync(csvPath)) {
  console.error('Usage: node scripts/gen-edible-batch.js path/to/products.csv');
  process.exit(1);
}
const apiKey = process.env.OPENAI_API_KEY || '';
if (!apiKey) { console.error('Set OPENAI_API_KEY in .env'); process.exit(1); }
const isProjKey = apiKey.toLowerCase().startsWith('sk-proj-');
const openaiProjectId = process.env.OPENAI_PROJECT_ID || '';
if (isProjKey && !openaiProjectId) {
  console.error('OPENAI_PROJECT_ID is required for sk-proj-* keys'); process.exit(1);
}
const project = process.env.GOOGLE_CLOUD_PROJECT || process.env.GCLOUD_PROJECT;
if (!project) { console.error('Set GOOGLE_CLOUD_PROJECT in .env'); process.exit(1); }

const bucketName = \`\${project}.appspot.com\`;

const openai = new OpenAI({ apiKey, baseURL: 'https://api.openai.com/v1' });
const storage = new Storage();
if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();

function promptFor(form, flavorsArr, terpsArr) {
  const flv = flavorsArr.join(', ');
  const terp = terpsArr.slice(0, 2).join(', ');
  const T = {
    gummy:    (f,t) => \`Luxury product photo of translucent cannabis gummies on a black surface with subtle gold trim. Flavors: \${f}. Cinematic macro lighting, square crop, mood: \${t}.\`,
    chocolate:(f,t) => \`Luxury dark chocolate edible with subtle gold flake. Flavors: \${f}. Matte obsidian background, square crop, mood: \${t}.\`,
    tincture: (f,t) => \`Amber glass tincture on black stone. Flavors: \${f}. Macro studio light, square crop, mood: \${t}.\`,
    beverage: (f,t) => \`Frosted beverage with citrus twist. Flavors: \${f}. Studio light, square crop, mood: \${t}.\`,
    capsule:  (f,t) => \`Matte gold capsule on black slate. Flavors: \${f}. Minimal luxury, square crop, mood: \${t}.\`,
  };
  return (T[form] || T.gummy)(flv, terp);
}

async function generateOne(rec) {
  const pid = String(rec.pid || '').trim();
  if (!pid) throw new Error('Missing pid');
  const name = String(rec.name || pid).trim();
  const form = String(rec.form || 'gummy').trim();
  const flavors = String(rec.flavor || '').split(',').map(s => s.trim()).filter(Boolean);
  const terps = String(rec.terpenes || '').split(',').map(s => s.trim()).filter(Boolean);

  const prompt = promptFor(form, flavors, terps);
  const headers = {};
  if (isProjKey) headers['OpenAI-Project'] = openaiProjectId;

  const resp = await openai.images.generate({
    model: 'gpt-image-1',
    prompt,
    size: '1024x1024',
    response_format: 'b64_json',
  }, { headers });

  const b64 = resp?.data?.[0]?.b64_json;
  if (!b64) throw new Error('OpenAI returned no image');
  const buf = Buffer.from(b64, 'base64');

  const objectPath = \`app_images/edibles/\${pid}/hero.png\`;
  const file = storage.bucket(bucketName).file(objectPath);
  await file.save(buf, {
    contentType: 'image/png',
    metadata: {
      cacheControl: 'public,max-age=31536000,immutable',
      metadata: { ai_generated: 'true', model: 'gpt-image-1' },
    },
    resumable: false,
  });

  const ref = db.doc(\`products/\${pid}\`);
  const snap = await ref.get();
  const prev = snap.exists ? (snap.data() || {}) : {};
  const artVersion = (Number(prev.artVersion) || 0) + 1;

  await ref.set({
    name: prev.name || name,
    type: 'edible',
    form,
    heroAiPath: objectPath,
    artVersion,
    useAiImage: true,
    heroAiReady: true,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  }, { merge: true });

  return { pid, objectPath, artVersion };
}

const csv = fs.readFileSync(csvPath, 'utf8');
const rows = parse(csv, { columns: true, skip_empty_lines: true, trim: true });

const CONCURRENCY = 2;
let i = 0, ok = 0, fail = 0;
const queue = [...rows];

async function worker() {
  while (queue.length) {
    const rec = queue.shift();
    i++;
    const tag = \`[\${i}/\${rows.length}] \${rec.pid}\`;
    try {
      const res = await generateOne(rec);
      ok++;
      console.log(\`\${tag} ✅  \${res.objectPath} v\${res.artVersion}\`);
      await new Promise(r => setTimeout(r, 1500));
    } catch (e) {
      fail++;
      console.error(\`\${tag} ❌  \${e?.message || e}\`);
    }
  }
}

await Promise.all(Array.from({ length: CONCURRENCY }, () => worker()));
console.log(\`Done. Success: \${ok}, Failed: \${fail}, Total: \${rows.length}\`);
process.exit(fail ? 1 : 0);
