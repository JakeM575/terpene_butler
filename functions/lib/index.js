"use strict";
// ────────────────────────────────────────────────────────────────
// functions/src/index.ts — Cloud Functions v2, production (fixed)
// ────────────────────────────────────────────────────────────────
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.claimCollectorCard = exports.regenerateEdibleHero = exports.generateEdibleHeroV2 = exports.conciergeSuggest = void 0;
const https = __importStar(require("firebase-functions/v2/https"));
const firestoreV2 = __importStar(require("firebase-functions/v2/firestore"));
const logger = __importStar(require("firebase-functions/logger"));
const params_1 = require("firebase-functions/params");
const admin = __importStar(require("firebase-admin"));
const firestore_1 = require("firebase-admin/firestore");
if (!admin.apps.length)
    admin.initializeApp();
const db = admin.firestore();
const storage = admin.storage();
const REGION = "us-west4";
// ── v2 Params & Secrets ────────────────────────────────────────
const AI_API_KEY = (0, params_1.defineSecret)("AI_API_KEY"); // Secret Manager
const AI_IMAGE_ENDPOINT = (0, params_1.defineString)("AI_IMAGE_ENDPOINT"); // .env (non-secret)
const OPENAI_PROJECT_ID = (0, params_1.defineString)("OPENAI_PROJECT_ID"); // .env (non-secret)
const fetchFn = globalThis.fetch;
// ── Small utils ────────────────────────────────────────────────
function intersect(a = [], b = []) {
    const setB = new Set((b || []).map((s) => `${s}`.toLowerCase()));
    return (a || []).filter((x) => setB.has(`${x}`.toLowerCase()));
}
function makeAlias(uid) {
    return `Guest #${uid.slice(-4).toUpperCase()}`;
}
function canonName(n) {
    return (n || "")
        .toLowerCase()
        .replace(/\(.*?\)|\[.*?\]/g, " ")
        .replace(/[–—\-•]+/g, " ")
        .replace(/\s+/g, " ")
        .trim();
}
function uniq(arr) {
    const seen = new Set();
    const out = [];
    for (const x of arr) {
        const k = typeof x === "string" ? x : JSON.stringify(x);
        if (!seen.has(k)) {
            seen.add(k);
            out.push(x);
        }
    }
    return out;
}
function slugify(s) {
    return (s || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/(^-|-$)/g, "");
}
// Effect synonyms
const EFFECT_ALIASES = {
    euphoric: ["euphoric", "uplifted", "happy", "mood"],
    creative: ["creative", "focus", "focused", "alert", "clear"],
    hungry: ["hungry", "appetite", "munchies"],
    relaxed: ["relaxed", "calm", "soothing", "body"],
    energetic: ["energetic", "energy", "active"],
    focused: ["focused", "focus", "alert", "clear"],
};
exports.conciergeSuggest = https.onCall({ region: REGION, minInstances: 1, timeoutSeconds: 60, memory: "256MiB" }, async (req) => {
    const uid = req.auth?.uid || "anon";
    const effectRaw = (req.data?.effect ?? "").toString().trim();
    if (!effectRaw)
        throw new https.HttpsError("invalid-argument", "effect is required");
    const LIMIT = Math.max(1, Math.min(Number(req.data?.limit ?? 5), 10));
    const wantTerps = new Set((req.data?.terpenes ?? []).map((s) => s.toString().toLowerCase()));
    const wantFlavs = new Set((req.data?.flavors ?? []).map((s) => s.toString().toLowerCase()));
    const avoid = new Set((req.data?.avoidSids ?? []).map(String));
    const favNames = new Set((req.data?.favNames ?? []).map((s) => canonName(String(s))));
    const rawTokens = effectRaw.toLowerCase().split(/\s*\+\s*|\s*,\s*|\s+/).filter(Boolean);
    const effectTokens = uniq(rawTokens.flatMap(t => EFFECT_ALIASES[t] ?? [t])).slice(0, 10);
    const collected = new Map();
    if (effectTokens.length) {
        const q = db.collection("strains")
            .where("effects", "array-contains-any", effectTokens)
            .limit(400);
        const snap = await q.get();
        snap.forEach(doc => collected.set(doc.id, { sid: doc.id, ...doc.data() }));
    }
    if (collected.size === 0) {
        const snap = await db.collection("strains").limit(400).get();
        snap.forEach(doc => collected.set(doc.id, { sid: doc.id, ...doc.data() }));
    }
    const rows = [];
    for (const [, d] of collected) {
        const sid = String(d.sid ?? "");
        if (!sid || avoid.has(sid))
            continue;
        const name = String(d.name ?? "").trim();
        if (!name)
            continue;
        const terpenes = Array.isArray(d.terpenes) ? d.terpenes.map(String) : [];
        const flavors = Array.isArray(d.flavors) ? d.flavors.map(String) : [];
        const effects = Array.isArray(d.effects) ? d.effects.map(String) : [];
        const effectHits = effects.map(e => e.toLowerCase()).filter(e => effectTokens.includes(e)).length;
        const terpHits = terpenes.map(t => t.toLowerCase()).filter(t => wantTerps.has(t)).length;
        const flavHits = flavors.map(f => f.toLowerCase()).filter(f => wantFlavs.has(f)).length;
        const nameCanon = canonName(name);
        const favBoost = favNames.has(nameCanon) ? 0.25 : 0;
        const jitter = Math.random() * 0.05;
        const score = 3 * effectHits + 2 * terpHits + 1 * flavHits + favBoost + jitter;
        const anyUserFilter = wantTerps.size || wantFlavs.size || effectTokens.length;
        if (!anyUserFilter || score > 0)
            rows.push({ sid, name, terpenes, flavors, effects, score });
    }
    if (rows.length === 0) {
        logger.info("conciergeSuggest: empty after scoring", { uid, effect: effectRaw });
        return { ok: true, effect: effectRaw, effectKey: effectTokens.join(","), count: 0, recommendations: [] };
    }
    function nameSim(a, b) {
        const A = canonName(a), B = canonName(b);
        if (A === B)
            return 1;
        const sh = (s) => {
            const out = [];
            for (let i = 0; i < Math.max(0, s.length - 2); i++)
                out.push(s.slice(i, i + 3));
            return out;
        };
        const S1 = new Set(sh(A)), S2 = new Set(sh(B));
        const inter = [...S1].filter(x => S2.has(x)).length;
        const uni = new Set([...S1, ...S2]).size || 1;
        return inter / uni;
    }
    const sorted = rows.sort((a, b) => b.score - a.score);
    const chosen = [];
    for (const cand of sorted) {
        let tooClose = false;
        for (const keep of chosen) {
            if (nameSim(cand.name, keep.name) > 0.9) {
                tooClose = true;
                break;
            }
        }
        if (tooClose)
            continue;
        chosen.push(cand);
        if (chosen.length >= LIMIT * 2)
            break;
    }
    const final = [];
    const seenC = new Set();
    for (const r of chosen) {
        const key = canonName(r.name);
        if (seenC.has(key))
            continue;
        seenC.add(key);
        final.push(r);
        if (final.length >= LIMIT)
            break;
    }
    logger.info("conciergeSuggest", {
        uid, effect: effectRaw, effectKey: effectTokens.join(","), pool: rows.length, kept: final.length,
    });
    return {
        ok: true,
        effect: effectRaw,
        effectKey: effectTokens.join(","),
        count: final.length,
        recommendations: final.map(r => ({
            name: r.name,
            terpenes: r.terpenes,
            flavors: r.flavors,
            score: Number(r.score.toFixed(3)),
        })),
    };
});
// ───────────────── Claim / Connect / Cheer — your existing blocks ─────────
// (claimCollectorCard, onUserUpdated, computeMatches, cheer) — unchanged.
// ───────────────── Edibles: AI Hero Generator (trigger) ─────────
function buildEdiblePrompt(p) {
    const form = (p?.form || "gummy").toString();
    const flavors = Array.isArray(p?.flavor) && p.flavor.length ? p.flavor.join(", ") : "subtle citrus";
    const terpKeys = p?.terpenes ? Object.keys(p.terpenes).slice(0, 2).join(", ") : "limonene";
    const TPL = {
        gummy: (flv, terp) => `Luxury product photo of translucent cannabis gummies on a black surface with gold trim, flavors: ${flv}. Cinematic lighting, macro depth, square crop (centered), mood: ${terp}.`,
        chocolate: (flv, terp) => `Luxury dark chocolate edible with subtle gold flake and debossed mark, flavors: ${flv}. Matte obsidian background, cinematic rim light, square crop (centered), mood: ${terp}.`,
        tincture: (flv, terp) => `Amber glass dropper tincture on black stone, soft specular highlights, flavors: ${flv}. Macro product photography, square crop (centered), mood: ${terp}.`,
        beverage: (flv, terp) => `Frosted beverage glass with citrus twist and vapor, black backdrop, flavors: ${flv}. Studio lighting, square crop (centered), mood: ${terp}.`,
        capsule: (flv, terp) => `Matte gold capsule supplement on black slate, soft falloff, flavors: ${flv}. Minimal luxury, square crop (centered), mood: ${terp}.`,
    };
    return (TPL[form] ?? TPL.gummy)(flavors, terpKeys);
}
exports.generateEdibleHeroV2 = firestoreV2.onDocumentWritten({
    region: REGION,
    document: "products/{pid}",
    secrets: [AI_API_KEY],
    minInstances: 0,
    timeoutSeconds: 120,
    memory: "512MiB",
}, async (event) => {
    const after = event.data?.after?.data();
    if (!after)
        return;
    if (after.type !== "edible" || after.useAiImage !== true)
        return;
    const needs = !after.heroAiPath || after.regenerateAi === true;
    if (!needs)
        return;
    const pid = event.params.pid;
    // Resolve endpoint and key (no functions.config()).
    const endpoint = AI_IMAGE_ENDPOINT.value() ||
        process.env.AI_IMAGE_ENDPOINT ||
        "https://api.openai.com/v1/images/generations";
    const apiKey = AI_API_KEY.value();
    if (!endpoint || !apiKey) {
        logger.error("AI config missing", { hasEndpoint: !!endpoint, hasApiKey: !!apiKey });
        return;
    }
    const projectId = OPENAI_PROJECT_ID.value() ||
        process.env.OPENAI_PROJECT_ID ||
        "";
    const prompt = buildEdiblePrompt(after);
    try {
        // Build request WITHOUT response_format (it caused your 400)
        const body = {
            model: "gpt-image-1",
            prompt,
            size: "1024x1024",
            // no response_format here — accept either b64_json or url in response
        };
        const headers = {
            Authorization: `Bearer ${apiKey}`,
            "Content-Type": "application/json",
        };
        if (apiKey.startsWith("sk-proj-")) {
            if (!projectId) {
                logger.error("Missing OPENAI_PROJECT_ID for sk-proj key");
                return;
            }
            headers["OpenAI-Project"] = projectId;
        }
        logger.info("openai-header-check", {
            usingProjHeader: apiKey.startsWith("sk-proj-"),
            projectHeader: headers["OpenAI-Project"] || null,
        });
        const callOnce = () => fetchFn(endpoint, { method: "POST", headers, body: JSON.stringify(body) });
        // simple retry for 429/5xx
        let res = await callOnce();
        if (res.status === 429 || res.status >= 500) {
            await new Promise((r) => setTimeout(r, 1200));
            res = await callOnce();
        }
        if (!res.ok) {
            const text = await res.text().catch(() => "");
            logger.error("AI image gen failed", { pid, status: res.status, body: text.slice(0, 500) });
            return;
        }
        const json = await res.json();
        const first = json?.data?.[0] || {};
        // Accept either base64 or URL
        let imageBuf = null;
        let contentType = "image/png";
        let ext = "png";
        if (first?.b64_json) {
            imageBuf = Buffer.from(first.b64_json, "base64");
        }
        else if (first?.url) {
            const imgRes = await fetchFn(first.url);
            if (!imgRes.ok) {
                const t = await imgRes.text().catch(() => "");
                logger.error("Download from image URL failed", { pid, status: imgRes.status, body: t.slice(0, 300) });
                return;
            }
            const arrBuf = await imgRes.arrayBuffer();
            imageBuf = Buffer.from(arrBuf);
            const ct = imgRes.headers.get("content-type") || "";
            if (ct.startsWith("image/")) {
                contentType = ct;
                const guess = ct.split("/")[1]?.toLowerCase().split(";")[0] || "png";
                if (/^(png|jpeg|jpg|webp|gif)$/.test(guess))
                    ext = guess === "jpeg" ? "jpg" : guess;
            }
        }
        else {
            logger.error("AI response missing both b64_json and url", { pid, keys: Object.keys(first || {}) });
            return;
        }
        if (!imageBuf) {
            logger.error("No image buffer produced", { pid });
            return;
        }
        const path = `app_images/edibles/${slugify(after.name || pid)}/hero_ai.${ext}`;
        const file = storage.bucket().file(path);
        await file.save(imageBuf, {
            contentType,
            metadata: {
                cacheControl: "public,max-age=31536000,immutable",
                metadata: { ai_generated: "true", model: "gpt-image-1" },
            },
            resumable: false,
        });
        const [signedUrl] = await file.getSignedUrl({
            version: "v4",
            action: "read",
            expires: Date.now() + 1000 * 60 * 60 * 24 * 365 * 10, // ~10 years
        });
        const artVersion = (after.artVersion || 0) + 1;
        await db.doc(`products/${pid}`).set({
            heroAiPath: path,
            heroAiUrl: signedUrl,
            artVersion,
            regenerateAi: firestore_1.FieldValue.delete(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        }, { merge: true });
        logger.info("AI edible hero generated (v2)", { pid, path, artVersion, contentType });
    }
    catch (e) {
        logger.error("generateEdibleHeroV2 exception", {
            pid,
            message: e?.message,
            stack: e?.stack?.slice?.(0, 600),
        });
    }
});
// ────────────────────────────────────────────────────────────────
// Callable — manually trigger regeneration
// ────────────────────────────────────────────────────────────────
exports.regenerateEdibleHero = https.onCall({ region: REGION, timeoutSeconds: 30 }, async (req) => {
    const uid = req.auth?.uid;
    if (!uid)
        throw new https.HttpsError("unauthenticated", "Login required");
    const pid = String(req.data?.pid ?? "").trim();
    if (!pid)
        throw new https.HttpsError("invalid-argument", "Missing pid");
    const ref = db.doc(`products/${pid}`);
    const snap = await ref.get();
    if (!snap.exists)
        throw new https.HttpsError("not-found", "Product not found");
    const d = snap.data() || {};
    if (d.type !== "edible")
        throw new https.HttpsError("failed-precondition", "Not an edible");
    await ref.update({ regenerateAi: true, updatedAt: firestore_1.FieldValue.serverTimestamp() });
    return { status: "queued" };
});
exports.claimCollectorCard = https.onCall({ region: REGION, timeoutSeconds: 30, memory: "256MiB" }, async (req) => {
    const uid = req.auth?.uid;
    if (!uid)
        throw new https.HttpsError("unauthenticated", "Login required");
    const cardId = String(req.data?.cardId || "").trim();
    if (!cardId)
        throw new https.HttpsError("invalid-argument", "cardId required");
    const cardRef = db.doc(`cards/${cardId}`);
    const invRef = db.doc(`user_cards/${uid}/cards/${cardId}`);
    const auditRef = db.doc(`claims/${uid}_${cardId}`);
    return await db.runTransaction(async (tx) => {
        const [cardSnap, invSnap, auditSnap] = await Promise.all([
            tx.get(cardRef),
            tx.get(invRef),
            tx.get(auditRef),
        ]);
        if (!cardSnap.exists) {
            throw new https.HttpsError("not-found", "Card not found");
        }
        // Card data and basic checks
        const d = cardSnap.data() || {};
        if (d.enabled !== true) {
            throw new https.HttpsError("failed-precondition", "Card not enabled");
        }
        const totalSupply = Number(d.totalSupply ?? d.total_supply ?? 0);
        const claimedCount = Number(d.claimedCount ?? 0);
        // Already owned?
        if (invSnap.exists || auditSnap.exists) {
            return { status: "already_claimed" };
        }
        // Supply check (0 or missing = unlimited)
        if (totalSupply > 0 && claimedCount >= totalSupply) {
            return { status: "sold_out" };
        }
        // Next serial (1-based)
        const nextSerial = totalSupply > 0 ? (claimedCount + 1) : (claimedCount + 1);
        // Write inventory doc for user (server-only per rules)
        tx.set(invRef, {
            cardId,
            name: d.name ?? cardId,
            terpene: d.terpene ?? "",
            rarity: d.rarity ?? "regular",
            frontPath: d.frontPath ?? "",
            backPath: d.backPath ?? "",
            version: Number(d.version ?? 1),
            serial: nextSerial,
            claimedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        // Increment global counter + lastClaimedAt
        tx.set(cardRef, {
            claimedCount: firestore_1.FieldValue.increment(1),
            lastClaimedAt: firestore_1.FieldValue.serverTimestamp(),
        }, { merge: true });
        // Audit (prevents dupes)
        tx.set(auditRef, {
            uid, cardId,
            serial: nextSerial,
            ts: firestore_1.FieldValue.serverTimestamp(),
            type: "claim",
        }, { merge: false });
        logger.info("claimCollectorCard", { uid, cardId, serial: nextSerial });
        return { status: "claimed", serial: nextSerial };
    });
});
