import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue, Timestamp } from "firebase-admin/firestore";
import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from "firebase-functions/v2/firestore";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret, defineString } from "firebase-functions/params";
import { randomUUID } from "node:crypto";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { getMessaging } from "firebase-admin/messaging";
import {
    requireAuth, normaliseName, buildActivityPush, newlyBlockedIds, pushRecipientSettings,
    planFollowAccepted, buildFollowAcceptedNotification,
    buildFollowRequestPush, removedFollowingIds, planAutoAccept, removeFollowerTarget,
    buildStreakReminderPush, isWeeklyDigestDue, digestWindowStart, countTrainingSessions, buildWeeklyDigestPush,
    planPushClaim, isOnTrainingBreak, countsInDigest, DIGEST_MOST_FOLLOWED, notificationSource, notificationFacts, isSameWorkout, toDate, offProductToFood, OFF_SEARCH_URL, OFF_SEARCH_FIELDS,
    offCountryTag, offSearchLangs, offSearchWords, mergeSearchHits,
    stravaTokenForm, stravaTokenErrorCode, STRAVA_TOKEN_URL, STRAVA_API, STRAVA_REVOKE_URL, grantsUpload,
    stravaAthlete, parseStravaWebhook, isDeauthorization, basicAuthHeader,
    stravaTokenNeedsRefresh, planAiUsage, aiInput, optionalAiInput, languageName, actorCorrection, commentAuthorCorrection, shouldCheckStrava, userDisplayName,
    keepsDeletedWords, commentNotificationPaths, isPlainId, messagesForDevices, isDeadToken, planDeadTokens, isMuted,
} from "./lib.js";
import { genkit } from "genkit";
import { vertexAI } from "@genkit-ai/google-genai";
import { analyzePhoto, describeMeal, readLabel } from "./food-ai.js";
import { aiUsageRefusal, withMealEstimate } from "./ai-limits.js";

initializeApp();

const PROJECT_ID = "dialed-c3cb5";
const DEV_PROJECT_ID = "compound-development";
const REGION = "us-central1";

// Every callable requires a valid App Check token, so only genuine app instances
// (attested via App Attest, or an allowlisted debug token) can invoke them. These
// functions spend Vertex AI quota and write with Admin SDK privileges, which bypass
// Firestore rules, so they cannot be left open to arbitrary HTTPS callers.
const CALLABLE_OPTIONS = { region: REGION, enforceAppCheck: true };

// Strava's token endpoint needs the client secret, so it stays here rather than in the app, where
// it could be read out of the binary. Defined up here because onUserDeleted needs it too.
const STRAVA_CLIENT_SECRET = defineSecret("STRAVA_CLIENT_SECRET");
const STRAVA_WEBHOOK_VERIFY_TOKEN = defineSecret("STRAVA_WEBHOOK_VERIFY_TOKEN");
const STRAVA_CALLABLE_OPTIONS = { ...CALLABLE_OPTIONS, secrets: [STRAVA_CLIENT_SECRET] };

// The coach runs in the EU beside Firestore (eur3), and so does its Vertex endpoint (the "eu"
// multi-region; current Gemini models aren't served from single regions): nothing it reads leaves
// the EU. RevenueCat's V2 key can read customer information and nothing else.
const COACH_REGION = "europe-west4";
// One model for every Gemini call, from the multi-region endpoints it is served on: "us" beside
// the us-central1 functions and "eu" for the coach.
const GEMINI_MODEL = "gemini-3.8-flash";
const TEXT_MODEL_LOCATION = "us";
const COACH_MODEL_LOCATION = "eu";
const REVENUECAT_SECRET_KEY = defineSecret("REVENUECAT_SECRET_KEY");
const REVENUECAT_PROJECT_ID = defineString("REVENUECAT_PROJECT_ID");
const COACH_CALLABLE_OPTIONS = {
    ...CALLABLE_OPTIONS, region: COACH_REGION, secrets: [REVENUECAT_SECRET_KEY], timeoutSeconds: 120, memory: "512MiB",
};
// Meal estimates ask RevenueCat whether someone who has used the free ones subscribes.
const ESTIMATE_CALLABLE_OPTIONS = { ...CALLABLE_OPTIONS, secrets: [REVENUECAT_SECRET_KEY] };


// ---------------------------------------------------------------------------
// Genkit / Firebase AI Logic setup
// ---------------------------------------------------------------------------

const ai = genkit({
    // The project comes from the runtime, so the dev deploy spends the dev project's Vertex quota.
    // Current Gemini models are served from multi-region endpoints only, not from us-central1.
    plugins: [vertexAI({ location: TEXT_MODEL_LOCATION })],
});

// Retired models answer 404, which reaches the app as INTERNAL: gemini-2.0-flash went that way, and
// gemini-2.5-flash retires on 20 Oct 2026. Check Vertex's model-versions page before a release.
// These callables want a fast JSON answer, and LOW is the least thinking this model accepts: it refuses
// MINIMAL, and genkit ignores a thinkingBudget for it.
const TEXT_MODEL = vertexAI.model(GEMINI_MODEL, { thinkingConfig: { thinkingLevel: "LOW" } });


// Counts one call against ai_usage/{uid} before anything is generated, so that no account can run up
// an unlimited Vertex bill.
async function countAiCall(uid, name) {
    const ref = getFirestore().collection("ai_usage").doc(uid);
    await getFirestore().runTransaction(async (tx) => {
        const plan = planAiUsage((await tx.get(ref)).data(), name, Date.now());
        if (!plan.allowed) throw aiUsageRefusal(plan);
        tx.set(ref, plan.next);
    });
}

// Whether the user pays for premium. Everyone does on the dev project, as dev builds are premium.
async function isSubscriber(uid) {
    if (process.env.GCLOUD_PROJECT === DEV_PROJECT_ID) return true;
    return isCoachPremium(uid, { projectId: REVENUECAT_PROJECT_ID.value(), apiKey: REVENUECAT_SECRET_KEY.value() });
}

const mealEstimate = (uid, name, make) => withMealEstimate(getFirestore(), uid, name, { isSubscriber: () => isSubscriber(uid) }, make);

async function findOrCreateIngredient(uid, item) {
    const db = getFirestore();
    const collectionRef = db.collection("users").doc(uid).collection("ingredient_templates");
    const nameLower = normaliseName(item.name);

    // Primary: name_lower field (on all docs created by this function)
    const primarySnap = await collectionRef.where("name_lower", "==", nameLower).limit(1).get();
    if (!primarySnap.empty) return primarySnap.docs[0].data().ingredient_id;

    // Fallback: exact name match (handles legacy docs without name_lower)
    const fallbackSnap = await collectionRef.where("name", "==", item.name.trim()).limit(1).get();
    if (!fallbackSnap.empty) return fallbackSnap.docs[0].data().ingredient_id;

    // Not found — create new ingredient (nutrition per 100g)
    const ingredientId = collectionRef.doc().id;
    const amountGrams = item.amountGrams > 0 ? item.amountGrams : 100;
    const per100g = (v) => (v != null ? (v / amountGrams) * 100 : null);
    const now = new Date();

    await collectionRef.doc(ingredientId).set({
        ingredient_id: ingredientId,
        author_id: uid,
        name: item.name.trim(),
        name_lower: nameLower,
        brand_name: null,
        description: null,
        measurement_method: "weight",
        calories: per100g(item.calories ?? null),
        protein: per100g(item.proteinGrams ?? null),
        carbs: per100g(item.carbGrams ?? null),
        fat_total: per100g(item.fatGrams ?? null),
        date_created: now,
        date_modified: now,
    });

    return ingredientId;
}

// A meal as the apps read it. Older apps need each food to point at one in the user's library, made here if
// there is none. The SwiftUI app sends `savesFoods: false`: it finds the user's own food itself, and saves a
// new one only once its meal is logged.
async function mealResult(uid, items, { savesFoods }) {
    if (savesFoods === false) return { result: JSON.stringify({ items }) };
    const resolvedItems = await Promise.all(
        items.map(async (item) => ({ ...item, ingredientId: await findOrCreateIngredient(uid, item) }))
    );
    return { result: JSON.stringify({ items: resolvedItems }) };
}

// ---------------------------------------------------------------------------
// AI: Analyse food from a photo, a meal in words, and a nutrition label (food-ai.js)
// ---------------------------------------------------------------------------

export const foodAnalyze = onCall(ESTIMATE_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const imageBase64 = aiInput(request.data, "imageBase64");
    const note = optionalAiInput(request.data, "note");
    return mealEstimate(uid, "foodAnalyze", async () =>
        mealResult(uid, await analyzePhoto(ai, TEXT_MODEL, imageBase64, { note, language: languageName(request.data.language) }), request.data));
});

export const mealDescribe = onCall(ESTIMATE_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const description = aiInput(request.data, "description");
    return mealEstimate(uid, "mealDescribe", async () =>
        mealResult(uid, await describeMeal(ai, TEXT_MODEL, description, { language: languageName(request.data.language) }), request.data));
});

export const nutritionLabelAnalyze = onCall(CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const labelText = aiInput(request.data, "labelText");
    await countAiCall(uid, "nutritionLabelAnalyze");
    return { result: JSON.stringify(await readLabel(ai, TEXT_MODEL, labelText)) };
});

// ---------------------------------------------------------------------------
// AI: Image generation (Imagen 3 via Vertex AI)
// ---------------------------------------------------------------------------

export const imageGenerate = onCall(CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const prompt = aiInput(request.data, "prompt");
    await countAiCall(uid, "imageGenerate");

    const response = await ai.generate({
        model: vertexAI.model("imagen-3.0-fast-generate-001"),
        prompt: prompt.trim(),
        output: { format: "media" },
    });

    const mediaUrl = response.media?.url;
    if (!mediaUrl) {
        throw new HttpsError("internal", "No image returned from Imagen");
    }

    // mediaUrl is a data URI: "data:image/png;base64,<base64>"
    const base64 = mediaUrl.split(",")[1];
    return { base64 };
});

// ---------------------------------------------------------------------------
// Food search (proxies Open Food Facts with Firestore caching)
// ---------------------------------------------------------------------------

