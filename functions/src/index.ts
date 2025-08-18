// functions/src/index.ts
import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import * as admin from "firebase-admin";

if (!admin.apps.length) {
  admin.initializeApp();
}

function titleCase(s: string): string {
  return (s || "").toLowerCase().replace(/\b\w/g, (m) => m.toUpperCase());
}

// Callable: expects { effect: string }
export const conciergeSuggest = onCall(
  { region: "us-central1" },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Please sign in.");

    const effectRaw = String(request.data?.effect ?? "");
    const effect = effectRaw.trim().toLowerCase() || "euphoric";

    logger.info("conciergeSuggest called", { uid, effect });

    // Demo catalog – extend/replace with your real logic
    const demo: Record<string, string[]> = {
      euphoric: ["Blue Dream", "Green Crack", "Super Lemon Haze"],
      relaxing: ["Granddaddy Purple", "Northern Lights", "Afghan Kush"],
      creative: ["Durban Poison", "Jack Herer", "Chocolope"],
      focus: ["Harlequin", "Cinex", "Sour Diesel"],
      talkative: ["Blue Dream", "Green Crack", "Super Lemon Haze"],
    };

    const picks = demo[effect] ?? demo.euphoric;

    // Build a natural sentence: "A, B, and C"
    const list =
      picks.length <= 1
        ? (picks[0] ?? "a classic balanced hybrid")
        : `${picks.slice(0, -1).join(", ")}, and ${picks[picks.length - 1]}`;

    const speechText =
      `Based on feeling ${titleCase(effect)}, your Butler recommends ${list}. ` +
      `Want details or to find them nearby?`;

    return {
      ok: true,
      effect,
      recommendations: picks.map((name) => ({ name })),
      speechText, // <-- app will speak this
      transcript: speechText,
    };
  },
);
