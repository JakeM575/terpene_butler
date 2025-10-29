// functions/src/butler_connect.ts
import * as https from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import * as admin from "firebase-admin";
import { FieldValue } from "firebase-admin/firestore";
const db = admin.firestore();
const REGION = "us-west4";
// ---- small utils
const S = (v) => (Array.isArray(v) ? v : []);
const norm = (a) => S(a).map((s) => String(s || "").trim().toLowerCase()).filter(Boolean);
const interSize = (a, b) => {
    const B = new Set(b);
    let n = 0;
    for (const x of a)
        if (B.has(x))
            n++;
    return n;
};
// We assume user prefs live at users/{uid}:
//   preferredTerpenes: string[]
//   preferredEffects:  string[]
//   preferredFlavors:  string[]
// and a flag joinedButlerConnect = true
// If you store elsewhere, adjust getters below.
async function loadPrefs(uid) {
    const snap = await db.doc(`users/${uid}`).get();
    const d = snap.data() || {};
    return {
        terps: norm(d.preferredTerpenes || d.terpenes || []),
        effects: norm(d.preferredEffects || d.effects || []),
        flavors: norm(d.preferredFlavors || d.flavors || []),
    };
}
// Compute overlap score and shared lists
function scoreOverlap(me, peer) {
    const sharedTerps = me.terps.filter(t => peer.terps.includes(t));
    const sharedEffects = me.effects.filter(e => peer.effects.includes(e));
    const sharedFlavors = me.flavors.filter(f => peer.flavors.includes(f));
    // Weights: terps 3x, effects 2x, flavors 1x (tweak as needed)
    const score = 3 * sharedTerps.length + 2 * sharedEffects.length + 1 * sharedFlavors.length;
    return { score, sharedTerps, sharedEffects, sharedFlavors };
}
export const computeMatches = https.onCall({ region: REGION, timeoutSeconds: 60, memory: "256MiB" }, async (req) => {
    const uid = req.auth?.uid;
    if (!uid)
        throw new https.HttpsError("unauthenticated", "Login required");
    const limit = Math.min(Math.max(Number(req.data?.limit ?? 10), 1), 30);
    // Load my prefs
    const me = await loadPrefs(uid);
    // Pull candidate peers (joined and active). Adjust filters as you wish.
    const peersSnap = await db
        .collection("users")
        .where("joinedButlerConnect", "==", true)
        .limit(1000) // server-side filter by us in code below
        .get();
    const rows = [];
    for (const doc of peersSnap.docs) {
        const peerUid = doc.id;
        if (peerUid === uid)
            continue;
        const d = doc.data() || {};
        const peer = {
            terps: norm(d.preferredTerpenes || d.terpenes || []),
            effects: norm(d.preferredEffects || d.effects || []),
            flavors: norm(d.preferredFlavors || d.flavors || []),
        };
        const { score, sharedTerps, sharedEffects, sharedFlavors } = scoreOverlap(me, peer);
        if (score <= 0)
            continue;
        rows.push({
            peerUid,
            overlapScore: score,
            sharedTerpenes: sharedTerps.slice(0, 6),
            sharedEffects: sharedEffects.slice(0, 6),
            sharedFlavors: sharedFlavors.slice(0, 6),
        });
    }
    // sort & keep top N
    rows.sort((a, b) => b.overlapScore - a.overlapScore);
    const keep = rows.slice(0, limit);
    // Write connectMatches/{uid}/peers/{peerUid}
    const batch = db.batch();
    const base = db.collection("connectMatches").doc(uid).collection("peers");
    // clear previous (cheap way: overwrite top N and add tombstone timestamp on parent)
    batch.set(db.collection("connectMatches").doc(uid), { updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    for (const r of keep) {
        batch.set(base.doc(r.peerUid), {
            overlapScore: r.overlapScore,
            sharedTerpenes: r.sharedTerpenes,
            sharedEffects: r.sharedEffects,
            sharedFlavors: r.sharedFlavors,
            updatedAt: FieldValue.serverTimestamp(),
        }, { merge: true });
    }
    await batch.commit();
    logger.info("computeMatches", { uid, candidates: rows.length, kept: keep.length });
    return { status: "ok", kept: keep.length };
});
export const cheer = https.onCall({ region: REGION, timeoutSeconds: 20, memory: "128MiB" }, async (req) => {
    const uid = req.auth?.uid;
    if (!uid)
        throw new https.HttpsError("unauthenticated", "Login required");
    const peerUid = String(req.data?.peerUid || "").trim();
    if (!peerUid)
        throw new https.HttpsError("invalid-argument", "peerUid required");
    if (peerUid === uid)
        throw new https.HttpsError("failed-precondition", "cannot cheer yourself");
    // Idempotent mark: cheers/{peerUid}/from/{uid}
    const ref = db.collection("cheers").doc(peerUid).collection("from").doc(uid);
    const snap = await ref.get();
    if (!snap.exists) {
        await ref.set({ from: uid, createdAt: FieldValue.serverTimestamp() });
        // Optional: aggregate counter
        await db.collection("cheers").doc(peerUid).set({
            count: FieldValue.increment(1),
            updatedAt: FieldValue.serverTimestamp(),
        }, { merge: true });
    }
    logger.info("cheer", { from: uid, to: peerUid });
    return { status: "ok" };
});
//# sourceMappingURL=butler_connect.js.map