const CACHE_TTL_MS = 7 * 24 * 60 * 60 * 1000; // 7 days

export const foodSearch = onCall(CALLABLE_OPTIONS, async (request) => {
    requireAuth(request);
    const query = request.data.query;
    if (!query || typeof query !== "string" || query.trim().length === 0) {
        throw new HttpsError("invalid-argument", "query is required");
    }

    const trimmed = offSearchWords(query);
    if (!trimmed) return { products: [] };
    const country = offCountryTag(request.data.country);
    const langs = offSearchLangs(request.data.lang);
    const db = getFirestore();
    // "v4:" reads brands without their language tags; "v3:" added the country and language.
    const cacheKey = `v4:${country ?? "world"}:${langs}:${trimmed.toLowerCase().replace(/\s+/g, "_")}`;
    const cacheRef = db.collection("food_search_cache").doc(cacheKey);

    // Check cache
    const cached = await cacheRef.get();
    if (cached.exists) {
        const data = cached.data();
        const age = Date.now() - data.cachedAt.toMillis();
        if (age < CACHE_TTL_MS) {
            cacheRef.update({ hitCount: FieldValue.increment(1) });
            console.log(`Cache HIT: ${data.products.length} results, age=${Math.round(age / 3600000)}h`);
            return { products: data.products };
        }
    }

    // The user's country first; the world only tops it up when that is thin.
    const local = country ? await searchOpenFoodFacts(`${trimmed} countries:"${country}"`, langs) : [];
    const global = mergeSearchHits(local, []).length < 20 ? await searchOpenFoodFacts(trimmed, langs) : [];
    const products = mergeSearchHits(local, global);

    cacheRef.set({
        query: trimmed,
        country,
        langs,
        products,
        cachedAt: FieldValue.serverTimestamp(),
        hitCount: 0,
    });

    console.log(`Cache MISS: [${country ?? "world"}] — ${local.length} local, ${global.length} global, kept ${products.length}`);
    return { products };
});

async function searchOpenFoodFacts(q, langs) {
    const url = new URL(OFF_SEARCH_URL);
    url.searchParams.set("q", q);
    url.searchParams.set("langs", langs);
    url.searchParams.set("fields", OFF_SEARCH_FIELDS);
    url.searchParams.set("page_size", "20");

    let response;
    try {
        response = await fetch(url.toString(), {
            headers: { "User-Agent": "DialedIn/1.0 (nutrition tracking app; contact@dialedinapp.com)" },
        });
    } catch (err) {
        throw new HttpsError("unavailable", `Network error reaching Open Food Facts: ${err.message}`);
    }

    if (!response.ok) {
        throw new HttpsError("unavailable", `Open Food Facts returned HTTP ${response.status}`);
    }

    const json = await response.json();
    return (json.hits ?? []).map(offProductToFood).filter(Boolean);
}

// ---------------------------------------------------------------------------
// FCM push for social activity (likes / comments / mentions / follows / nudges)
// ---------------------------------------------------------------------------

// The app icon's badge: the recipient's unread notifications plus the follow requests waiting on
// them, as the bell counts them. The new notification or request is already written, so it counts.
// ponytail: the bell counts grouped rows (three likes on one session are one), this counts documents.
async function unreadBadgeCount(userRef) {
    try {
        const [unread, requests] = await Promise.all([
            userRef.collection("notifications").where("is_read", "==", false).count().get(),
            userRef.collection("follow_requests").where("status", "==", "pending").count().get(),
        ]);
        return unread.data().count + requests.data().count;
    } catch (error) {
        console.error(`Unread count failed for ${userRef.id}: ${error.message}`);
        return 1;
    }
}

// Sends one person's message to each of their devices, and forgets the devices that are gone. Returns how many
// it reached. Never throws: a push that fails leaves the notification in the app.
async function sendToDevices(uid, message, settings) {
    const messages = messagesForDevices(message, settings);
    const results = await Promise.allSettled(messages.map((each) => getMessaging().send(each)));
    const dead = [];
    results.forEach((result, index) => {
        if (result.status === "fulfilled") return;
        if (isDeadToken(result.reason)) dead.push(messages[index].token);
        else console.error(`Error sending push to user ${uid}: ${result.reason?.message}`);
    });
    if (dead.length > 0) await forgetTokens(uid, dead);
    return results.filter((result) => result.status === "fulfilled").length;
}

// In a transaction, because the app may be saving a new token at the same moment.
async function forgetTokens(uid, dead) {
    const db = getFirestore();
    const userRef = db.collection("users").doc(uid);
    try {
        await db.runTransaction(async (tx) => {
            for (const doc of await tx.getAll(userRef, userRef.collection("private").doc("settings"))) {
                const change = planDeadTokens(doc.data(), dead);
                if (change) tx.update(doc.ref, change);
            }
        });
    } catch (error) {
        console.error(`Could not forget ${dead.length} dead tokens of user ${uid}: ${error.message}`);
    }
}

// The notification with its actor's own name and picture and the words of what it is about, corrected where
// it is stored too: a client writes all of them, so none can be believed. `isReal` is whether what it tells
// of happened, and `subject` names that for claimPush.
async function withTrueContents(snapshot, recipientId) {
    const notification = snapshot.data();
    if (!isPlainId(notification.actor_id)) return { notification, isReal: false };
    const db = getFirestore();
    const source = notificationSource(notification, snapshot.id, recipientId);
    const [actor, about] = await Promise.all([
        db.collection("users").doc(notification.actor_id).get(),
        source?.path ? db.doc(source.path).get() : null,
    ]);
    const change = actorCorrection(notification, actor.data()) ?? {};
    const facts = source
        ? notificationFacts(notification, about?.data(), recipientId, await tiesToRecipient(notification.type, about, recipientId))
        : { isReal: true };
    const isWorded = source || notification.type === "nudge";
    if (isWorded && (notification.comment_text ?? null) !== (facts.text ?? null)) change.comment_text = facts.text ?? null;
    if (Object.keys(change).length > 0) {
        try {
            await snapshot.ref.update(change);
        } catch (error) {
            if (error.code !== 5) throw error; // 5 = NOT_FOUND: taken back already, as an unlike does.
        }
    }
    return {
        notification: { ...notification, ...change },
        isReal: facts.isReal,
        // A nudge is about nothing: whatever else it says is its sender's.
        subject: source?.subject ?? (notification.type === "nudge" ? "" : notification.challenge_id ?? notification.group_id ?? ""),
    };
}

// What notificationFacts needs to know of the one it is for, read only for the kinds that ask.
async function tiesToRecipient(type, about, recipientId) {
    const source = about?.data();
    if (!source) return {};
    const readRecipient = async () => (await getFirestore().collection("users").doc(recipientId).get()).data();
    if (type === "share") return { recipient: await readRecipient() };
    if (type === "comment" && isPlainId(source.parent_id)) {
        return { parent: (await about.ref.parent.doc(source.parent_id).get()).data() };
    }
    if (type !== "mention") return {};
    const [recipient, comments] = await Promise.all([
        readRecipient(),
        about.ref.parent.where("author_id", "==", recipientId).where("session_id", "==", source.session_id ?? "").get(),
    ]);
    return { recipient, hasCommented: comments.docs.some((doc) => !doc.data().deleted_at && isSameWorkout(doc.data(), source)) };
}

// Takes the one turn this has to reach their phone, or returns false. In a transaction, so that a burst of
// the same gets one between them; and kept apart from the notification, which its sender can delete.
async function claimPush(recipientId, actorId, type, subject) {
    const db = getFirestore();
    const ref = db.collection("push_claims").doc(`${recipientId}_${actorId}`);
    return db.runTransaction(async (tx) => {
        const sent = planPushClaim((await tx.get(ref)).data(), { type, subject }, Date.now());
        if (sent) tx.set(ref, { recipient_id: recipientId, actor_id: actorId, sent });
        return sent !== null;
    });
}

// The actor may write their own notification again (a second like, say), so an overwrite is held to
// the same names and words. Marking one read changes none of them, and costs nothing here.
export const onActivityNotificationUpdated = onDocumentUpdated(
    { document: "users/{userId}/notifications/{notificationId}", region: REGION },
    async (event) => {
        const before = event.data?.before?.data();
        const after = event.data?.after?.data();
        if (!before || !after) return;
        const isSame = ["type", "actor_id", "actor_name", "actor_image_url", "comment_text", "session_id", "share_id"]
            .every((field) => (before[field] ?? null) === (after[field] ?? null));
        if (!isSame) await withTrueContents(event.data.after, event.params.userId);
    }
);

// A comment carries its author's name and picture for the thread to show, and the app writes both.
export const onCommentCreated = onDocumentCreated(
    { document: "workout_session_comments/{commentId}", region: REGION },
    async (event) => {
        const comment = event.data?.data();
        if (!comment?.author_id) return;
        const author = await getFirestore().collection("users").doc(comment.author_id).get();
        const change = commentAuthorCorrection(comment, author.data());
        if (change) await event.data.ref.update(change);
        await quoteComment(event.data.ref, comment);
    }
);

// A notification that came before its comment lost its words (withTrueContents). It gets them back here.
async function quoteComment(ref, comment) {
    if (!comment.text || comment.deleted_at) return;
    const parent = isPlainId(comment.parent_id) ? await ref.parent.doc(comment.parent_id).get() : null;
    const paths = commentNotificationPaths(ref.id, comment, parent?.data()?.author_id);
    if (paths.length === 0) return;
    const waiting = (await getFirestore().getAll(...paths.map((path) => getFirestore().doc(path))))
        .filter((doc) => doc.exists && doc.data().actor_id === comment.author_id && doc.data().comment_text == null);
    await Promise.allSettled(waiting.map((doc) => withTrueContents(doc, doc.ref.parent.parent.id)));
}

