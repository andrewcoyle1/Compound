// The free allowance of AI meal estimates: a meal described in words, or its photo. planAiUsage in
// lib.js holds the rules, and index.js counts the other AI calls.
import { HttpsError } from "firebase-functions/v2/https";
import { localTime, planAiUsage } from "./lib.js";

export function aiUsageRefusal({ reason, limit }) {
    return new HttpsError("resource-exhausted", "Too many requests; try again later", { reason, limit });
}

// Runs `make` as one meal estimate, counted before anything is generated. `isSubscriber` is asked only of
// someone who has used the free ones, so nobody else waits for RevenueCat. An estimate that fails is given
// back; it stays in the function's own daily count, which is the ceiling on what one account can cost.
export async function withMealEstimate(db, uid, name, { isSubscriber, nowMs = Date.now() }, make) {
    let plan = await take(db, uid, name, nowMs, false);
    if (plan.reason === "free" && await isSubscriber()) plan = await take(db, uid, name, nowMs, true);
    if (!plan.allowed) throw aiUsageRefusal(plan);
    try {
        return await make();
    } catch (error) {
        await giveBack(db, uid, plan.next.estimates.day).catch((e) => console.error("Estimate not given back", uid, e));
        throw error;
    }
}

const usageRef = (db, uid) => db.collection("ai_usage").doc(uid);

async function take(db, uid, name, nowMs, subscriber) {
    const settingsRef = db.collection("users").doc(uid).collection("private").doc("settings");
    return db.runTransaction(async (tx) => {
        const [usage, settings] = await tx.getAll(usageRef(db, uid), settingsRef);
        const now = new Date(nowMs);
        // The user's own day, because the app tells them to try again tomorrow.
        const today = (localTime(now, settings.data()?.timezone) ?? localTime(now, "UTC")).date;
        const plan = planAiUsage(usage.data(), name, nowMs, { today, subscriber });
        if (plan.allowed) tx.set(usageRef(db, uid), plan.next);
        return plan;
    });
}

async function giveBack(db, uid, day) {
    await db.runTransaction(async (tx) => {
        const estimates = (await tx.get(usageRef(db, uid))).data()?.estimates;
        if (estimates?.day !== day || !(estimates.count > 0)) return;
        tx.update(usageRef(db, uid), { "estimates.count": estimates.count - 1 });
    });
}
