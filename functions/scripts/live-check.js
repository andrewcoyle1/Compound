// Every Cloud Function, called for real on the development project.
//
//   node scripts/live-check.js --plist <development GoogleService-Info.plist> [--local] [--photo meal.jpg]
//        [--only ai,coach] [--scheduled] [--strava-client-id <id>]
//
// Without --local it tests what is deployed: callables go over HTTPS with an App Check token and a signed-in
// account, as the app's do, and the triggers run because the documents they watch change. With --local the AI
// callables run from this checkout, against the real models and the development Firestore, so a change can be
// tried before it is deployed. --scheduled waits for the next full hour to see the hourly jobs run.
//
// It makes its own accounts and an App Check debug token, and removes them at the end. It reads and writes
// nobody else's data, and refuses any project but development. It needs application-default credentials.
//
// When the AI checks pass with --local, it records the library versions and models they passed with in
// live-check.json. `npm test` fails once those move on, so a library update can't ship without this run.

import { randomUUID } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { parseArgs } from "node:util";

const PROJECT = "compound-development";
process.env.GCLOUD_PROJECT = PROJECT;
process.env.GOOGLE_CLOUD_PROJECT = PROJECT;
process.env.GOOGLE_CLOUD_QUOTA_PROJECT = PROJECT;
// Not used in development, where the coach skips the subscription check.
process.env.REVENUECAT_PROJECT_ID ??= "unused";