// Takes the words out of a comment its author deleted, and deletes the notifications that quote it. The
// comment itself stays, because replies and reports point at it, and `text` stays a string, because every
// app drops a comment without one. Notifications go first: once the text is empty nothing looks again.
async function clearDeletedComment(ref, comment) {
    const parent = isPlainId(comment.parent_id) ? await ref.parent.doc(comment.parent_id).get() : null;
    const quotes = commentNotificationPaths(ref.id, comment, parent?.data()?.author_id);
    await writeAll(quotes.map((path) => (batch) => batch.delete(getFirestore().doc(path))));
    try {
        await ref.update({ text: "", mentioned_user_ids: [] });
    } catch (error) {
        if (error.code !== 5) throw error; // 5 = NOT_FOUND: the account went meanwhile, and its comments with it.
    }
}

// The apps only set deleted_at. Written, not updated, because a comment can arrive already deleted.
export const onCommentDeleted = onDocumentWritten(
    { document: "workout_session_comments/{commentId}", region: REGION },
    async (event) => {
        const after = event.data?.after;
        if (keepsDeletedWords(after?.data())) await clearDeletedComment(after.ref, after.data());
    }
);

// Any that onCommentDeleted missed, older ones included: a trigger that retries by itself
// would stop the release, which deploys without --force.
// ponytail: reads every deleted comment once a day; mark the cleared ones and query on that if it gets slow.
export const clearDeletedComments = onSchedule(
    { schedule: "every day 03:30", timeZone: "Etc/UTC", region: REGION, timeoutSeconds: 540 },
    async () => {
        const deleted = await getFirestore().collection("workout_session_comments").where("deleted_at", ">", new Date(0)).get();
        const left = deleted.docs.filter((doc) => keepsDeletedWords(doc.data()));
        let failed = 0;
        for (const doc of left) {
            try {
                await clearDeletedComment(doc.ref, doc.data());
            } catch (error) {
                failed += 1;
                console.error(`Deleted comment ${doc.id} keeps its words: ${error.message}`);
            }
        }
        console.log(`Deleted comments: cleared ${left.length - failed} of ${left.length}.`);
    }
);

// The app writes users/{uid}/notifications for the in-app bell; this turns each new doc into a
// push so it still arrives when the app is closed. The token and opt-outs are private to the owner,
// in users/{uid}/private/settings; pushRecipientSettings falls back to the legacy user-doc fields.
// Message building and the opt-out check live in lib.js so they can be tested without Firestore.
export const onActivityNotificationCreated = onDocumentCreated(
    { document: "users/{userId}/notifications/{notificationId}", region: REGION },
    async (event) => {
        if (!event.data?.data()) return;
        const userId = event.params.userId;
        const { notification, isReal, subject } = await withTrueContents(event.data, userId);
        if (!isReal) {
            console.log(`No push for user ${userId} (${notification.type}): nothing it tells of was found.`);
            return;
        }

        const userRef = getFirestore().collection("users").doc(userId);
        const [userDoc, privateDoc] = await Promise.all([
            userRef.get(),
            userRef.collection("private").doc("settings").get(),
        ]);
        if (notification.type === "nudge" && isOnTrainingBreak(privateDoc.data(), new Date())) {
            await event.data.ref.delete();
            console.log(`Nudge from ${notification.actor_id} to ${userId} dropped: on a break.`);
            return;
        }
        // After the break, so that a nudge nobody was told of leaves the day's turn unused.
        if (!await claimPush(userId, notification.actor_id, notification.type, subject)) {
            if (notification.type === "nudge") await event.data.ref.delete();
            console.log(`No push for user ${userId} (${notification.type}): told already, or too many.`);
            return;
        }
        const recipient = pushRecipientSettings(privateDoc.data(), userDoc.data());
        if (isMuted(notification, recipient)) {
            // Read already, so that it isn't on the icon's number: the app leaves it out of the list.
            await event.data.ref.update({ is_read: true });
            return;
        }
        const message = buildActivityPush(notification, recipient, await unreadBadgeCount(userRef));
        if (!message) {
            console.log(`No push for user ${userId} (${notification.type}): no token or opted out.`);
            return;
        }

        await sendToDevices(userId, message, recipient);
    }
);

// ---------------------------------------------------------------------------
// Blocking: end the blocked person's follow
// ---------------------------------------------------------------------------

// A follow lives in the follower's own following_ids, which the blocker cannot write and rules
// cannot refuse on the blocker's behalf. So when users/{uid}.blocked_user_ids gains an id, this
// takes uid out of that person's following_ids and drops any pending follow request they sent.
// The blocked person's document changing re-fires this trigger, but their block list is unchanged,
// so it returns at once.
export const onUserBlockListChanged = onDocumentUpdated(
    { document: "users/{uid}", region: REGION },
    async (event) => {
        const blocked = newlyBlockedIds(event.data?.before?.data(), event.data?.after?.data());
        if (blocked.length === 0) return;

        const uid = event.params.uid;
        const users = getFirestore().collection("users");
        const results = await Promise.allSettled(blocked.flatMap((blockedId) => [
            // update, not set: a deleted account must not come back as a stub document.
            users.doc(blockedId).update({ following_ids: FieldValue.arrayRemove(uid) }),
            // No-ops when there is no such document, or no such collection at all.
            users.doc(uid).collection("follow_requests").doc(blockedId).delete(),
            users.doc(uid).collection("followers").doc(blockedId).delete(),
        ]));
        // Two people with a block between them share no group: everyone in one sees the others' weeks.
        const shared = await groupsOf(uid);
        results.push(...await Promise.allSettled(blocked.flatMap((blockedId) => (
            shared.map((ref) => leaveGroup(ref, (group) => whoLeavesAfterBlock(group, uid, blockedId)))
        ))));
        for (const result of results) {
            if (result.status === "rejected") {
                console.error(`Block cleanup for user ${uid}: ${result.reason?.message}`);
            }
        }
    }
);

// ---------------------------------------------------------------------------
// Follow requests to private profiles
// ---------------------------------------------------------------------------

// The target of a request accepts it by setting status to "accepted", but a client can only write
// its own users/{uid} document, so the follow itself is written here: the target joins the
// requester's following_ids, the requester gets a followAccepted notification (which
// onActivityNotificationCreated turns into a push), and the request is deleted. A declined request
// is left for the requester to see as declined; nothing else happens.
export const onFollowRequestUpdated = onDocumentUpdated(
    { document: "users/{targetId}/follow_requests/{requesterId}", region: REGION },
    async (event) => {
        const plan = planFollowAccepted(event.data?.before?.data(), event.data?.after?.data(), event.params);
        if (!plan) return;

        const db = getFirestore();
        const targetDoc = await db.collection("users").doc(plan.targetId).get();
        const batch = db.batch();
        batch.update(db.collection("users").doc(plan.requesterId), {
            following_ids: FieldValue.arrayUnion(plan.targetId),
        });
        batch.set(
            db.collection("users").doc(plan.requesterId).collection("notifications").doc(plan.notificationId),
            buildFollowAcceptedNotification(targetDoc.data(), plan)
        );
        // What lets them read a private profile's workouts (firestore.rules, canSeeWorkoutsOf). In the
        // same batch as the follow, so their app never asks before it is there.
        batch.set(followerRef(plan.targetId, plan.requesterId), { date_created: FieldValue.serverTimestamp() });
        batch.delete(event.data.after.ref);
        await batch.commit();
    }
);

// ---------------------------------------------------------------------------
// Follow requests, live: push, removing a follower, cleanup and auto-accept
// ---------------------------------------------------------------------------

// A new request pushes "<Name> wants to follow you" to the target, under the follows preference.
// The payload's type is follow_request, which the app opens on its notifications screen.
export const onFollowRequestCreated = onDocumentCreated(
    { document: "users/{targetId}/follow_requests/{requesterId}", region: REGION },
    async (event) => {
        const request = event.data?.data();
        if (!request) return;

        const targetId = event.params.targetId;
        const userRef = getFirestore().collection("users").doc(targetId);
        const [userDoc, privateDoc, requesterDoc] = await Promise.all([
            userRef.get(),
            userRef.collection("private").doc("settings").get(),
            getFirestore().collection("users").doc(event.params.requesterId).get(),
        ]);
        // The requester's own name, whatever the request says.
        const named = { ...request, requester_name: userDisplayName(requesterDoc.data()) };
        const recipient = pushRecipientSettings(privateDoc.data(), userDoc.data());
        const message = buildFollowRequestPush(named, recipient, userDoc.data(), await unreadBadgeCount(userRef));
        // Taken back and sent again, it is told of once.
        if (!message || !await claimPush(targetId, event.params.requesterId, "follow_request")) return;
        await sendToDevices(targetId, message, recipient);
    }
);

// A follow lives in the follower's own following_ids, which the person followed cannot write, so
// removing a follower comes through here. The follow notification it left in the caller's bell goes
// too. There is no follower count stored anywhere to decrement.
export const removeFollower = onCall(CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const followerId = removeFollowerTarget(request.data, uid);
    if (!followerId) {
        throw new HttpsError("invalid-argument", "followerId is required");
    }

    const users = getFirestore().collection("users");
    try {
        // update, not set: a deleted account must not come back as a stub document.
        await users.doc(followerId).update({ following_ids: FieldValue.arrayRemove(uid) });
    } catch (error) {
        if (error.code !== 5) throw error; // 5 = NOT_FOUND: the follower's account is gone already.
    }
    await followerRef(uid, followerId).delete();
    await users.doc(uid).collection("notifications").doc(`follow_${followerId}`).delete();
    return { removed: followerId };
});

// When following_ids loses an id (an unfollow, a block, or removeFollower), any pending request
// between the pair is deleted, in both directions, and so is the leaver's place among the other's
// accepted followers.
export const onUserFollowingChanged = onDocumentUpdated(
    { document: "users/{uid}", region: REGION },
    async (event) => {
        const removed = removedFollowingIds(event.data?.before?.data(), event.data?.after?.data());
        if (removed.length === 0) return;

        const uid = event.params.uid;
        const users = getFirestore().collection("users");
        const results = await Promise.allSettled(removed.flatMap((otherId) => [
            users.doc(otherId).collection("follow_requests").doc(uid).delete(),
            users.doc(uid).collection("follow_requests").doc(otherId).delete(),
            followerRef(otherId, uid).delete(),
        ]));
        for (const result of results) {
            if (result.status === "rejected") {
                console.error(`Follow request cleanup for user ${uid}: ${result.reason?.message}`);
            }
        }
    }
);

