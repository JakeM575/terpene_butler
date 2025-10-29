import * as https from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";

const app = initializeApp();
const db = getFirestore(app);
const REGION = "us-west4";

// ---- small utils
const S = (v: any) => (Array.isArray(v) ? v : []);
const norm = (a: any[]) => S(a).map((s) => String(s || "").trim().toLowerCase()).filter(Boolean);
const interSize = (a: string[], b: string[]) => {
  const B = new Set(b);
  let n = 0;
  for (const x of a) if (B.has(x)) n++;
  return n;
};

// Load preferences for a given user
async function loadPrefs(uid: string) {
  const snap = await db.doc(`users/${uid}`).get();
  const d = snap.data() || {};
  return {
    terps: norm(d.preferredTerpenes || d.terpenes || []),
    effects: norm(d.preferredEffects || d.effects || []),
    flavors: norm(d.preferredFlavors || d.flavors || []),
  };
}

// Compute overlap score
function scoreOverlap(me: {terps:string[];effects:string[];flavors:string[]},
                      peer:{terps:string[];effects:string[];flavors:string[]}) {
  const sharedTerps   = me.terps.filter(t => peer.terps.includes(t));
  const sharedEffects = me.effects.filter(e => peer.effects.includes(e));
  const sharedFlavors = me.flavors.filter(f => peer.flavors.includes(f));
  const score = 3*sharedTerps.length + 2*sharedEffects.length + 1*sharedFlavors.length;
  return { score, sharedTerps, sharedEffects, sharedFlavors };
}

export const computeMatches = https.onCall<{ limit?: number }>(
  { region: REGION, timeoutSeconds: 60, memory: "256MiB" },
  async (req) => {
    const uid = req.auth?.uid;
    if (!uid) throw new https.HttpsError("unauthenticated", "Login required");

    const limit = Math.min(Math.max(Number(req.data?.limit ?? 10), 1), 30);
    const me = await loadPrefs(uid);

    const peersSnap = await db
      .collection("users")
      .where("joinedButlerConnect", "==", true)
      .limit(1000)
      .get();

    const rows: Array<{
      peerUid: string;
      overlapScore: number;
      sharedTerpenes: string[];
      sharedEffects: string[];
      sharedFlavors: string[];
    }> = [];

    for (const doc of peersSnap.docs) {
      const peerUid = doc.id;
      if (peerUid === uid) continue;
      const d = doc.data() || {};
      const peer = {
        terps: norm(d.preferredTerpenes || d.terpenes || []),
        effects: norm(d.preferredEffects  || d.effects  || []),
        flavors: norm(d.preferredFlavors  || d.flavors  || []),
      };
      const { score, sharedTerps, sharedEffects, sharedFlavors } = scoreOverlap(me, peer);
      if (score <= 0) continue;
      rows.push({
        peerUid,
        overlapScore: score,
        sharedTerpenes: sharedTerps.slice(0, 6),
        sharedEffects: sharedEffects.slice(0, 6),
        sharedFlavors: sharedFlavors.slice(0, 6),
      });
    }

    rows.sort((a, b) => b.overlapScore - a.overlapScore);
    const keep = rows.slice(0, limit);

    const batch = db.batch();
    const base = db.collection("connectMatches").doc(uid).collection("peers");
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
  }
);

export const cheer = https.onCall<{ peerUid: string }>(
  { region: REGION, timeoutSeconds: 20, memory: "128MiB" },
  async (req) => {
    const uid = req.auth?.uid;
    if (!uid) throw new https.HttpsError("unauthenticated", "Login required");
    const peerUid = String(req.data?.peerUid || "").trim();
    if (!peerUid) throw new https.HttpsError("invalid-argument", "peerUid required");
    if (peerUid === uid) throw new https.HttpsError("failed-precondition", "cannot cheer yourself");

    const ref = db.collection("cheers").doc(peerUid).collection("from").doc(uid);
    const snap = await ref.get();
    if (!snap.exists) {
      await ref.set({ from: uid, createdAt: FieldValue.serverTimestamp() });
      await db.collection("cheers").doc(peerUid).set({
        count: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    }

    logger.info("cheer", { from: uid, to: peerUid });
    return { status: "ok" };
  }
);