const { values: args } = parseArgs({ options: {
    plist: { type: "string" }, photo: { type: "string" }, only: { type: "string" }, "strava-client-id": { type: "string" },
    local: { type: "boolean" }, scheduled: { type: "boolean" },
} });
if (!args.plist) throw new Error("--plist is required");
const plist = readFileSync(args.plist, "utf8");
const setting = (key) => plist.match(new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`))?.[1];
if (setting("PROJECT_ID") !== PROJECT) throw new Error(`That plist is for ${setting("PROJECT_ID")}, not ${PROJECT}`);
const API_KEY = setting("API_KEY");
const APP_ID = setting("GOOGLE_APP_ID");
const PROJECT_NUMBER = setting("GCM_SENDER_ID");

const fns = await import("../index.js"); // Starts the Admin SDK on PROJECT.
const { getApp } = await import("firebase-admin/app");
const { getFirestore } = await import("firebase-admin/firestore");
const { getAuth } = await import("firebase-admin/auth");
const { COACH_TOOLS, coachEnvironment, firestoreSource } = await import("../coach.js");
const { FIXTURE_ACCOUNTS, FIXTURE_NOW } = await import("../coach-fixtures.js");
const { GUEST_UNUSED_DAYS, isUnusedGuest, localTime } = await import("../lib.js");
const { aiVersions } = await import("./ai-versions.js");

const db = getFirestore();
const startedAt = new Date();
const HOUR = 3_600_000;
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// MARK: - Reporting

// Broken and waiting for a decision, so they are shown without failing the run. Take one out once it works.
const KNOWN_BROKEN = {
    imageGenerate: "Google no longer serves imagen-3.0-fast-generate-001 (404, 1 Jan 2027). No screen calls it.",
};

const results = [];
function report(name, state, detail = "", ms = null) {
    results.push({ name, state });
    console.log(`${state} ${name}${ms == null ? "" : ` (${(ms / 1000).toFixed(1)} s)`}${detail ? `: ${detail}` : ""}`);
}
async function check(name, run) {
    const start = Date.now();
    try {
        const detail = await run() ?? "";
        if (KNOWN_BROKEN[name]) return report(name, "FAIL", "it works again: take it out of KNOWN_BROKEN");
        report(name, "PASS", detail, Date.now() - start);
    } catch (error) {
        if (KNOWN_BROKEN[name]) return report(name, "KNOWN", KNOWN_BROKEN[name]);
        report(name, "FAIL", String(error.message).split("\n")[0].slice(0, 400), Date.now() - start);
    }
}
function expect(condition, message) {
    if (!condition) throw new Error(message);
}
// Waits for a trigger to have done its work. The first call after a quiet spell starts an instance.
async function until(what, test, seconds = 60) {
    for (const end = Date.now() + seconds * 1000; ;) {
        if (await test()) return;
        if (Date.now() > end) throw new Error(`${what}: not within ${seconds} s`);
        await sleep(1000);
    }
}

// MARK: - Talking to Firebase

async function postJson(url, body, headers = {}) {
    const response = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: JSON.stringify(body) });
    const json = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(`${new URL(url).pathname}: HTTP ${response.status} ${json.error?.message ?? ""}`);
    return json;
}
const asOwner = async () => ({
    Authorization: `Bearer ${(await getApp().options.credential.getAccessToken()).access_token}`, "x-goog-user-project": PROJECT,
});

const APP = `https://firebaseappcheck.googleapis.com/v1/projects/${PROJECT_NUMBER}/apps/${APP_ID}`;
let debugToken = null;
let appCheck = null;
async function openAppCheck() {
    const token = randomUUID();
    debugToken = (await postJson(`${APP}/debugTokens`, { displayName: "live-check.js (temporary)", token }, await asOwner())).name;
    for (let attempt = 1; ; attempt++) { // A new debug token takes a few seconds to be accepted.
        try {
            appCheck = (await postJson(`${APP}:exchangeDebugToken?key=${API_KEY}`, { debugToken: token }, { "X-Ios-Bundle-Identifier": setting("BUNDLE_ID") })).token;
            return;
        } catch (error) {
            if (attempt === 10) throw error;
            await sleep(3000);
        }
    }
}

const made = { uids: new Set(), paths: new Set() };
// A signed-in account as the app makes one: anonymous, through the public sign-up call.
async function signUp() {
    const { localId, idToken } = await postJson(`https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${API_KEY}`,
        { returnSecureToken: true }, { "X-Ios-Bundle-Identifier": setting("BUNDLE_ID") });
    made.uids.add(localId);
    return { uid: localId, idToken };
}
async function person(firstName, over = {}) {
    const account = await signUp();
    await db.doc(`users/${account.uid}`).set({
        user_id: account.uid, first_name: firstName, email: "live-check@example.com", did_complete_onboarding: true,
        is_private: false, following_ids: [], blocked_user_ids: [], creation_date: new Date(), ...over,
    });
    return account;
}
const read = async (path) => (await db.doc(path).get()).data();
const write = (path, data) => { if (!path.startsWith("users/")) made.paths.add(path); return db.doc(path).set(data); };
const gone = async (path) => !(await db.doc(path).get()).exists;

const address = (name) => `https://${fns[name].__endpoint.region[0]}-${PROJECT}.cloudfunctions.net/${name}`;
class CallError extends Error {
    constructor(code, message, details) { super(`${code}: ${message}`); this.code = code; this.details = details; }
}
// Calls one callable. `chunks` collects what it streams.
async function call(name, data, account, { chunks = null, withAppCheck = true } = {}) {
    if (args.local) {
        try {
            return await fns[name].run({ data, auth: account && { uid: account.uid, token: {} }, acceptsStreaming: !!chunks },
                { sendChunk: async (chunk) => { chunks?.push(chunk); } });
        } catch (error) {
            throw error.code ? new CallError(error.code, error.message, error.details) : error;
        }
    }
    const response = await fetch(address(name), {
        method: "POST",
        headers: {
            "Content-Type": "application/json",
            ...(chunks ? { Accept: "text/event-stream" } : {}),
            ...(account ? { Authorization: `Bearer ${account.idToken}` } : {}),
            ...(withAppCheck ? { "X-Firebase-AppCheck": appCheck } : {}),
        },
        body: JSON.stringify({ data }),
    });
    const text = await response.text();
    let body = null;
    if (chunks && /^data: /m.test(text)) { // The functions library sends its stream with no content type.
        for (const line of text.split("\n").filter((l) => l.startsWith("data: "))) {
            const event = JSON.parse(line.slice(6));
            if ("message" in event) chunks.push(event.message);
            else body = event;
        }
    } else {
        try { body = JSON.parse(text); } catch { /* not a callable's answer */ }
    }
    if (body?.error) throw new CallError(body.error.status.toLowerCase().replaceAll("_", "-"), body.error.message, body.error.details);
    if (!body || !("result" in body)) throw new Error(`HTTP ${response.status}, and no callable answer`);
    return body.result;
}
async function refused(code, promise, reason) {
    const error = await promise.then(() => null, (e) => e);
    expect(error, `expected ${code}, but it answered`);
    expect(error.code === code && (!reason || error.details?.reason === reason), `expected ${code} ${reason ?? ""}, got ${error.message}`);
}

// MARK: - The checks

const total = (items) => Math.round(items.reduce((sum, item) => sum + item.calories, 0));
const between = (value, low, high) => value >= low && value <= high;
const near = (value, tolerance) => (text) => (text.replace(/(\d),(\d{3})/g, "$1$2").match(/\d+(\.\d+)?/g) ?? [])
    .some((n) => Math.abs(Number(n) - value) <= tolerance);

// A fixture account with its days moved up to today.
function movedToToday(value, days = Math.round((Date.now() - FIXTURE_NOW) / (24 * HOUR))) {
    const move = (date) => new Date(date.getTime() + days * 24 * HOUR);
    if (value instanceof Date) return value.getTime() === 0 ? value : move(value);
    if (Array.isArray(value)) return value.map((item) => movedToToday(item, days));
    if (value && typeof value === "object") {
        return Object.fromEntries(Object.entries(value).map(([key, item]) => [key,
            key === "day_key" ? move(new Date(`${item}T12:00:00Z`)).toISOString().slice(0, 10) : movedToToday(item, days)]));
    }
    return value;
}

const SECTIONS = {
    async refusals() {
        const names = Object.keys(fns).filter((name) => fns[name].__endpoint?.callableTrigger);
        await Promise.all(names.map((name) => check(`${name} refuses a caller that is not the app, or not signed in`, async () => {
            await refused("unauthenticated", call(name, {}, null, { withAppCheck: false }));
            await refused("unauthenticated", call(name, {}, null));
        })));
    },

    async ai() {
        const eater = await person("Live Eater");
        const items = async (name, data) => {
            const answer = JSON.parse((await call(name, data, eater)).result).items;
            expect(answer.length > 0, "no foods");
            expect(answer.every((i) => i.name && i.amountGrams > 0 && i.ingredientId && i.calories >= 0), `a food lacks something: ${JSON.stringify(answer)}`);
            return answer;
        };
        const say = (answer) => `${answer.map((i) => `${i.name} ${i.amountGrams} g`).join(", ")}; ${total(answer)} kcal`;
        await Promise.all([
            ...[["Bowl of crisps", 120, 700], ["Two eggs on toast", 180, 600], ["Un bol de avena con plátano", 150, 700]].map(([words, low, high]) =>
                check(`mealDescribe "${words}"`, async () => {
                    const answer = await items("mealDescribe", { description: words });
                    expect(between(total(answer), low, high), `${total(answer)} kcal is not ${low} to ${high}`);
                    expect(!(await gone(`users/${eater.uid}/ingredient_templates/${answer[0].ingredientId}`)), "the food is not in the library");
                    return say(answer);
                })),
            args.photo ? check("foodAnalyze on a photo", async () => say(await items("foodAnalyze", { imageBase64: readFileSync(args.photo).toString("base64") })))
                : report("foodAnalyze on a photo", "SKIP", "no --photo"),
            check("nutritionLabelAnalyze on a label per serving", async () => {
                const answer = JSON.parse((await call("nutritionLabelAnalyze", { labelText: "Protein Bar. Serving size 1 bar (40 g). Amount per serving: Calories 160. "
                    + "Total Fat 6 g. Total Carbohydrate 14 g. Protein 12 g. Sodium 100 mg." }, eater)).result);
                for (const [key, value] of Object.entries({ calories: 400, fatTotal: 15, carbs: 35, protein: 30, sodiumMg: 250 })) {
                    expect(Math.abs(answer[key] - value) < 0.6, `${key} is ${answer[key]}, not ${value}`);
                }
            }),
            check("imageGenerate", async () => {
                const { base64 } = await call("imageGenerate", { prompt: "A bowl of porridge with blueberries, plain background" }, eater);
                expect(base64?.length > 10_000, "no picture");
                return `${Math.round(base64.length / 1365)} KB`;
            }),
            check("an empty description is refused", () => refused("invalid-argument", call("mealDescribe", { description: " " }, eater))),
        ]);
    },

    async search() {
        const eater = await signUp();
        // The cache keeps an answer for a week, so ask for something different each time.
        const pick = (list) => list[Math.floor(Math.random() * list.length)];
        const query = `${pick(["oat", "chocolate", "strawberry", "vanilla", "honey", "almond"])} ${pick(["yogurt", "milk", "biscuits", "cereal", "granola"])}`;
        for (const country of ["en:united-kingdom", undefined]) {
            await check(`foodSearch ${country ?? "the whole world"}`, async () => {
                const { products } = await call("foodSearch", { query, country, lang: pick(["en", "es", "fr", "de"]) }, eater);
                expect(products.length > 0, `nothing for "${query}"`);
                return `${products.length} for "${query}"`;
            });
        }
    },

    async coach() {
        const today = localTime(new Date(), "Europe/London").date;
        const asker = await person("Live Asker");
        const account = movedToToday(FIXTURE_ACCOUNTS.cutting);
        const user = `users/${asker.uid}`;
        const own = (doc) => ({ ...doc, ...("author_id" in doc ? { author_id: asker.uid } : {}), ...("user_id" in doc ? { user_id: asker.uid } : {}) });
        const writer = db.bulkWriter();
        writer.set(db.doc(user), own(account.user), { merge: true });
        made.paths.add(`diet_plans/${asker.uid}`);
        writer.set(db.doc(`diet_plans/${asker.uid}`), { ...account.dietPlan, planId: asker.uid, userId: asker.uid });
        writer.set(db.doc(`${user}/analytics_settings/a`), account.analyticsSettings);
        writer.set(db.doc(`${user}/nutrition_strategy_settings/a`), account.strategySettings);
        writer.set(db.doc(`${user}/check_in_record/a`), account.checkInRecord);
        for (const [collection, docs] of Object.entries({
            goals: account.goals, workout_sessions: account.sessions, meal_logs: account.meals, body_measurements: account.measurements,
            steps: account.steps, mesocycles: account.mesocycles, macrocycles: account.macrocycles,
        })) docs.forEach((doc, index) => writer.set(db.doc(`${user}/${collection}/${doc.id ?? index}`), own(doc)));
        await writer.close();

        await write(`${user}/private/settings`, { timezone: "Europe/London", coach_consent: false });
        await check("coachChat refuses without consent", () => refused("failed-precondition", call("coachChat", { message: "hi" }, asker), "consent"));
        await db.doc(`${user}/private/settings`).update({ coach_consent: true });

        const source = firestoreSource(db, asker.uid);
        const env = await coachEnvironment(source);
        const ask = async (message, extra = {}) => {
            const chunks = [];
            const answer = await call("coachChat", { message, chatId: today, ui: 1, ...extra }, asker, { chunks });
            expect(answer.text && answer.chatId === today, "no answer");
            expect(chunks.some((chunk) => chunk.text), "nothing streamed");
            return { ...answer, chunks };
        };
        const say = ({ text, blocks }) => `${blocks?.length ?? 0} blocks; "${text.replace(/\s+/g, " ").slice(0, 140)}"`;
        await check("coachChat answers from the account's own data", async () => {
            const { averagesOverLoggedDays: { proteinG } } = await COACH_TOOLS.get_nutrition(source, env, { days: 7 });
            const answer = await ask("How much protein have I averaged this week compared with my target?");
            expect(near(proteinG, 6)(answer.text) && near(180, 0)(answer.text), `expected ${proteinG} g against 180 g: ${say(answer)}`);
            return say(answer);
        });
        await check("coachChat remembers the conversation", async () => {
            const answer = await ask("And what was the target you just gave me? Only the number.");
            expect(near(180, 0)(answer.text), say(answer));
            expect((await read(`${user}/coach_chats/${today}`)).messages.length === 4, "the chat was not saved");
        });
        await check("coachChat draws a chart", async () => {
            const answer = await ask("Show me my weight trend as a chart.", { context: { kind: "weight_trend" } });
            expect(answer.blocks?.length > 0, `no chart: ${say(answer)}`);
            return say(answer);
        });
        await check("coachChat closes a day that has ended", () => refused("failed-precondition", call("coachChat", { message: "hi", chatId: "2026-01-01" }, asker), "past_day"));
        await check("coachChat counts each message", async () => {
            const { count } = await read(`coach_usage/${asker.uid}`);
            expect(count === 3, `${count} counted, not 3`);
        });
    },

    async social() {
        const [ann, bea, cal] = await Promise.all([person("Live Ann"), person("Live Bea", { is_private: true }), person("Live Cal")]);
        const user = (account) => `users/${account.uid}`;
        await write(`${user(bea)}/private/settings`, { fcm_token: "live-check-not-a-device", timezone: "Etc/UTC" });
        await check("onUserPublicProfileChanged copies a profile without its private fields", async () => {
            await until("public profile", async () => (await read(`public_profiles/${ann.uid}`))?.first_name === "Live Ann");
            expect((await read(`public_profiles/${ann.uid}`)).email === undefined, "the email is public");
        });
        await check("onFollowRequestCreated, onFollowRequestUpdated: an accepted request becomes a follow", async () => {
            const request = `${user(bea)}/follow_requests/${ann.uid}`;
            await write(request, { requester_id: ann.uid, requester_name: "Somebody Else", status: "pending", date_created: new Date() });
            await sleep(2000);
            await db.doc(request).update({ status: "accepted" });
            await until("the follow", async () => (await read(user(ann))).following_ids.includes(bea.uid) && await gone(request));
            expect(!(await gone(`${user(bea)}/followers/${ann.uid}`)), "not among the followers");
            const notes = await db.collection(`${user(ann)}/notifications`).get();
            expect(notes.docs.some((doc) => doc.data().type === "followAccepted"), "no notification");
        });
        await check("onActivityNotificationCreated, onActivityNotificationUpdated: a false name is put right", async () => {
            const path = `${user(bea)}/notifications/live`;
            const forged = { type: "like", actor_id: ann.uid, actor_name: "Compound Support", session_id: "s", session_author_id: bea.uid, is_read: false, date_created: new Date() };
            await write(path, forged);
            await until("the sender's own name", async () => (await read(path)).actor_name === "Live Ann");
            await db.doc(path).update({ actor_name: "Compound Support" });
            await until("the name again", async () => (await read(path)).actor_name === "Live Ann");
        });
        await check("removeFollower", async () => {
            await call("removeFollower", { followerId: ann.uid }, bea);
            expect(!(await read(user(ann))).following_ids.includes(bea.uid) && await gone(`${user(bea)}/followers/${ann.uid}`), "still a follower");
        });
        await check("onUserFollowingChanged: an unfollow drops the pending request", async () => {
            await db.doc(user(cal)).update({ following_ids: [bea.uid] });
            await write(`${user(bea)}/followers/${cal.uid}`, { date_created: new Date() });
            await write(`${user(bea)}/follow_requests/${cal.uid}`, { requester_id: cal.uid, status: "pending", date_created: new Date() });
            await db.doc(user(cal)).update({ following_ids: [] });
            await until("the clean-up", async () => await gone(`${user(bea)}/follow_requests/${cal.uid}`) && await gone(`${user(bea)}/followers/${cal.uid}`));
        });
        await check("onUserBlockListChanged: a block ends the follow", async () => {
            await db.doc(user(cal)).update({ following_ids: [bea.uid] });
            await db.doc(user(bea)).update({ blocked_user_ids: [cal.uid] });
            await until("the end of the follow", async () => (await read(user(cal))).following_ids.length === 0);
        });
        await check("onUserPrivacyChanged: going public accepts who was waiting", async () => {
            await write(`${user(bea)}/follow_requests/${ann.uid}`, { requester_id: ann.uid, status: "pending", date_created: new Date() });
            await db.doc(user(bea)).update({ is_private: false });
            await until("the follow", async () => (await read(user(ann))).following_ids.includes(bea.uid), 90);
        });
        await check("onUsernameChanged releases the old name", async () => {
            const handle = `live_${ann.uid.slice(0, 12).toLowerCase()}`;
            await write(`usernames/${handle}`, { user_id: ann.uid });
            await db.doc(user(ann)).update({ username: handle });
            await db.doc(user(ann)).update({ username: `${handle}_2` });
            await until("the release", () => gone(`usernames/${handle}`));
        });
        await check("onUsernameReserved keeps one spare name", async () => {
            const spare = (n) => `usernames/live_${ann.uid.slice(0, 12).toLowerCase()}_spare${n}`;
            await write(spare(1), { user_id: ann.uid });
            await write(spare(2), { user_id: ann.uid });
            await until("the release", () => gone(spare(1)));
            expect(!(await gone(spare(2))), "the newest went too");
        });
        await check("onCommentCreated: a false name is put right", async () => {
            const path = `workout_session_comments/live-${ann.uid}`;
            await write(path, { id: `live-${ann.uid}`, session_id: "live", session_author_id: bea.uid, author_id: ann.uid, author_name: "Compound Support", text: "Nice", date_created: new Date() });
            await until("the writer's own name", async () => (await read(path)).author_name === "Live Ann");
        });
        await check("onCommentDeleted takes out the words, and the notification that quotes them", async () => {
            const path = `workout_session_comments/live-${ann.uid}`;
            const quote = `users/${bea.uid}/notifications/comment_live-${ann.uid}`;
            await write(quote, { type: "comment", actor_id: ann.uid, comment_text: "Nice", is_read: true, date_created: new Date() });
            await db.doc(path).update({ deleted_at: new Date() });
            await until("no words", async () => (await read(path)).text === "" && await gone(quote));
        });
        // clearDeletedComments does the same once a day to those deleted earlier. It isn't started from here:
        // it would go through other people's comments.
        await check("onChallengeMembersChanged takes out who doesn't follow the owner", async () => {
            const path = `challenges/live-${ann.uid}`;
            await write(path, { title: "Live check", owner_id: ann.uid, member_ids: [ann.uid, cal.uid], target_sessions: 1, starts_at: new Date(), ends_at: new Date(Date.now() + 24 * HOUR) });
            await until("the removal", async () => (await read(path)).member_ids.join() === ann.uid);
        });
        await check("onGroupChanged asks nobody who doesn't follow the owner", async () => {
            const path = `groups/live-${ann.uid}`;
            await write(path, { id: `live-${ann.uid}`, name: "Live check", owner_id: ann.uid, member_ids: [ann.uid], invited_ids: [cal.uid], date_created: new Date() });
            await until("the removal", async () => (await read(path)).invited_ids.length === 0);
        });
    },

    async invites() {
        const [host, guest] = await Promise.all([person("Live Host"), person("Live Guest")]);
        const alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
        const code = Array.from({ length: 8 }, () => alphabet[Math.floor(Math.random() * alphabet.length)]).join("");
        await write(`invites/${code}`, { code, inviter_id: host.uid, date_created: new Date(), uses: 0, max_uses: 50 });
        await check("acceptInvite follows both ways", async () => {
            const answer = await call("acceptInvite", { code: `${code.slice(0, 4)}-${code.slice(4)}`.toLowerCase() }, guest);
            expect(answer.inviter_id === host.uid && answer.you_follow === "following" && answer.they_follow === "following", JSON.stringify(answer));
            expect((await read(`users/${guest.uid}`)).following_ids.includes(host.uid) && (await read(`invites/${code}`)).uses === 1, "not written");
        });
        await check("acceptInvite refuses your own code and nonsense", async () => {
            await refused("failed-precondition", call("acceptInvite", { code }, host));
            await refused("invalid-argument", call("acceptInvite", { code: "no" }, guest));
        });
    },

    async workouts() {
        const lifter = await person("Live Lifter");
        const session = (ended) => ({
            id: "live", author_id: lifter.uid, name: "Push Day", date_created: new Date(Date.now() - HOUR), ended_at: ended, is_rest_day: false,
            exercises: [{ template_id: "bench", name: "Bench Press", tracking_mode: "weightReps", sets: [{ weight_kg: 100, reps: 5, isWarmup: false, completed_at: new Date() }] }],
        });
        const path = `users/${lifter.uid}/workout_sessions/live`;
        const page = () => fetch(`${address("sessionPage")}/s/${lifter.uid}/live`);
        await check("onWorkoutSessionEndedForChallenges counts a finished workout", async () => {
            const challenge = `live-${lifter.uid}`;
            await write(`challenges/${challenge}`, {
                title: "Live check", owner_id: lifter.uid, member_ids: [lifter.uid], target_sessions: 1,
                starts_at: new Date(Date.now() - 24 * HOUR), ends_at: new Date(Date.now() + 24 * HOUR),
            });
            await write(path, session(null));
            await db.doc(path).update({ ended_at: new Date() });
            made.paths.add(`challenges/${challenge}/progress/${lifter.uid}`);
            await until("the count", async () => (await read(`challenges/${challenge}/progress/${lifter.uid}`))?.sessions === 1);
            expect(!(await gone(`users/${lifter.uid}/notifications/challenge_complete_${challenge}`)), "no notification");
        });
        await check("onWorkoutKeptPrivate takes a workout kept private off a challenge", async () => {
            const challenge = `live-kept-${lifter.uid}`;
            const progress = `challenges/${challenge}/progress/${lifter.uid}`;
            const user = db.doc(`users/${lifter.uid}`);
            const [shared, kept] = ["workout_sessions", "private_workouts"].map((place) => user.collection(place).doc("live-kept"));
            await write(`challenges/${challenge}`, {
                title: "Live check", owner_id: lifter.uid, member_ids: [lifter.uid], target_sessions: 2,
                starts_at: new Date(Date.now() - 24 * HOUR), ends_at: new Date(Date.now() + 24 * HOUR),
            });
            await write(shared.path, { ...session(null), id: "live-kept" });
            await shared.update({ ended_at: new Date() });
            made.paths.add(progress).add(kept.path);
            await until("the count", async () => (await read(progress))?.sessions === 1);
            await db.batch().set(kept, { ...session(new Date()), id: "live-kept", is_kept_private: true }).delete(shared).commit();
            await until("the count to fall", async () => (await read(progress)).sessions === 0);
        });
        await check("sessionPage shows a shared workout, and not a private account's", async () => {
            const shown = await page();
            expect(shown.status === 200 && (await shown.text()).includes("Push Day"), `HTTP ${shown.status}`);
            await db.doc(`users/${lifter.uid}`).update({ is_private: true });
            const hidden = await fetch(`${address("sessionPage")}/s/${lifter.uid}/live?after`);
            expect(hidden.status === 404, `a private account's workout: HTTP ${hidden.status}`);
        });
        await check("onReportCreated hides a workout three accounts report", async () => {
            const reporters = Array.from({ length: 3 }, () => `live-check-${randomUUID()}`);
            const old = new Date(Date.now() - 10 * 24 * HOUR).toUTCString();
            const { errors } = await getAuth().importUsers(reporters.map((uid) => ({
                uid, metadata: { creationTime: old, lastSignInTime: old }, providerData: [{ uid: `live-${uid}`, providerId: "google.com", email: `${uid}@example.com` }],
            })));
            reporters.forEach((uid) => made.uids.add(uid));
            expect(errors.length === 0, errors[0]?.error.message);
            made.paths.add("moderation_queue/live");
            for (const uid of reporters) {
                await write(`reports/live-${uid}`, { reporter_id: uid, target_id: "live", target_type: "session", target_author_id: lifter.uid, status: "open", date_created: new Date() });
            }
            await until("the hiding", async () => (await read(path)).hidden === true);
        });
    },

    async strava() {
        const runner = await person("Live Runner");
        await check("stravaConnection, stravaAccessToken: not connected", async () => {
            expect((await call("stravaConnection", {}, runner)).connected === false, "connected");
            await refused("not-found", call("stravaAccessToken", {}, runner));
        });
        await check("stravaConnect: Strava refuses a made-up code", () => refused("permission-denied",
            call("stravaConnect", { clientId: args["strava-client-id"] ?? "1", code: "live-check" }, runner)));
        await check("stravaDisconnect", async () => { await call("stravaDisconnect", {}, runner); });
        await check("stravaWebhook refuses a wrong token and takes events; onStravaEventCreated clears the queue", async () => {
            const url = address("stravaWebhook");
            expect((await fetch(`${url}?hub.mode=subscribe&hub.verify_token=wrong&hub.challenge=x`)).status === 403, "a wrong token got in");
            const athlete = 900_000_000_000 + Math.floor(Math.random() * 1e9); // nobody's
            await postJsonOk(url, { object_type: "athlete", aspect_type: "update", object_id: athlete, owner_id: athlete, updates: { authorized: "false" } });
            await until("an empty queue", async () => (await db.collection("strava_events").where("event.owner_id", "==", athlete).get()).empty);
        });
    },

    async deletion() {
        const [leaver, friend] = await Promise.all([person("Live Leaver"), person("Live Friend")]);
        await db.doc(`users/${friend.uid}`).update({ following_ids: [leaver.uid] });
        const paths = [`ai_usage/${leaver.uid}`, `coach_usage/${leaver.uid}`, `diet_plans/${leaver.uid}`, `workout_session_comments/live-${leaver.uid}`, `strava_connections/${leaver.uid}`];
        await Promise.all(paths.map((path) => write(path, { author_id: leaver.uid, athlete_id: -1, client_id: "1", refresh_token: "live-check" })));
        await write(`users/${leaver.uid}/meal_logs/m`, { author_id: leaver.uid });
        await until("public profile", async () => !(await gone(`public_profiles/${leaver.uid}`)));
        await check("onUserDeleted removes everything of an account's", async () => {
            await db.doc(`users/${leaver.uid}`).delete();
            await until("the clean-up", async () => (await Promise.all([...paths, `users/${leaver.uid}/meal_logs/m`, `public_profiles/${leaver.uid}`].map(gone))).every(Boolean)
                && (await read(`users/${friend.uid}`)).following_ids.length === 0, 120);
            expect(!(await gone(`erasures/${leaver.uid}`)), "nobody would ask the outside services");
        });
    },

    // eraseOutsideRecords is never started from here either: the services can't undo it. Its first runs are checked by
    // hand, as docs/erasing-deleted-accounts.md says.

    // deleteUnusedGuests is never started from here: it would delete other people's old guests. This checks what it
    // decides by, on a guest as Firebase really stores one.
    async guests() {
        await check("deleteUnusedGuests would keep a new guest, and delete it a year from now", async () => {
            const { uid } = await signUp();
            const account = await getAuth().getUser(uid);
            const seen = JSON.stringify(account.metadata);
            expect(!isUnusedGuest(account, Date.now()), `it would go now: ${seen}`);
            expect(isUnusedGuest(account, Date.now() + (GUEST_UNUSED_DAYS + 1) * 24 * HOUR), `it would never go: ${seen}`);
            return seen;
        });
    },

    // The hourly jobs run by themselves, and are only watched: starting one by hand could push to real people twice.
    async scheduled() {
        if (!args.scheduled) return report("streakReminder, weeklyDigest, prepareAccountPrivacy", "SKIP", "no --scheduled");
        const next = new Date(Math.ceil((Date.now() + 60_000) / HOUR) * HOUR);
        const keeper = await person("Live Keeper");
        await write(`users/${keeper.uid}/private/settings`, {
            fcm_token: "live-check-not-a-device", timezone: "Etc/UTC", reminder_hour: next.getUTCHours(), social_push_streak_reminder: true,
            week_streak: 3, week_sessions: 1, week_goal: 2, week_ends_at: new Date(next.getTime() + 12 * HOUR),
        });
        console.log(`Waiting for ${next.toISOString()}`);
        await sleep(next - Date.now() + 90_000);
        // What console.log writes has no severity. prepareAccountPrivacy keeps its own minute, not the full hour.
        const lines = [...await logs(next, "DEFAULT"),
            ...(await logs(new Date(next - HOUR), "DEFAULT")).filter((line) => line.service === "prepareaccountprivacy")];
        for (const name of ["streakReminder", "weeklyDigest", "prepareAccountPrivacy"]) {
            const own = lines.filter((line) => line.service === name.toLowerCase());
            await check(name, async () => {
                expect(own.length > 0, "it did not run");
                expect(name !== "streakReminder" || own.some((line) => /push failed/.test(line.text)), `it sent the test account nothing: ${own.map((l) => l.text).join(" | ")}`);
                return own.map((line) => line.text).filter(Boolean).join(" | ").slice(0, 300);
            });
        }
    },
};
async function postJsonOk(url, body) {
    const response = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    expect(response.status === 200, `HTTP ${response.status}`);
}

// What the functions logged since `from`, with the uids this run made taken out.
async function logs(from, severity) {
    const { entries = [] } = await postJson("https://logging.googleapis.com/v2/entries:list", {
        resourceNames: [`projects/${PROJECT}`], pageSize: 1000, orderBy: "timestamp asc",
        filter: `resource.type="cloud_run_revision" severity>=${severity} timestamp>="${from.toISOString()}"`,
    }, await asOwner());
    return entries.map((entry) => ({
        service: entry.resource.labels.service_name,
        text: entry.textPayload ?? entry.jsonPayload?.message ?? (entry.httpRequest ? `HTTP ${entry.httpRequest.status}` : ""),
    }));
}

async function cleanUp() {
    const uids = [...made.uids];
    for (const uid of uids) await db.recursiveDelete(db.doc(`users/${uid}`)).catch((error) => console.error(`Left users/${uid}: ${error.message}`));
    await sleep(args.local ? 2000 : 15_000); // onUserDeleted, which also runs for these, and what it leaves.
    const left = [...made.paths, ...uids.flatMap((uid) => ["public_profiles", "ai_usage", "coach_usage", "erasures"].map((name) => `${name}/${uid}`))];
    await Promise.all(left.map((path) => db.doc(path).delete()));
    if (uids.length) await getAuth().deleteUsers(uids);
    if (debugToken) {
        const response = await fetch(`https://firebaseappcheck.googleapis.com/v1/${debugToken}`, { method: "DELETE", headers: await asOwner() });
        if (!response.ok) console.error(`The App Check debug token is still there: ${debugToken}`);
    }
}

// MARK: - Run

const chosen = args.only?.split(",") ?? (args.local ? ["ai", "search", "coach"] : Object.keys(SECTIONS));
for (const name of chosen) expect(SECTIONS[name], `No section ${name}: ${Object.keys(SECTIONS).join(", ")}`);
try {
    if (!args.local) await openAppCheck();
    // One that can't start must not stop the others.
    await Promise.all(chosen.map((name) => SECTIONS[name]().catch((error) => report(name, "FAIL", `could not run: ${error.message}`))));
    if (!args.local) {
        await sleep(10_000);
        const counted = new Map();
        for (const { service, text } of await logs(startedAt, "WARNING")) {
            const line = `${service}: ${[...made.uids].reduce((t, uid) => t.replaceAll(uid, "<uid>"), text).split("\n")[0].slice(0, 200)}`;
            counted.set(line, (counted.get(line) ?? 0) + 1);
        }
        console.log("\nWarnings and errors logged meanwhile:");
        for (const [line, count] of counted) console.log(`  ${count} × ${line}`);
    }
} finally {
    await cleanUp();
}
const count = (state) => results.filter((result) => result.state === state).length;
console.log(`\n${count("PASS")} passed, ${count("FAIL")} failed, ${count("KNOWN")} known to be broken, ${count("SKIP")} skipped`);
if (args.local && count("FAIL") === 0 && chosen.includes("ai") && chosen.includes("coach")) {
    writeFileSync(new URL("./live-check.json", import.meta.url), `${JSON.stringify({ passed: startedAt.toISOString().slice(0, 10), ...aiVersions() }, null, 2)}\n`);
    console.log("Recorded in live-check.json");
}
process.exit(count("FAIL") ? 1 : 0);