// A private profile's accepted followers. Only these functions write them, so unlike the follower's
// own following_ids they can be believed.
const followerRef = (uid, followerId) => getFirestore().collection("users").doc(uid).collection("followers").doc(followerId);

async function writeAll(writes) {
    // A batch takes at most 500 writes.
    for (let start = 0; start < writes.length; start += 500) {
        const batch = getFirestore().batch();
        for (const write of writes.slice(start, start + 500)) write(batch);
        await batch.commit();
    }
}

// Whoever follows a profile when it goes private stays a follower.
async function keepFollowers(uid, user) {
    const following = await getFirestore().collection("users").where("following_ids", "array-contains", uid).select().get();
    const ids = initialFollowers(uid, user, following.docs.map((doc) => doc.id));
    await writeAll(ids.map((id) => (batch) => batch.set(followerRef(uid, id), { date_created: FieldValue.serverTimestamp() })));
}

// Copies what other people may see of users/{uid} to public_profiles/{uid}. It reads the profile
// again, so two quick saves handled out of order still end on the newest.
async function copyPublicProfile(uid) {
    const db = getFirestore();
    const ref = db.collection("public_profiles").doc(uid);
    await db.runTransaction(async (tx) => {
        const user = (await tx.get(db.collection("users").doc(uid))).data();
        if (user) tx.set(ref, publicProfile(user, uid));
        else tx.delete(ref);
    });
}

export const onUserPublicProfileChanged = onDocumentWritten(
    { document: "users/{uid}", region: REGION },
    async (event) => {
        if (!publicProfileChanged(event.data?.before?.data(), event.data?.after?.data())) return;
        await copyPublicProfile(event.params.uid);
    }
);

// Profiles saved before public_profiles and followers existed. It runs through them once per project,
// within an hour of the deploy, and then costs one read an hour. Raise the version to run it again,
// as a change to PUBLIC_PROFILE_FIELDS needs.
export const ACCOUNT_PRIVACY_VERSION = 1;
export const prepareAccountPrivacy = onSchedule(
    { schedule: "every 60 minutes", timeZone: "Etc/UTC", region: REGION, timeoutSeconds: 540 },
    async () => {
        const db = getFirestore();
        const state = db.collection("server_state").doc("account_privacy");
        if ((await state.get()).data()?.version === ACCOUNT_PRIVACY_VERSION) return;
        const users = await db.collection("users").select("is_private", "blocked_user_ids").get();
        for (const user of users.docs) {
            await copyPublicProfile(user.id);
            if (user.data().is_private === true) await keepFollowers(user.id, user.data());
        }
        await state.set({ version: ACCOUNT_PRIVACY_VERSION, date_completed: FieldValue.serverTimestamp() });
        console.log(`Prepared ${users.size} profiles.`);
    }
);

// A profile going from private to public accepts every pending request, as Instagram does. Each
// becomes an ordinary acceptance, so onFollowRequestUpdated writes the follow and the notification.
// One going private keeps the followers it has.
export const onUserPrivacyChanged = onDocumentUpdated(
    { document: "users/{uid}", region: REGION },
    async (event) => {
        const before = event.data?.before?.data();
        const after = event.data?.after?.data();
        if (wentPrivate(before, after)) return keepFollowers(event.params.uid, after);
        if (!planAutoAccept(before, after, [])) return;

        const requestsRef = getFirestore().collection("users").doc(event.params.uid).collection("follow_requests");
        const pending = await requestsRef.where("status", "==", "pending").get();
        const accept = planAutoAccept(before, after, pending.docs.map((doc) => ({ id: doc.id, data: doc.data() })));

        await writeAll(accept.map((requesterId) => (batch) => batch.update(requestsRef.doc(requesterId), { status: "accepted" })));
    }
);

// ---------------------------------------------------------------------------
// Usernames
// ---------------------------------------------------------------------------

import {
    planUsernameRelease, shouldReleaseReservation, publicProfile, publicProfileChanged, wentPrivate, initialFollowers,
} from "./lib.js";

// The app reserves usernames/{handle} before setting users/{uid}.username, and rules only let the
// owner delete a reservation. When a username changes, or the account is deleted, the old handle is
// released here so someone else can claim it. Written, not just updated, so deletion is covered too.
export const onUsernameChanged = onDocumentWritten(
    { document: "users/{uid}", region: REGION },
    async (event) => {
        const handle = planUsernameRelease(event.data?.before?.data(), event.data?.after?.data());
        if (!handle) return;

        const db = getFirestore();
        const ref = db.collection("usernames").doc(handle);
        await db.runTransaction(async (tx) => {
            const snap = await tx.get(ref);
            if (snap.exists && shouldReleaseReservation(snap.data(), event.params.uid)) {
                tx.delete(ref);
            }
        });
    }
);

// A reservation is good for one username: claiming another lets go of any this person is not using,
// so nobody can hold a stock of them. The one in use stays until the profile moves to the new one.
export const onUsernameReserved = onDocumentCreated(
    { document: "usernames/{handle}", region: REGION },
    async (event) => {
        const uid = event.data?.data()?.user_id;
        if (!uid) return;
        const db = getFirestore();
        await db.runTransaction(async (tx) => {
            const held = await tx.get(db.collection("usernames").where("user_id", "==", uid));
            if (held.size < 2) return;
            const inUse = (await tx.get(db.collection("users").doc(uid))).data()?.username;
            const newest = held.docs.reduce((a, b) => (b.createTime.toMillis() > a.createTime.toMillis() ? b : a));
            for (const reservation of held.docs) {
                if (reservation.id !== inUse && reservation.id !== newest.id) tx.delete(reservation.ref);
            }
        });
    }
);

// Scheduled pushes: streak reminder, Sunday digest
// ---------------------------------------------------------------------------

// Every users/{uid}/private/settings doc, with its uid. Both scheduled pushes run hourly and pick
// the users whose local hour matches, so each walks all of them.
// ponytail: a full scan of the private group every hour; store a UTC send hour and query on it
// once the user count makes this slow.
async function allPrivateSettings() {
    const snap = await getFirestore().collectionGroup("private").get();
    return snap.docs
        .filter((doc) => doc.id === "settings" && doc.ref.parent.parent)
        .map((doc) => ({ uid: doc.ref.parent.parent.id, settings: doc.data() }));
}

// `pushes` are { uid, settings, message }, with no message where there is nothing to say.
async function sendAll(label, pushes) {
    const due = pushes.filter(({ message }) => message);
    const reached = await Promise.all(due.map(({ uid, message, settings }) => sendToDevices(uid, message, settings)));
    console.log(`${label}: reached ${reached.filter((devices) => devices > 0).length} of ${due.length}.`);
}

// Hourly, on the hour. In each user's reminder hour (local), a user whose weekly streak needs a
// session today and who has not trained today is told so. The streak is the app's WeeklyStreak
// copy in the same private settings doc, so nothing else is read.
export const streakReminder = onSchedule(
    { schedule: "0 * * * *", timeZone: "Etc/UTC", region: REGION },
    async () => {
        const now = new Date();
        await sendAll("Streak reminder", (await allPrivateSettings()).map(({ uid, settings }) => (
            { uid, settings, message: buildStreakReminderPush(settings, now) }
        )));
    }
);

// Of the people `uid` follows, those whose workouts go into their digest.
async function digestFriends(uid, followingIds) {
    const ids = [...new Set(followingIds ?? [])].filter((id) => id !== uid && isPlainId(id)).slice(0, DIGEST_MOST_FOLLOWED);
    if (ids.length === 0) return [];
    const db = getFirestore();
    const [people, accepted] = await Promise.all([
        db.getAll(...ids.map((id) => db.collection("users").doc(id))),
        db.getAll(...ids.map((id) => followerRef(id, uid))),
    ]);
    return ids.filter((_, index) => countsInDigest(uid, people[index].data(), accepted[index].exists));
}

// Hourly, on the hour, sending to the users for whom it is Sunday 18:00: how many sessions they
// and their friends logged in the last seven days: those who follow them back and whose workouts they may
// see. No friends, or nobody trained: no digest.
export const weeklyDigest = onSchedule(
    { schedule: "0 * * * *", timeZone: "Etc/UTC", region: REGION },
    async () => {
        const now = new Date();
        const since = digestWindowStart(now);
        const users = getFirestore().collection("users");
        const sessionsSince = async (uid, collection = "workout_sessions") => countTrainingSessions(
            (await users.doc(uid).collection(collection).where("date_created", ">=", since).get()).docs.map((d) => d.data())
        );
        const due = (await allPrivateSettings()).filter(({ settings }) => isWeeklyDigestDue(settings, now));
        const pushes = await Promise.all(due.map(async ({ uid, settings }) => {
            const following = await digestFriends(uid, (await users.doc(uid).get()).data()?.following_ids);
            if (following.length === 0) return { uid, settings, message: null };
            // A workout kept private counts for its author and is never in anyone's circle.
            const [kept, mine, ...circle] = await Promise.all([
                sessionsSince(uid, "private_workouts"), ...[uid, ...following].map((id) => sessionsSince(id)),
            ]);
            return { uid, settings, message: buildWeeklyDigestPush(settings, {
                mine: mine + kept, circle: circle.reduce((a, b) => a + b, 0), followingCount: following.length,
            }, now) };
        }));
        await sendAll("Weekly digest", pushes);
    }
);

// Account deletion cleanup
// ---------------------------------------------------------------------------

// Imported here rather than at the top so this block merges without touching the shared import lines.
import { onDocumentDeleted } from "firebase-functions/v2/firestore";
import { getStorage } from "firebase-admin/storage";
import { planUserDeletion } from "./lib.js";

