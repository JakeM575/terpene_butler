import * as firestoreV2 from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";
import * as admin from "firebase-admin";
import { FieldValue } from "firebase-admin/firestore";
const db = admin.firestore();
const REGION = "us-west4";
const ALLOWED_FORMS = new Set(["gummy", "chocolate", "tincture", "beverage", "capsule", "mint"]);
function asArrayTrim(input) {
    if (Array.isArray(input))
        return input.map((s) => String(s || "").trim()).filter(Boolean);
    if (typeof input === "string") {
        // allow comma-separated strings to be rescued
        return input.split(",").map((s) => s.trim()).filter(Boolean);
    }
    return [];
}
export const normalizeProduct = firestoreV2.onDocumentWritten({ region: REGION, document: "products/{pid}", timeoutSeconds: 60, memory: "128MiB" }, async (event) => {
    const pid = event.params.pid;
    const after = event.data?.after?.data();
    if (!after)
        return;
    let { type, form, flavor, flavors, heroAiPath } = after;
    // normalize strings
    const typeNorm = String(type || "").trim().toLowerCase();
    let formNorm = String(form || "").trim().toLowerCase();
    if (!ALLOWED_FORMS.has(formNorm) && formNorm) {
        // map common slips
        if (formNorm === "mints")
            formNorm = "mint";
    }
    // prefer "flavor" array; migrate from "flavors"
    const flavorNorm = asArrayTrim(flavor ?? flavors ?? []);
    const heroPathNorm = String(heroAiPath || "").trim();
    const patch = {};
    let dirty = false;
    if (type !== typeNorm && typeNorm) {
        patch.type = typeNorm;
        dirty = true;
    }
    if (form !== formNorm && formNorm) {
        patch.form = formNorm;
        dirty = true;
    }
    if (JSON.stringify(flavorNorm) !== JSON.stringify(flavor)) {
        patch.flavor = flavorNorm;
        dirty = true;
    }
    if (heroAiPath !== heroPathNorm && heroPathNorm) {
        patch.heroAiPath = heroPathNorm;
        dirty = true;
    }
    if ("flavors" in after) {
        patch.flavors = FieldValue.delete();
        dirty = true;
    }
    if (dirty) {
        patch.updatedAt = FieldValue.serverTimestamp();
        await db.doc(`products/${pid}`).set(patch, { merge: true });
        logger.info("normalizeProduct patched", { pid, patch });
    }
});
//# sourceMappingURL=products_normalize.js.map