// The app deletes only users/{uid} (after stopping its listeners) and then the Auth user. This removes
// everything else: every subcollection, the user's id in other people's following_ids,
// blocked_user_ids and liked_by_user_ids, their sent follow requests, comments (theirs, and others' on
// their sessions), notifications they caused, username reservations, exercises, diet plan, shares,
// challenges, groups, invites, reports by or about them, streaks, their public profile and Storage uploads. What to write is decided by planUserDeletion in lib.js.
export const onUserDeleted = onDocumentDeleted(
    { document: "users/{uid}", region: REGION, timeoutSeconds: 540, memory: "512MiB", secrets: [STRAVA_CLIENT_SECRET] },
    async (event) => {
        const uid = event.params.uid;
        const db = getFirestore();
        const userRef = db.collection("users").doc(uid);
        const paths = (query) => query.select().get().then((snap) => snap.docs.map((doc) => doc.ref.path));
        // First, so that a failure further down can't lose it: who to have erased by the services outside
        // Firestore. Only the functions read it.
        await db.collection("erasures").doc(uid).set({ requested_at: FieldValue.serverTimestamp() });
        const ids = (collection) => collection.listDocuments().then((refs) => refs.map((ref) => ref.id));

        // Everything is read before the recursive delete, which takes the recipe and food ids with it.
        const comments = db.collection("workout_session_comments");
        const [
            followers, blockers, followRequests, likedSessions, commentsByUser, commentsOnSessions,
            notifications, usernames, exercises, recipeTemplates, foods, owned, challenges, invitedChallenges,
        ] = await Promise.all([
            paths(db.collection("users").where("following_ids", "array-contains", uid)),
            paths(db.collection("users").where("blocked_user_ids", "array-contains", uid)),
            paths(db.collectionGroup("follow_requests").where("requester_id", "==", uid)),
            paths(db.collectionGroup("workout_sessions").where("liked_by_user_ids", "array-contains", uid)),
            paths(comments.where("author_id", "==", uid)),
            paths(comments.where("session_author_id", "==", uid)),
            paths(db.collectionGroup("notifications").where("actor_id", "==", uid)),
            paths(db.collection("usernames").where("user_id", "==", uid)),
            db.collection("exercise_templates").where("author_id", "==", uid).select().get()
                .then((snap) => snap.docs.map((doc) => doc.id)),
            ids(userRef.collection("recipe_templates")),
            ids(userRef.collection("foods")),
            Promise.all([
                ["shares", "from_user_id"], ["shares", "to_user_id"], ["invites", "inviter_id"],
                ["reports", "reporter_id"], ["reports", "target_author_id"], ["moderation_queue", "target_author_id"],
                ["push_claims", "recipient_id"], ["push_claims", "actor_id"],
            ].map(([collection, field]) => paths(db.collection(collection).where(field, "==", uid)))).then((lists) => lists.flat()),
            db.collection("challenges").where("member_ids", "array-contains", uid).select("owner_id").get().then((snap) => snap.docs),
            paths(db.collection("challenges").where("invited_ids", "array-contains", uid)),
        ]);
        const ownChallenges = challenges.filter((doc) => doc.data().owner_id === uid);

        await db.recursiveDelete(userRef);
        // The strava_activities and coach_chats went with the user document; the tokens and the
        // coach's usage count live outside it.
        await forgetStrava(uid, { revoke: true });
        await db.collection("coach_usage").doc(uid).delete();
        // A group they owned goes to another member. onGroupChanged takes their week out of each.
        await Promise.all((await groupsOf(uid)).map((ref) => leaveGroup(ref, () => uid)));
        // Each with what is under it: everyone's progress, and the streak's days.
        await Promise.all([db.collection("user_streaks").doc(uid), ...ownChallenges.map((doc) => doc.ref)].map((ref) => db.recursiveDelete(ref)));

        const plan = planUserDeletion(uid, {
            followers, blockers, followRequests, likedSessions,
            comments: [...commentsByUser, ...commentsOnSessions],
            notifications, usernames, exercises, recipeTemplates, foods, owned,
            following: event.data?.data()?.following_ids,
            invitedChallenges,
            joinedChallenges: challenges.filter((doc) => !ownChallenges.includes(doc)).map((doc) => doc.ref.path),
        });
        for (const writes of plan.batches) {
            const batch = db.batch();
            for (const write of writes) {
                const ref = db.doc(write.path);
                if (write.type === "delete") batch.delete(ref);
                else batch.update(ref, { [write.field]: FieldValue.arrayRemove(write.value) });
            }
            try {
                await batch.commit();
            } catch (error) {
                // One document deleted meanwhile fails its batch; the others still run.
                console.error(`Account cleanup for user ${uid}: ${error.message}`);
            }
        }

        const bucket = getStorage().bucket();
        const results = await Promise.allSettled([
            ...plan.storagePrefixes.map((prefix) => bucket.deleteFiles({ prefix })),
            ...plan.storageFiles.map((file) => bucket.file(file).delete({ ignoreNotFound: true })),
        ]);
        for (const result of results) {
            if (result.status === "rejected") {
                console.error(`Storage cleanup for user ${uid}: ${result.reason?.message}`);
            }
        }
    }
);

// Deleted accounts: the services outside Firestore
// ---------------------------------------------------------------------------

import { eraseFromGoogleAnalytics, eraseFromMixpanel, eraseFromRevenueCat } from "./erasures.js";

// REVENUECAT_SECRET_KEY only reads, for the coach, so deleting has a key of its own.
const REVENUECAT_ERASE_KEY = defineSecret("REVENUECAT_ERASE_KEY");
const MIXPANEL_PROJECT_TOKEN = defineSecret("MIXPANEL_PROJECT_TOKEN");
const MIXPANEL_ERASE_TOKEN = defineSecret("MIXPANEL_ERASE_TOKEN");
const ANALYTICS_PROPERTY_ID = defineString("ANALYTICS_PROPERTY_ID");

// Google Analytics takes 500 requests a day.
export const ERASURES_PER_RUN = 200;
// Statistics still waiting on the phone when the account went have arrived by then.
const ERASURE_DELAY_MS = 24 * 60 * 60 * 1000;

// Works through what onUserDeleted left in erasures/{uid}. A service that accepts is marked there, one that
// doesn't is asked again the next day, and the entry goes once all three have accepted. It ends in an error
// while any is refusing, so that an expired token shows in the function's own error rate.
export const eraseOutsideRecords = onSchedule(
    { schedule: "every day 04:00", timeZone: "Etc/UTC", region: REGION, timeoutSeconds: 540, secrets: [REVENUECAT_ERASE_KEY, MIXPANEL_PROJECT_TOKEN, MIXPANEL_ERASE_TOKEN] },
    async () => {
        const db = getFirestore();
        const due = await db.collection("erasures").where("requested_at", "<=", new Date(Date.now() - ERASURE_DELAY_MS))
            .orderBy("requested_at").limit(ERASURES_PER_RUN).get();
        const entries = new Map();
        for (const entry of due.docs) {
            // The profile went and the sign-in didn't, and they carried on: nothing of theirs may be erased.
            if ((await db.collection("users").doc(entry.id).get()).exists) await entry.ref.delete();
            else entries.set(entry.id, { ref: entry.ref, accepted: new Set(entry.data().accepted ?? []) });
        }

        const services = {
            revenuecat: (uids) => eraseFromRevenueCat(uids, { projectId: REVENUECAT_PROJECT_ID.value(), apiKey: REVENUECAT_ERASE_KEY.value() }),
            mixpanel: (uids) => eraseFromMixpanel(uids, { projectToken: MIXPANEL_PROJECT_TOKEN.value(), oauthToken: MIXPANEL_ERASE_TOKEN.value() }),
            analytics: (uids) => eraseFromGoogleAnalytics(uids, { propertyId: ANALYTICS_PROPERTY_ID.value() }),
        };
        const errors = [];
        await Promise.all(Object.entries(services).map(async ([name, erase]) => {
            const uids = [...entries].filter(([, { accepted }]) => !accepted.has(name)).map(([uid]) => uid);
            if (uids.length === 0) return;
            const result = await erase(uids);
            errors.push(...result.errors);
            for (const uid of result.done) entries.get(uid).accepted.add(name);
        }));

        const isDone = ({ accepted }) => Object.keys(services).every((name) => accepted.has(name));
        await writeAll([...entries.values()].map((entry) => (batch) => (isDone(entry)
            ? batch.delete(entry.ref) : batch.update(entry.ref, { accepted: [...entry.accepted] }))));
        console.log(`Erasures: ${[...entries.values()].filter(isDone).length} of ${entries.size} accounts finished.`);
        if (errors.length > 0) throw new Error(`${errors.length} refused. ${[...new Set(errors)].slice(0, 5).join(" | ")}`);
    }
);

// Report moderation
// ---------------------------------------------------------------------------

import { getAuth } from "firebase-admin/auth";
import { planReportModeration, isTrustedReporter } from "./lib.js";

// Which of these accounts' reports count. Firebase looks up at most 100 accounts at a time.
async function trustedReporters(ids) {
    const trusted = new Set();
    for (let start = 0; start < ids.length; start += 100) {
        const { users } = await getAuth().getUsers(ids.slice(start, start + 100).map((uid) => ({ uid })));
        for (const account of users) if (isTrustedReporter(account, Date.now())) trusted.add(account.uid);
    }
    return trusted;
}

// A new reports/{id}: once three distinct people, with accounts that count, have open reports on the same session or comment,
// set hidden: true on it (the app then shows it only to its author) and queue it for review in
// moderation_queue/{targetId}. What to write is decided by planReportModeration in lib.js. Queries on
// target_id alone, a single-field index, and filters status and type there.
export const onReportCreated = onDocumentCreated(
    { document: "reports/{reportId}", region: REGION },
    async (event) => {
        const report = event.data?.data();
        if (!report?.target_id) return;
        const db = getFirestore();
        const snap = await db.collection("reports").where("target_id", "==", report.target_id).get();
        const reports = snap.docs.map((doc) => doc.data());
        // Nothing to look up until three people have reported it.
        if (!planReportModeration(report, reports)) return;
        const trusted = await trustedReporters([...new Set(reports.map((other) => other.reporter_id).filter(Boolean))]);
        const plan = planReportModeration(report, reports.filter((other) => trusted.has(other.reporter_id)));
        if (!plan) return;

        await db.collection("moderation_queue").doc(plan.queueId).set(
            { ...plan.queue, date_updated: FieldValue.serverTimestamp() },
            { merge: true }
        );
        if (!plan.hidePath) return;
        try {
            await db.doc(plan.hidePath).update({ hidden: true });
        } catch (error) {
            // The content was deleted meanwhile, or the report named the wrong author.
            console.error(`Report moderation: could not hide ${plan.hidePath}: ${error.message}`);
        }
    }
);

// ---------------------------------------------------------------------------
// Challenges
// ---------------------------------------------------------------------------

import {
    sessionJustEnded, activeChallengesFor, planChallengeProgress, isUsableId, newlyAsked, planAsking, buildInvitedNotification,
    withoutChallengeSession, TOGETHER, groupWithout, whoLeavesAfterBlock, withoutBlocks,
} from "./lib.js";

// Everyone who follows `ownerId`: the only people they may ask into something.
const followersOf = async (ownerId) => (await getFirestore().collection("users")
    .where("following_ids", "array-contains", ownerId).select().get()).docs.map((doc) => doc.id);

// Turns what `asking` (newlyAsked) put in the challenge or group at `ref` into invitations: everyone put straight
// into it is asked instead, and only `allowed` are. Returns who really was asked.
function askPeople(ref, asking, allowed) {
    return getFirestore().runTransaction(async (tx) => {
        const current = (await tx.get(ref)).data();
        if (!current) return [];
        const { invited, ...lists } = planAsking(asking, current, allowed);
        tx.update(ref, lists);
        return invited;
    });
}

// Tells each of `people` once, which onActivityNotificationCreated turns into the push.
async function tellAsked(kind, id, ownerId, people) {
    if (people.length === 0) return;
    const users = getFirestore().collection("users");
    const owner = (await users.doc(ownerId).get()).data();
    for (const personId of people) {
        try {
            // create, not set: asked again after leaving, or by a retry, they aren't told twice.
            await users.doc(personId).collection("notifications").doc(`${kind}_invited_${id}`)
                .create(buildInvitedNotification(kind, id, ownerId, owner, personId));
        } catch (error) {
            if (error.code !== 6) console.error(`${kind} ${id}: could not ask ${personId}: ${error.message}`); // 6 = ALREADY_EXISTS
        }
    }
}

// Nobody is in a challenge until they say yes. Anyone its owner put straight into it, as the older apps do, is
// asked instead, and only people who follow the owner are: the rules cannot look up fifty of them.
export const onChallengeMembersChanged = onDocumentWritten(
    { document: "challenges/{challengeId}", region: REGION },
    async (event) => {
        const after = event.data?.after?.data();
        const asking = after && newlyAsked(event.data.before?.data(), after);
        if (!asking) return;
        const invited = await askPeople(event.data.after.ref, asking, await followersOf(after.owner_id));
        const endsAt = toDate(after.ends_at);
        if (endsAt && endsAt <= new Date()) return;
        await tellAsked("challenge", event.params.challengeId, after.owner_id, invited);
    }
);

// A group asks as a challenge does, and nobody is asked into one with someone they blocked or who blocked them.
// Whoever is no longer in it leaves nothing of their week behind, and a deleted group leaves nobody's.
export const onGroupChanged = onDocumentWritten(
    { document: "groups/{groupId}", region: REGION },
    async (event) => {
        const before = event.data?.before?.data();
        const after = event.data?.after?.data();
        const db = getFirestore();
        const weeks = db.collection("groups").doc(event.params.groupId).collection("weeks");
        const left = (before?.member_ids ?? []).filter((id) => isUsableId(id) && !(after?.member_ids ?? []).includes(id));
        await Promise.all(left.map((id) => weeks.doc(id).delete()));

        const asking = after && newlyAsked(before, after);
        if (!asking) return;
        const followers = new Set(await followersOf(after.owner_id));
        const everyone = [...new Set([...(after.member_ids ?? []), ...(after.invited_ids ?? [])])].filter(isUsableId);
        const people = await db.getAll(...everyone.map((id) => db.collection("users").doc(id)));
        const blocks = Object.fromEntries(people.map((doc) => [doc.id, doc.data()?.blocked_user_ids ?? []]));
        const allowed = withoutBlocks(asking.people.filter((id) => followers.has(id)), everyone, blocks);
        const invited = await askPeople(event.data.after.ref, asking, allowed);
        await tellAsked("group", event.params.groupId, after.owner_id, invited);
    }
);

// Takes someone out of a group, and deletes one nobody is left in.
function leaveGroup(ref, whoLeaves) {
    return getFirestore().runTransaction(async (tx) => {
        const group = (await tx.get(ref)).data();
        const uid = group && whoLeaves(group);
        if (!uid) return;
        const left = groupWithout(group, uid);
        if (left) tx.update(ref, left);
        else tx.delete(ref);
    });
}

// The groups someone is in, and those they are asked into.
async function groupsOf(uid) {
    const groups = getFirestore().collection("groups");
    const found = await Promise.all(["member_ids", "invited_ids"].map((field) => groups.where(field, "array-contains", uid).select().get()));
    return found.flatMap((snap) => snap.docs.map((doc) => doc.ref));
}

// When a member finishes a session, each running challenge they are in gains one session in
// challenges/{id}/progress/{uid}, which only this function writes. Reaching the target writes a
// challenge_complete notification, which onActivityNotificationCreated turns into the push: for the one who
// reached it in a race, for every member where the target is shared. The
// counted session ids ride along in the progress doc, so a retried trigger does not count twice.
export const onWorkoutSessionEndedForChallenges = onDocumentWritten(
    { document: "users/{uid}/workout_sessions/{sessionId}", region: REGION },
    async (event) => {
        const after = event.data?.after?.data();
        if (!sessionJustEnded(event.data?.before?.data(), after)) return;

        const { uid, sessionId } = event.params;
        const db = getFirestore();
        const snap = await db.collection("challenges").where("member_ids", "array-contains", uid).get();
        const challenges = activeChallengesFor(snap.docs.map((doc) => ({ ...doc.data(), id: doc.id })), uid, after.ended_at);
        if (challenges.length === 0) return;

        const user = (await db.collection("users").doc(uid).get()).data();
        for (const challenge of challenges) {
            const everyones = db.collection("challenges").doc(challenge.id).collection("progress");
            const progressRef = everyones.doc(uid);
            try {
                await db.runTransaction(async (tx) => {
                    // Kept to themselves since, or deleted: then it counts for nobody else to see.
                    if (!(await tx.get(event.data.after.ref)).exists) return;
                    const own = (await tx.get(progressRef)).data();
                    // Only who is in it now counts: the app adds up the same people.
                    const others = challenge.kind === TOGETHER
                        ? (await tx.get(everyones)).docs.filter((doc) => doc.id !== uid && challenge.member_ids.includes(doc.id)) : [];
                    const plan = planChallengeProgress(challenge, uid, sessionId, own, user, new Date(),
                        others.reduce((sum, doc) => sum + (doc.data().sessions ?? 0), 0));
                    if (!plan) return;
                    const finishers = plan.completedFor.map((id) => db.collection("users").doc(id));
                    const people = finishers.length > 1 ? await tx.getAll(...finishers) : [];
                    tx.set(progressRef, plan.progress);
                    for (const [index, ref] of finishers.entries()) {
                        // Each person's own doing, so that muting whoever did the last one hides nothing.
                        const named = people[index] ? { actor_id: ref.id, actor_name: userDisplayName(people[index].data()), session_author_id: ref.id } : {};
                        tx.set(ref.collection("notifications").doc(plan.notificationId), { ...plan.notification, ...named });
                    }
                });
            } catch (error) {
                console.error(`Challenge ${challenge.id} progress for user ${uid}: ${error.message}`);
            }
        }
    }
);

// A workout its author keeps to themselves counts toward no challenge, whose count others read. One made
// private after it was counted is taken off again.
export const onWorkoutKeptPrivate = onDocumentCreated(
    { document: "users/{uid}/private_workouts/{sessionId}", region: REGION },
    async (event) => {
        const { uid, sessionId } = event.params;
        const db = getFirestore();
        const snap = await db.collection("challenges").where("member_ids", "array-contains", uid).get();
        for (const challenge of snap.docs) {
            const progressRef = challenge.ref.collection("progress").doc(uid);
            await db.runTransaction(async (tx) => {
                const progress = withoutChallengeSession(challenge.data(), sessionId, (await tx.get(progressRef)).data());
                if (progress) tx.set(progressRef, progress);
            });
        }
    }
);

// ---------------------------------------------------------------------------
// Invites
// ---------------------------------------------------------------------------

import {
    normaliseInviteCode, planInviteAcceptance, inviteOutcome, buildFollowNotification, buildInviteFollowRequest,
} from "./lib.js";

// A compound://join/<code> link or a typed code. Follows both ways between the caller and the
// inviter, as a follow request where the one to be followed is private, and counts the use. Every
// write is someone else's document at least once, so it happens here. One transaction, so two
// acceptances cannot both take the last use. Returns the inviter's id for the app to open their
// profile, and what each direction became.
export const acceptInvite = onCall(CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const code = normaliseInviteCode(request.data?.code);
    if (!code) throw new HttpsError("invalid-argument", "That doesn't look like an invite code.");

    const db = getFirestore();
    const users = db.collection("users");
    const inviteRef = db.collection("invites").doc(code);

    return db.runTransaction(async (tx) => {
        const inviteDoc = await tx.get(inviteRef);
        const invite = inviteDoc.data();
        const [inviterDoc, inviteeDoc] = invite
            ? await Promise.all([tx.get(users.doc(invite.inviter_id)), tx.get(users.doc(uid))])
            : [null, null];
        const plan = planInviteAcceptance({
            callerId: uid, invite, inviter: inviterDoc?.data(), invitee: inviteeDoc?.data(),
        });
        if (plan.error) throw new HttpsError(...plan.error);

        const { inviterId } = plan;
        const inviter = inviterDoc.data();
        const invitee = inviteeDoc.data();
        const now = new Date();
        const apply = (direction, followerId, follower, followedId) => {
            if (direction === "follow") {
                // update, not set: a missing user document must not come back as a stub.
                tx.update(users.doc(followerId), { following_ids: FieldValue.arrayUnion(followedId) });
                tx.set(
                    users.doc(followedId).collection("notifications").doc(`follow_${followerId}`),
                    buildFollowNotification(follower, { followerId, followedId }, now)
                );
            } else if (direction === "request") {
                tx.set(
                    users.doc(followedId).collection("follow_requests").doc(followerId),
                    buildInviteFollowRequest(follower, followerId, now)
                );
            }
        };
        apply(plan.inviteeFollows, uid, invitee, inviterId);
        apply(plan.inviterFollows, inviterId, inviter, uid);
        if (plan.countsUse) tx.update(inviteRef, { uses: FieldValue.increment(1) });

        return {
            inviter_id: inviterId,
            you_follow: inviteOutcome(plan.inviteeFollows),
            they_follow: inviteOutcome(plan.inviterFollows),
        };
    });
});

// MARK: - Web share page

import { onRequest } from "firebase-functions/v2/https";
import { buildSessionPageHtml, notFoundPageHtml, parseSessionPath, personalRecordLines } from "./lib.js";

// Hosting rewrites /s/** here (firebase.json). Public and unauthenticated by design, so it reads
// with the Admin SDK and lets buildSessionPageHtml refuse private authors and hidden sessions,
// answering every refusal with the same 404 so the page never confirms a session exists.
export const sessionPage = onRequest({ region: REGION }, async (req, res) => {
    const notFound = () => res.status(404).set("Cache-Control", "public, max-age=60").send(notFoundPageHtml());
    const ids = parseSessionPath(req.path);
    if (req.method !== "GET" && req.method !== "HEAD") return res.status(405).send("");
    if (!ids) return notFound();

    const author = getFirestore().collection("users").doc(ids.authorId);
    const [authorDoc, sessionDoc] = await Promise.all([author.get(), author.collection("workout_sessions").doc(ids.sessionId).get()]);
    const session = sessionDoc.exists ? { id: sessionDoc.id, ...sessionDoc.data() } : null;
    if (!buildSessionPageHtml({ session, author: authorDoc.data() })) return notFound();

    const html = buildSessionPageHtml({
        session,
        author: authorDoc.data(),
        recordLines: await sharedRecordLines(author, session),
        url: `https://${PROJECT_ID}.web.app/s/${ids.authorId}/${ids.sessionId}`,
    });
    // Short CDN cache: going private takes effect within ten minutes.
    res.set("Cache-Control", "public, max-age=300, s-maxage=600").send(html);
});

// The records a shared page shows. Working them out reads every earlier workout, and anyone may open
// the page, so the answer is kept for a day, under the author so that it goes with the account.
async function sharedRecordLines(author, session) {
    const kept = author.collection("session_pages").doc(session.id);
    const page = (await kept.get()).data();
    const modified = toDate(session.date_modified)?.getTime() ?? 0;
    if (page?.session_modified === modified && Date.now() - toDate(page.date_created).getTime() < 24 * 60 * 60 * 1000) {
        return page.record_lines;
    }
    const prior = await author.collection("workout_sessions").where("date_created", "<", session.date_created).get();
    const lines = personalRecordLines(session, prior.docs.map((d) => ({ id: d.id, ...d.data() })));
    await kept.set({ record_lines: lines, session_modified: modified, date_created: new Date() });
    return lines;
}

// Strava
// ---------------------------------------------------------------------------
// The tokens live in strava_connections/{uid}, which no client can read. The app asks for a
// short-lived access token when it uploads; the refresh token and the client secret never leave
// the server. Compound only posts to Strava: nothing here reads an athlete's activities. A webhook
// drops a revoked connection.

const stravaConnections = () => getFirestore().collection("strava_connections");
const stravaActivities = (uid) => getFirestore().collection("users").doc(uid).collection("strava_activities");

async function postStravaToken(form) {
    return fetch(STRAVA_TOKEN_URL, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams(form),
    });
}

const stravaGet = (path, accessToken) => fetch(`${STRAVA_API}${path}`, { headers: { Authorization: `Bearer ${accessToken}` } });

// Drops a connection, and anything an older version imported through it. Revoking is best-effort: the tokens are
// gone from here either way. Strava's terms ask for the data to go when access does.
async function forgetStrava(uid, { revoke }) {
    const ref = stravaConnections().doc(uid);
    const snap = await ref.get();
    if (revoke && snap.exists) {
        const { client_id: clientId, refresh_token: refreshToken } = snap.data();
        try {
            await fetch(STRAVA_REVOKE_URL, {
                method: "POST",
                headers: {
                    Authorization: basicAuthHeader(clientId, STRAVA_CLIENT_SECRET.value()),
                    "Content-Type": "application/x-www-form-urlencoded",
                },
                body: new URLSearchParams({ token: refreshToken }),
            });
        } catch (error) {
            console.warn(`Strava revoke for ${uid} failed: ${error.message}`);
        }
    }
    await Promise.all([ref.delete(), getFirestore().recursiveDelete(stravaActivities(uid))]);
}

// A current access token for uid, refreshed and stored when it is within a minute of expiring
// (or always, with `force`). A refresh Strava refuses means access was revoked: the connection
// is dropped and permission-denied thrown. No connection is not-found.
async function validStravaToken(uid, { force = false } = {}) {
    const ref = stravaConnections().doc(uid);
    const snap = await ref.get();
    if (!snap.exists) throw new HttpsError("not-found", "Strava is not connected");
    const connection = snap.data();
    if (!force && !stravaTokenNeedsRefresh(connection.expires_at, Date.now() / 1000)) {
        return { access_token: connection.access_token, expires_at: connection.expires_at };
    }
    const form = stravaTokenForm({ clientId: connection.client_id, refreshToken: connection.refresh_token }, STRAVA_CLIENT_SECRET.value());
    const response = await postStravaToken(form);
    if (!response.ok) {
        const code = stravaTokenErrorCode(response.status);
        if (code === "permission-denied") await forgetStrava(uid, { revoke: false });
        throw new HttpsError(code, `Strava refresh returned ${response.status}`);
    }
    const body = await response.json();
    await ref.update({ access_token: body.access_token, refresh_token: body.refresh_token, expires_at: body.expires_at });
    return { access_token: body.access_token, expires_at: body.expires_at };
}

// Connects with a code from Strava's consent page, or with a refresh token an older build kept in
// the Keychain. One Compound account per athlete: another account holding this athlete loses it.
export const stravaConnect = onCall(STRAVA_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const form = stravaTokenForm(request.data, STRAVA_CLIENT_SECRET.value());
    if (!form) throw new HttpsError("invalid-argument", "clientId and either code or refreshToken are required");
    const response = await postStravaToken(form);
    if (!response.ok) {
        console.warn(`Strava connect ${form.grant_type} failed: ${response.status}`);
        throw new HttpsError(stravaTokenErrorCode(response.status), `Strava returned ${response.status}`);
    }
    const body = await response.json();
    if (form.grant_type === "authorization_code" && !grantsUpload(body.scope)) {
        throw new HttpsError("failed-precondition", "Strava did not grant activity:write");
    }
    let athlete = body.athlete;
    if (!athlete) {
        const athleteResponse = await stravaGet("/athlete", body.access_token);
        if (!athleteResponse.ok) throw new HttpsError("unavailable", `Strava athlete returned ${athleteResponse.status}`);
        athlete = await athleteResponse.json();
    }
    athlete = stravaAthlete(athlete);

    const others = await stravaConnections().where("athlete_id", "==", athlete.id).get();
    await Promise.all(others.docs.filter((doc) => doc.id !== uid).map((doc) => forgetStrava(doc.id, { revoke: false })));
    await stravaConnections().doc(uid).set({
        client_id: form.client_id,
        athlete_id: athlete.id,
        access_token: body.access_token,
        refresh_token: body.refresh_token,
        expires_at: body.expires_at,
        scope: body.scope ?? "",
        athlete,
        connected_at: FieldValue.serverTimestamp(),
    });
    return { access_token: body.access_token, expires_at: body.expires_at, athlete };
});

export const stravaAccessToken = onCall(STRAVA_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    return validStravaToken(uid);
});

export const stravaConnection = onCall(STRAVA_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    const snap = await stravaConnections().doc(uid).get();
    return snap.exists ? { connected: true, athlete: snap.data().athlete } : { connected: false };
});

export const stravaDisconnect = onCall(STRAVA_CALLABLE_OPTIONS, async (request) => {
    const uid = requireAuth(request);
    await forgetStrava(uid, { revoke: true });
    return {};
});

// Strava's push subscription calls this. Only a revoked connection matters here; events about
// activities are answered and dropped. It only queues: Strava wants an answer within two seconds,
// and onStravaEventCreated does the work.
export const stravaWebhook = onRequest({ region: REGION, secrets: [STRAVA_WEBHOOK_VERIFY_TOKEN] }, async (req, res) => {
    if (req.method === "GET") {
        const verified = req.query["hub.mode"] === "subscribe"
            && req.query["hub.verify_token"] === STRAVA_WEBHOOK_VERIFY_TOKEN.value();
        return verified ? res.json({ "hub.challenge": req.query["hub.challenge"] }) : res.status(403).send("");
    }
    if (req.method !== "POST") return res.status(405).send("");
    const event = parseStravaWebhook(req.body);
    if (!event) return res.status(400).send("");
    if (isDeauthorization(event) && shouldCheckStrava((await stravaOwner(event.owner_id))?.data(), Date.now())) {
        await getFirestore().collection("strava_events").add({ type: "webhook", event, created_at: FieldValue.serverTimestamp() });
    }
    return res.status(200).send("");
});

const stravaOwner = async (athleteId) => (await stravaConnections().where("athlete_id", "==", athleteId).limit(1).get()).docs[0];

// Webhooks are unsigned, so the event alone is not believed: a forced refresh that Strava refuses
// is what drops the connection (inside validStravaToken).
async function handleStravaDeauthorization(event) {
    const owner = await stravaOwner(event.owner_id);
    if (!shouldCheckStrava(owner?.data(), Date.now())) return;
    await owner.ref.update({ revocation_checked_at: FieldValue.serverTimestamp() });
    try {
        await validStravaToken(owner.id, { force: true });
    } catch (error) {
        if (error.code !== "permission-denied") throw error;
    }
}

// ponytail: a failed event is logged and dropped, not retried; the next refresh of the token finds
// the connection revoked. Turn on `retry` here if dropped events show up in the logs.
export const onStravaEventCreated = onDocumentCreated(
    { document: "strava_events/{eventId}", region: REGION, secrets: [STRAVA_CLIENT_SECRET] },
    async (event) => {
        const data = event.data?.data();
        if (!data) return;
        try {
            if (data.type === "webhook" && isDeauthorization(data.event)) await handleStravaDeauthorization(data.event);
        } catch (error) {
            console.error(`Strava ${data.type} event failed: ${error.message}`);
        }
        await event.data.ref.delete();
    }
);

// ---------------------------------------------------------------------------
// AI coach
// ---------------------------------------------------------------------------
// A read-only chat about the caller's own data: docs/specs/ai-coach.md and coach.js. Gated on
// consent, premium (skipped on the dev project, as dev builds are premium), a day chat's day and a
// daily quota, in that order, so a refusal never costs a message. Replies stream when the app asks
// for it.

import {
    validateCoachRequest, hasCoachConsent, isCoachPremium, consumeCoachQuota, firestoreSource, coachEnvironment,
    historyForModel, appendChatMessages, chatTitle, defineCoachTools, runCoach, coachRuntime,
    replyWithRetry, isModelBusy, withTimeout, chatDay, withoutLastExchange,
} from "./coach.js";
import { coachBlocks, defineShowBlockTool, blockChunk, storedBlock, fitStoredBlocks } from "./coach-blocks.js";

const coachAI = genkit({ plugins: [vertexAI({ location: COACH_MODEL_LOCATION })] });
// A small thinking budget: choosing which tools to call and reconciling their figures is where a
// coach goes wrong, and 1k thinking tokens buys that for about a second.
// gemini-3.5-flash, not the food callables' 3.8: on 20 Oct 2026 3.8 Flash at the eu endpoint was
// refused or timed out on about half of all calls and took ~12 s for a sentence, while 3.5 Flash
// answered 12/12 in ~1 s and passed the coach eval (16/16, blocks 4/4). Supported until May 2027
// or later. The last try goes to 3.8 Flash, also in the EU, so a reply never leaves the EU.
const COACH_MODEL = vertexAI.model("gemini-3.5-flash", { thinkingConfig: { thinkingBudget: 1024 } });
const COACH_FALLBACK_MODEL = vertexAI.model(GEMINI_MODEL, { thinkingConfig: { thinkingBudget: 1024 } });
const COACH_CONFIG = { temperature: 0.3, maxOutputTokens: 4096 };
const coachTools = defineCoachTools(coachAI);
const coachBlockTool = defineShowBlockTool(coachAI);
coachRuntime.reply ??= (args) => runCoach({ ai: coachAI, model: COACH_MODEL, tools: coachTools, blockTool: coachBlockTool, config: COACH_CONFIG, ...args });

export const coachChat = onCall(COACH_CALLABLE_OPTIONS, async (request, response) => {
    const uid = requireAuth(request);
    const { chatId, message, context, ui, regenerate } = validateCoachRequest(request.data);
    const db = getFirestore();
    const source = firestoreSource(db, uid);

    if (!hasCoachConsent(await source.privateSettings())) {
        throw new HttpsError("failed-precondition", "The coach needs the user's consent", { reason: "consent" });
    }
    if (!await isSubscriber(uid)) throw new HttpsError("permission-denied", "The coach is a premium feature", { reason: "premium" });

    const env = await coachEnvironment(source);
    // A day chat (chatId YYYY-MM-DD) is made on its first message; any other id must exist, and none
    // starts a new chat (older builds).
    const day = chatDay(chatId, env.today);
    const chats = db.collection("users").doc(uid).collection("coach_chats");
    const chatRef = chatId ? chats.doc(chatId) : chats.doc();
    const existing = chatId ? await chatRef.get() : null;
    if (existing && !existing.exists && !day) throw new HttpsError("not-found", "No such chat");
    // Regenerating drops the last question and answer, here and again when saving.
    const turns = (messages) => (regenerate ? withoutLastExchange(messages, message) : messages);
    const past = historyForModel(turns(existing?.data()?.messages));

    const remainingToday = await consumeCoachQuota(db, uid, { day: env.today, nowMs: env.now.getTime() });

    const messageId = randomUUID();
    // Generative UI (coach-blocks.js): only for an app that renders the catalog. Each block streams
    // as its own chunk as soon as it is built.
    // An empty chunk every 10 s while the coach works: the app gives up on a stream that stays
    // silent for about 30 s and asks again without streaming, which costs a second message and
    // loses the live blocks. An empty text chunk is a no-op for every client.
    // A status chunk names each tool as it starts, for the app's "reading your workouts" line; it is
    // text-keyed too, so older apps ignore it, and it carries no answer, so a retry after one is fine.
    // `stop` aborts when the app goes away (it stopped the reply): the model call ends and nothing is saved.
    const stop = response?.signal ?? null;
    const heartbeat = request.acceptsStreaming ? setInterval(() => response.sendChunk({ text: "" }), 10_000) : null;
    let streamed = false;
    let blocks = null;
    let attempts = 0;
    let modelName = null;
    const text = await replyWithRetry({
        models: [COACH_MODEL, COACH_MODEL, COACH_FALLBACK_MODEL],
        hasStreamed: () => streamed,
        attempt: (model) => withTimeout((abortSignal) => {
            attempts += 1;
            modelName = model === COACH_FALLBACK_MODEL ? "fallback" : "primary";
            // A fresh collector per try: a failed try streamed nothing, so it kept nothing.
            blocks = ui ? coachBlocks({ messageId, onBlock: request.acceptsStreaming ? (block) => { streamed = true; response.sendChunk(blockChunk(block)); } : null }) : null;
            return coachRuntime.reply({
                model,
                source,
                env,
                history: past.messages,
                shown: past.shown,
                message,
                context,
                blocks,
                onChunk: request.acceptsStreaming ? (delta) => { streamed = true; response.sendChunk({ text: delta }); } : null,
                onTool: request.acceptsStreaming ? (tool) => response.sendChunk({ text: "", status: { tool } }) : null,
                abortSignal,
            });
        }, model === COACH_FALLBACK_MODEL ? 40_000 : 30_000, stop),
    }).finally(() => clearInterval(heartbeat)).catch((error) => {
        if (stop?.aborted) return "";
        if (isModelBusy(error)) throw new HttpsError("unavailable", "The coach is busy; try again in a moment", { reason: "busy" });
        throw error;
    });
    const stopped = Boolean(stop?.aborted);
    // One summary line per reply, with no user data: was the app asking for blocks, how many tries
    // and which model it took, how many blocks were shown, and whether the app stopped it.
    console.log(JSON.stringify({ event: "coach_reply", ui: Boolean(ui), uiSent: typeof request.data?.ui, streaming: Boolean(request.acceptsStreaming), attempts, model: modelName, blocks: blocks?.list.length ?? 0, stopped, regenerate }));
    // Nobody is listening; the message stays counted (ponytail: refund it if that ever matters).
    if (stopped) throw new HttpsError("cancelled", "The app stopped the reply");
    if (!text) throw new HttpsError("internal", "The coach had no answer");

    const now = Timestamp.now();
    const reply = {
        id: messageId, role: "assistant", text, created_at: now,
        ...(blocks?.list.length ? { blocks: blocks.list.map(storedBlock) } : {}),
    };
    // Appended in a transaction: two replies landing together must not drop each other's turns.
    await db.runTransaction(async (tx) => {
        const current = (await tx.get(chatRef)).data();
        const chatDayKey = current?.day ?? day;
        tx.set(chatRef, {
            id: chatRef.id,
            ...(chatDayKey ? { day: chatDayKey } : {}),
            title: current?.title ?? chatTitle(message),
            created_at: current?.created_at ?? now,
            updated_at: now,
            context_kind: current?.context_kind ?? context?.kind ?? null,
            messages: fitStoredBlocks(appendChatMessages(turns(current?.messages), [{ id: randomUUID(), role: "user", text: message, created_at: now }, reply])),
        });
    });
    // The blocks ride in the result too, so an app that asked without streaming can draw them at once.
    return { chatId: chatRef.id, messageId: reply.id, text, remainingToday, ...(reply.blocks ? { blocks: reply.blocks } : {}) };
});


// Guest accounts nobody has used for a year
// ---------------------------------------------------------------------------

import { isUnusedGuest } from "./lib.js";

// Everyone who doesn't sign in gets an anonymous account, which only their own device can open. Once a day,
// those unused for a year (isUnusedGuest in lib.js) are deleted for good. Deleting users/{uid} starts
// onUserDeleted, which removes the rest; then the Auth account goes. The first failure ends the run, so a
// missing permission can't leave many accounts half deleted, and the next day's run tries that one again.
export const GUESTS_DELETED_PER_RUN = 200;
export const deleteUnusedGuests = onSchedule(
    { schedule: "every day 03:00", timeZone: "Etc/UTC", region: REGION, timeoutSeconds: 540 },
    async () => {
        const auth = getAuth();
        const unused = [];
        let pageToken;
        do {
            const page = await auth.listUsers(1000, pageToken);
            unused.push(...page.users.filter((account) => isUnusedGuest(account, Date.now())).map((account) => account.uid));
            pageToken = page.pageToken;
        } while (pageToken && unused.length < GUESTS_DELETED_PER_RUN);

        let deleted = 0;
        for (const uid of unused.slice(0, GUESTS_DELETED_PER_RUN)) {
            // Asked again just before: they may have come back, or made an account, since the list was read.
            if (!isUnusedGuest(await auth.getUser(uid), Date.now())) continue;
            const userRef = getFirestore().collection("users").doc(uid);
            // onUserDeleted runs only when a document goes, and a profile that never saved can have logs under it.
            if (!(await userRef.get()).exists) await userRef.set({});
            await userRef.delete();
            await auth.deleteUser(uid);
            deleted += 1;
        }
        console.log(`Unused guests: deleted ${deleted}.`);
    }
);
