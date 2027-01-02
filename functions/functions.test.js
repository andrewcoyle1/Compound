// Trigger tests against the Firestore emulator: seed documents, run the wrapped function, read back.
// Needs FIRESTORE_EMULATOR_HOST, so `npm test` (pure tests) skips this file and `npm run test:triggers`
// starts the emulator for it. FCM and Storage are stubbed with recorders; nothing leaves the machine.
import { describe, test, before, after, beforeEach, mock } from "node:test";
import assert from "node:assert/strict";

const HOST = process.env.FIRESTORE_EMULATOR_HOST;
const PROJECT = "demo-dialedin";

describe("Cloud Functions on the Firestore emulator", { skip: !HOST && "needs FIRESTORE_EMULATOR_HOST (npm run test:triggers)" }, () => {
    let fft, fns, db;
    const sent = [];
    const dead = new Set(); // Tokens FCM answers are gone.
    const storage = { prefixes: [], files: [] };

    before(async () => {
        process.env.GCLOUD_PROJECT = PROJECT;
        fft = (await import("firebase-functions-test")).default({ projectId: PROJECT });
        fns = await import("./index.js");
        const firestore = await import("firebase-admin/firestore");
        db = firestore.getFirestore();

        const { Messaging } = await import("firebase-admin/messaging");
        Messaging.prototype.send = async (message) => {
            if (dead.has(message.token)) throw Object.assign(new Error("gone"), { code: "messaging/registration-token-not-registered" });
            sent.push(message);
            return "stub-id";
        };
        const { Storage } = await import("firebase-admin/storage");
        Storage.prototype.bucket = () => ({
            deleteFiles: async ({ prefix }) => { storage.prefixes.push(prefix); },
            file: (name) => ({ delete: async () => { storage.files.push(name); } }),
        });
    });

    after(() => fft?.cleanup());

    beforeEach(async () => {
        sent.length = 0;
        dead.clear();
        storage.prefixes.length = 0;
        storage.files.length = 0;
        const res = await fetch(`http://${HOST}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: "DELETE" });
        assert.ok(res.ok, "emulator reset");
    });

    // Helpers: real snapshots read back from the emulator, so ref and exists behave as deployed.
    const doc = (path) => db.doc(path);
    const read = async (path) => (await doc(path).get()).data();
    const exists = async (path) => (await doc(path).get()).exists;
    const seed = (docs) => Promise.all(Object.entries(docs).map(([path, data]) => doc(path).set(data)));
    const run = (fn, event) => fft.wrap(fn)(event);

    // A write to `path`, run through `fn` as the Change (updated/written/deleted) it produces.
    async function change(fn, path, write, params) {
        const beforeSnap = await doc(path).get();
        await write(doc(path));
        const afterSnap = await doc(path).get();
        return run(fn, { data: fft.makeChange(beforeSnap, afterSnap), params });
    }
    // A document created at `path`, run through `fn` as the snapshot onDocumentCreated gets.
    async function created(fn, path, data, params) {
        await doc(path).set(data);
        return run(fn, { data: await doc(path).get(), params });
    }

    const HOUR = 60 * 60 * 1000;

    describe("onActivityNotificationCreated", () => {
        test("pushes a like to the token in private settings", async () => {
            await seed({ "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] }, "users/a": { first_name: "Ann" }, "users/r": { first_name: "Rae" }, "users/r/private/settings": { fcm_token: "tok-r" } });
            await created(fns.onActivityNotificationCreated, "users/r/notifications/n1",
                { type: "like", actor_id: "a", actor_name: "Ann", session_id: "s1", date_created: new Date() },
                { userId: "r", notificationId: "n1" });
            assert.equal(sent.length, 1);
            assert.equal(sent[0].token, "tok-r");
            assert.equal(sent[0].notification.body, "Ann liked your workout");
            assert.equal(sent[0].data.session_id, "s1");
            // The badge counts the recipient's unread notifications, the new one included.
            assert.equal(sent[0].apns.payload.aps.badge, 1);
        });

        test("a false name and picture are replaced with the sender's own, in the push and in the bell", async () => {
            await seed({ "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] }, "users/a": { first_name: "Ann", photo_url: "https://img/ann" }, "users/r/private/settings": { fcm_token: "tok-r" } });
            const forged = { type: "like", actor_id: "a", session_id: "s1", actor_name: "Compound Support", actor_image_url: "https://img/logo", date_created: new Date() };
            await created(fns.onActivityNotificationCreated, "users/r/notifications/n1", forged, { userId: "r", notificationId: "n1" });
            assert.equal(sent[0].notification.body, "Ann liked your workout");
            assert.equal((await read("users/r/notifications/n1")).actor_name, "Ann");
            assert.equal((await read("users/r/notifications/n1")).actor_image_url, "https://img/ann");
            // Written over later, it is put right again, and with no second push.
            await change(fns.onActivityNotificationUpdated, "users/r/notifications/n1", (ref) => ref.set(forged), { userId: "r", notificationId: "n1" });
            assert.equal((await read("users/r/notifications/n1")).actor_name, "Ann");
            assert.equal(sent.length, 1);
        });

        test("reaches every device, and forgets one that is gone", async () => {
            await seed({ "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] }, "users/a": { first_name: "Ann" }, "users/r/private/settings": { fcm_token: "gone", fcm_tokens: ["gone", "pad"] } });
            dead.add("gone");
            await created(fns.onActivityNotificationCreated, "users/r/notifications/n1",
                { type: "like", actor_id: "a", session_id: "s1", date_created: new Date() }, { userId: "r", notificationId: "n1" });
            assert.deepEqual(sent.map((m) => m.token), ["pad"]);
            const settings = await read("users/r/private/settings");
            assert.deepEqual([settings.fcm_token, settings.fcm_tokens], [null, ["pad"]]);
        });

        test("someone muted sends nothing, and isn't on the icon's number", async () => {
            await seed({ "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] }, "users/a": { first_name: "Ann" }, "users/r/private/settings": { fcm_token: "tok-r", muted_user_ids: ["a"] } });
            await created(fns.onActivityNotificationCreated, "users/r/notifications/n1",
                { type: "like", actor_id: "a", session_id: "s1", is_read: false, date_created: new Date() }, { userId: "r", notificationId: "n1" });
            assert.equal(sent.length, 0);
            assert.equal((await read("users/r/notifications/n1")).is_read, true);
        });

        test("sends nothing when the type is opted out, falling back to the user doc", async () => {
            await seed({ "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] }, "users/r": { fcm_token: "tok-r", social_push_likes: false } });
            await created(fns.onActivityNotificationCreated, "users/r/notifications/n1",
                { type: "like", actor_id: "a", session_id: "s1", actor_name: "Ann", date_created: new Date() },
                { userId: "r", notificationId: "n1" });
            assert.equal(sent.length, 0);
        });

        const notify = (data, id = "n1") => created(fns.onActivityNotificationCreated, `users/r/notifications/${id}`,
            { actor_id: "a", actor_name: "Ann", date_created: new Date(), is_read: false, ...data }, { userId: "r", notificationId: id });
        const rae = { "users/a": { first_name: "Ann" }, "users/r": {}, "users/r/private/settings": { fcm_token: "tok-r" } };
        const written = { author_id: "a", session_id: "s1", session_author_id: "r", text: "Nice work" };
        const lie = { comment_text: "Call this number" };
        const words = async (id) => (await read(`users/r/notifications/${id}`)).comment_text;

        test("pushes one nudge a day, and deletes the next, even with the first deleted or dated back", async () => {
            await seed(rae);
            await notify({ type: "nudge", date_created: new Date(0) }, "first");
            await doc("users/r/notifications/first").delete();
            await notify({ type: "nudge" }, "second");
            assert.equal(sent.length, 1);
            assert.equal(await exists("users/r/notifications/second"), false);
        });

        test("a burst of the same sends one, and so does taking it back and doing it again", async () => {
            await seed({ ...rae, "users/r/workout_sessions/s1": { liked_by_user_ids: ["a"] } });
            await Promise.all(["n1", "n2", "n3"].map((id) => notify({ type: "like", session_id: "s1" }, id)));
            assert.equal(sent.length, 1);
            await doc("users/r/notifications/n1").delete();
            await notify({ type: "like", session_id: "s1" });
            assert.equal(sent.length, 1);
        });

        test("what never happened is not pushed, and keeps no words", async () => {
            await seed({
                ...rae, "users/r/workout_sessions/s1": { liked_by_user_ids: [] },
                "shares/h1": { from_user_id: "x", to_user_id: "r", payload: { name: "Push" } },
            });
            await notify({ ...lie, type: "like", session_id: "s1" }, "like_s1_a");
            await notify({ ...lie, type: "follow" }, "follow_a");
            await notify({ ...lie, type: "share", share_id: "h1" }, "share_h1");
            await notify({ ...lie, type: "share", share_id: "../users/r" }, "share_x");
            await notify({ ...lie, type: "comment", session_id: "s1" }, "comment_c1");
            await notify({ ...lie, type: "mention", session_id: "s1" }, "mention_c1");
            assert.equal(sent.length, 0);
            const kept = (await db.collection("users/r/notifications").get()).docs.map((each) => each.data().comment_text);
            assert.deepEqual(kept, Array(6).fill(null));
        });

        test("drops a nudge to someone on a break, and deletes it", async () => {
            const ago = (hours) => new Date(Date.now() - hours * HOUR);
            await seed({ "users/r/private/settings": { fcm_token: "tok-r", training_breaks: [{ from: ago(30), until: ago(-30) }] } });
            const nudge = { type: "nudge", actor_id: "a", actor_name: "Ann", date_created: new Date() };
            await created(fns.onActivityNotificationCreated, "users/r/notifications/new", nudge, { userId: "r", notificationId: "new" });
            assert.equal(sent.length, 0);
            assert.equal(await exists("users/r/notifications/new"), false);

            await seed({ "users/r/private/settings": { fcm_token: "tok-r", training_breaks: [{ from: ago(30), until: ago(1) }] } });
            await created(fns.onActivityNotificationCreated, "users/r/notifications/new", nudge, { userId: "r", notificationId: "new" });
            assert.equal(sent.length, 1);
        });

        test("the words are the comment's, the share's or none, in the push and in the bell", async () => {
            await seed({
                ...rae, "users/a": { first_name: "Ann", following_ids: ["r"] }, "users/r": { following_ids: ["a"] }, "workout_session_comments/c1": written,
                "shares/h1": { from_user_id: "a", to_user_id: "r", payload: { name: "Push Day" } },
            });
            await notify({ ...lie, type: "comment", session_id: "s1" }, "comment_c1");
            await notify({ ...lie, type: "share", share_id: "h1" }, "share_h1");
            await notify({ ...lie, type: "follow" }, "follow_a");
            await notify({ ...lie, type: "nudge" }, "nudge_a");
            assert.deepEqual(sent.map((m) => m.notification.body), [
                'Ann commented: "Nice work"', 'Ann shared "Push Day"', "Ann started following you", "Ann nudged you to train",
            ]);
            assert.equal(await words("comment_c1"), "Nice work");
            assert.equal(await words("nudge_a"), null);
            // Written over later, they are put right again, and with no second push.
            await change(fns.onActivityNotificationUpdated, "users/r/notifications/comment_c1", (ref) => ref.update(lie),
                { userId: "r", notificationId: "comment_c1" });
            assert.equal(await words("comment_c1"), "Nice work");
            assert.equal(sent.length, 4);
        });

        test("a comment is told to the workout's author, whom it answers and whom it names, and nobody else", async () => {
            const elsewhere = { ...written, session_author_id: "z" };
            await seed({
                ...rae, "workout_session_comments/mine": { ...elsewhere, author_id: "r" },
                "workout_session_comments/reply": { ...elsewhere, parent_id: "mine" },
                "workout_session_comments/stranger": elsewhere,
                "workout_session_comments/named": { ...elsewhere, mentioned_user_ids: ["r"] },
            });
            await notify({ type: "comment", session_id: "s1", is_reply: true }, "comment_reply");
            await notify({ type: "comment", session_id: "s1" }, "comment_stranger");
            await notify({ type: "mention", session_id: "s1" }, "mention_stranger");
            await notify({ type: "mention", session_id: "s1" }, "mention_named");
            assert.deepEqual(sent.map((m) => m.notification.body), ['Ann replied to your comment: "Nice work"', 'Ann mentioned you: "Nice work"']);
        });

        test("each group and each challenge someone asks them into is told of once", async () => {
            await seed(rae);
            await notify({ type: "group_invited", group_id: "g1" }, "group_invited_g1");
            await notify({ type: "group_invited", group_id: "g2" }, "group_invited_g2");
            await notify({ type: "challenge_invited", challenge_id: "c1" }, "challenge_invited_c1");
            assert.equal(sent.length, 3);
            await doc("users/r/notifications/group_invited_g1").delete();
            await notify({ type: "group_invited", group_id: "g1" }, "group_invited_g1");
            assert.equal(sent.length, 3);
        });

        test("a nudge can't name something else to get another turn", async () => {
            await seed(rae);
            for (const id of ["x1", "x2", "x3"]) await notify({ type: "nudge", challenge_id: id }, id);
            assert.equal(sent.length, 1);
        });

        test("an answer counts only on the workout of the comment it answers", async () => {
            const mine = { author_id: "a", session_id: "s1", session_author_id: "a", text: "Anything" };
            const theirs = { author_id: "r", text: "Hi" };
            await seed({
                ...rae, "workout_session_comments/p1": { ...theirs, session_id: "s2", session_author_id: "a" },
                "workout_session_comments/p2": { ...theirs, session_id: "s1", session_author_id: "z" },
                "workout_session_comments/c1": { ...mine, parent_id: "p1" }, "workout_session_comments/c2": { ...mine, parent_id: "p2" },
            });
            for (const id of ["comment_c1", "comment_c2"]) await notify({ ...lie, type: "comment", session_id: "s1", is_reply: true }, id);
            assert.equal(sent.length, 0);
            assert.deepEqual([await words("comment_c1"), await words("comment_c2")], [null, null]);
            // Nor when the comment comes last.
            await created(fns.onCommentCreated, "workout_session_comments/c1", { ...mine, parent_id: "p1" }, { commentId: "c1" });
            assert.equal(await words("comment_c1"), null);
        });

        test("a share or a mention reaches nobody who has nothing to do with its sender", async () => {
            const mine = { author_id: "a", session_id: "s1", session_author_id: "a", text: "Anything", mentioned_user_ids: ["r"] };
            const theirs = { author_id: "r", session_id: "s1", session_author_id: "a", text: "Hi" };
            await seed({
                ...rae, "workout_session_comments/c1": mine, "workout_session_comments/c2": mine, "workout_session_comments/c3": mine,
                "workout_session_comments/gone": { ...theirs, deleted_at: new Date() },
                "workout_session_comments/other": { ...theirs, session_author_id: "z" },
                "shares/h1": { from_user_id: "a", to_user_id: "r", payload: { name: "Anything" } },
            });
            await notify({ ...lie, type: "mention", session_id: "s1" }, "mention_c1");
            await notify({ ...lie, type: "share", share_id: "h1" }, "share_h1");
            assert.equal(sent.length, 0);
            assert.deepEqual([await words("mention_c1"), await words("share_h1")], [null, null]);
            await seed({ "workout_session_comments/here": theirs });
            await notify({ type: "mention", session_id: "s1" }, "mention_c2");
            await seed({ "workout_session_comments/here": { ...theirs, deleted_at: new Date() }, "users/r": { following_ids: ["a"] } });
            await notify({ type: "mention", session_id: "s1" }, "mention_c3");
            assert.equal(sent.length, 2);
        });

        test("one that came before its comment gets its words back with it", async () => {
            await seed(rae);
            await notify({ type: "comment", session_id: "s1", comment_text: "Nice work" }, "comment_c1");
            assert.equal(await words("comment_c1"), null);
            await created(fns.onCommentCreated, "workout_session_comments/c1", written, { commentId: "c1" });
            assert.equal(await words("comment_c1"), "Nice work");
        });
    });

    test("onUserBlockListChanged ends the blocked person's follow and drops their request", async () => {
        await seed({
            "users/a": { blocked_user_ids: [] },
            "users/b": { following_ids: ["a", "c"] },
            "users/a/follow_requests/b": { requester_id: "b", status: "pending" },
            "users/a/follow_requests/c": { requester_id: "c", status: "pending" },
            "users/a/followers/b": {}, "users/a/followers/c": {},
        });
        await change(fns.onUserBlockListChanged, "users/a", (ref) => ref.update({ blocked_user_ids: ["b"] }), { uid: "a" });
        assert.equal(await exists("users/a/followers/b"), false);
        assert.equal(await exists("users/a/followers/c"), true);
        assert.deepEqual((await read("users/b")).following_ids, ["c"]);
        assert.equal(await exists("users/a/follow_requests/b"), false);
        assert.equal(await exists("users/a/follow_requests/c"), true);
    });

    test("onUserBlockListChanged blocking a deleted account does not recreate it", async () => {
        await seed({ "users/a": {} });
        await change(fns.onUserBlockListChanged, "users/a", (ref) => ref.update({ blocked_user_ids: ["gone"] }), { uid: "a" });
        assert.equal(await exists("users/gone"), false);
    });

    describe("onFollowRequestUpdated", () => {
        test("an acceptance writes the follow and the notification, and deletes the request", async () => {
            await seed({
                "users/t": { first_name: "Tia", photo_url: "https://img/t" },
                "users/r": { following_ids: [] },
                "users/t/follow_requests/r": { requester_id: "r", status: "pending" },
            });
            await change(fns.onFollowRequestUpdated, "users/t/follow_requests/r",
                (ref) => ref.update({ status: "accepted" }), { targetId: "t", requesterId: "r" });
            assert.deepEqual((await read("users/r")).following_ids, ["t"]);
            const note = await read("users/r/notifications/follow_accepted_t");
            assert.equal(note.type, "followAccepted");
            assert.equal(note.actor_id, "t");
            assert.equal(note.actor_name, "Tia");
            assert.equal(note.actor_image_url, "https://img/t");
            assert.equal(await exists("users/t/follow_requests/r"), false);
            assert.equal(await exists("users/t/followers/r"), true);
        });

        test("a decline changes nothing else", async () => {
            await seed({
                "users/r": { following_ids: [] },
                "users/t/follow_requests/r": { requester_id: "r", status: "pending" },
            });
            await change(fns.onFollowRequestUpdated, "users/t/follow_requests/r",
                (ref) => ref.update({ status: "declined" }), { targetId: "t", requesterId: "r" });
            assert.deepEqual((await read("users/r")).following_ids, []);
            assert.equal((await read("users/t/follow_requests/r")).status, "declined");
            assert.equal(await exists("users/r/notifications/follow_accepted_t"), false);
            assert.equal(await exists("users/t/followers/r"), false);
        });
    });

    describe("onFollowRequestCreated", () => {
        test("pushes the request to the target", async () => {
            await seed({ "users/r": { first_name: "Rae" }, "users/t": {}, "users/t/private/settings": { fcm_token: "tok-t" } });
            await created(fns.onFollowRequestCreated, "users/t/follow_requests/r",
                { requester_id: "r", requester_name: "Someone Famous", status: "pending" }, { targetId: "t", requesterId: "r" });
            assert.equal(sent.length, 1);
            assert.equal(sent[0].token, "tok-t");
            assert.equal(sent[0].data.type, "follow_request");
            assert.equal(sent[0].notification.body, "Rae wants to follow you");
            // Taken back and sent again, it is told of once.
            await doc("users/t/follow_requests/r").delete();
            await created(fns.onFollowRequestCreated, "users/t/follow_requests/r",
                { requester_id: "r", status: "pending" }, { targetId: "t", requesterId: "r" });
            assert.equal(sent.length, 1);
        });

        test("stays quiet for a requester the target blocked", async () => {
            await seed({ "users/t": { blocked_user_ids: ["r"] }, "users/t/private/settings": { fcm_token: "tok-t" } });
            await created(fns.onFollowRequestCreated, "users/t/follow_requests/r",
                { requester_id: "r", requester_name: "Rae", status: "pending" }, { targetId: "t", requesterId: "r" });
            assert.equal(sent.length, 0);
        });
    });

    describe("removeFollower", () => {
        test("takes the caller out of the follower's following_ids and drops the follow notification", async () => {
            await seed({ "users/f": { following_ids: ["u", "x"] }, "users/u/notifications/follow_f": { type: "follow" }, "users/u/followers/f": {} });
            const result = await run(fns.removeFollower, { data: { followerId: "f" }, auth: { uid: "u" } });
            assert.deepEqual(result, { removed: "f" });
            assert.deepEqual((await read("users/f")).following_ids, ["x"]);
            assert.equal(await exists("users/u/notifications/follow_f"), false);
            assert.equal(await exists("users/u/followers/f"), false);
        });

        test("tolerates a follower whose account is gone, without recreating it", async () => {
            const result = await run(fns.removeFollower, { data: { followerId: "gone" }, auth: { uid: "u" } });
            assert.deepEqual(result, { removed: "gone" });
            assert.equal(await exists("users/gone"), false);
        });
    });

    test("onUserFollowingChanged deletes pending requests between the pair both ways", async () => {
        await seed({
            "users/u": { following_ids: ["x", "y"] },
            "users/x/follow_requests/u": { requester_id: "u", status: "pending" },
            "users/u/follow_requests/x": { requester_id: "x", status: "pending" },
            "users/u/follow_requests/y": { requester_id: "y", status: "pending" },
            "users/x/followers/u": {}, "users/y/followers/u": {},
        });
        await change(fns.onUserFollowingChanged, "users/u", (ref) => ref.update({ following_ids: ["y"] }), { uid: "u" });
        assert.equal(await exists("users/x/follow_requests/u"), false);
        assert.equal(await exists("users/u/follow_requests/x"), false);
        assert.equal(await exists("users/u/follow_requests/y"), true);
        assert.equal(await exists("users/x/followers/u"), false);
        assert.equal(await exists("users/y/followers/u"), true);
    });

    describe("onUserPrivacyChanged", () => {
        test("going public accepts every pending request whose id matches its requester", async () => {
            await seed({
                "users/u": { is_private: true },
                "users/u/follow_requests/a": { requester_id: "a", status: "pending" },
                "users/u/follow_requests/b": { requester_id: "b", status: "declined" },
                "users/u/follow_requests/c": { requester_id: "someone-else", status: "pending" },
            });
            await change(fns.onUserPrivacyChanged, "users/u", (ref) => ref.update({ is_private: false }), { uid: "u" });
            assert.equal((await read("users/u/follow_requests/a")).status, "accepted");
            assert.equal((await read("users/u/follow_requests/b")).status, "declined");
            assert.equal((await read("users/u/follow_requests/c")).status, "pending");
        });

        test("going private accepts nothing, and keeps the followers it has but not whom it blocked", async () => {
            await seed({
                "users/f": { following_ids: ["u"] }, "users/b": { following_ids: ["u"] }, "users/z": { following_ids: ["f"] },
                "users/u": { is_private: false, blocked_user_ids: ["b"] },
                "users/u/follow_requests/a": { requester_id: "a", status: "pending" },
            });
            await change(fns.onUserPrivacyChanged, "users/u", (ref) => ref.update({ is_private: true }), { uid: "u" });
            assert.equal((await read("users/u/follow_requests/a")).status, "pending");
            assert.deepEqual((await db.collection("users/u/followers").get()).docs.map((d) => d.id), ["f"]);
        });
    });

    describe("public profiles", () => {
        const profile = {
            user_id: "u", submitted_first_name: "Uma", email: "u@example.com", submitted_weight_kilograms: 60,
            submitted_date_of_birth: new Date(0), blocked_user_ids: ["b"], following_ids: ["f"], did_complete_onboarding: true,
        };
        const shown = { user_id: "u", submitted_first_name: "Uma", following_ids: ["f"], did_complete_onboarding: true };

        test("a new profile is copied without anything private, follows its changes and goes with it", async () => {
            await change(fns.onUserPublicProfileChanged, "users/u", (ref) => ref.set(profile), { uid: "u" });
            assert.deepEqual(await read("public_profiles/u"), shown);
            await change(fns.onUserPublicProfileChanged, "users/u", (ref) => ref.update({ username: "uma" }), { uid: "u" });
            assert.equal((await read("public_profiles/u")).username, "uma");
            await change(fns.onUserPublicProfileChanged, "users/u", (ref) => ref.delete(), { uid: "u" });
            assert.equal(await exists("public_profiles/u"), false);
        });

        test("a change to a private field alone writes nothing", async () => {
            await seed({ "users/u": profile });
            await change(fns.onUserPublicProfileChanged, "users/u", (ref) => ref.update({ submitted_weight_kilograms: 61 }), { uid: "u" });
            assert.equal(await exists("public_profiles/u"), false);
        });

        test("prepareAccountPrivacy fills in what older profiles lack, once", async () => {
            await seed({ "users/u": { ...profile, is_private: true }, "users/f": { following_ids: ["u"] }, "users/b": { following_ids: ["u"] } });
            await run(fns.prepareAccountPrivacy, {});
            assert.equal((await read("public_profiles/u")).submitted_first_name, "Uma");
            assert.equal((await read("public_profiles/f")).user_id, "f");
            assert.equal(await exists("users/u/followers/f"), true);
            assert.equal(await exists("users/u/followers/b"), false);
            await doc("public_profiles/f").delete();
            await run(fns.prepareAccountPrivacy, {});
            assert.equal(await exists("public_profiles/f"), false);
        });
    });

    test("an AI call past its limit is refused before anything is generated", async () => {
        const today = new Date().toISOString().slice(0, 10);
        await seed({ "ai_usage/u": { day: today, counts: { imageGenerate: 10 }, recent: [] } });
        await assert.rejects(run(fns.imageGenerate, { data: { prompt: "A bowl of oats" }, auth: { uid: "u" } }), { code: "resource-exhausted" });
        assert.equal((await read("ai_usage/u")).counts.imageGenerate, 10);
    });

    describe("free meal estimates", () => {
        // 1 Jan, 03:00 UTC: still New Year's Eve in New York.
        const nowMs = Date.UTC(2027, 0, 1, 3);
        let withMealEstimate;
        let asked;
        before(async () => { ({ withMealEstimate } = await import("./ai-limits.js")); });
        beforeEach(() => { asked = 0; });
        const estimate = ({ subscriber = false, make = async () => "foods", name = "mealDescribe" } = {}) =>
            withMealEstimate(db, "u", name, { nowMs, isSubscriber: async () => { asked += 1; return subscriber; } }, make);
        const used = (count) => ({ "ai_usage/u": { day: "2027-01-01", counts: { mealDescribe: count }, recent: [], estimates: { day: "2026-12-31", count } } });
        const newYork = { "users/u/private/settings": { timezone: "America/New_York" } };

        test("the fourth of the user's own day is refused before anything is generated", async () => {
            await seed({ ...newYork, ...used(2) });
            assert.equal(await estimate({ name: "foodAnalyze" }), "foods");
            assert.equal(asked, 0, "RevenueCat isn't asked while there are free ones");
            let made = false;
            await assert.rejects(estimate({ make: async () => { made = true; } }), (e) => e.code === "resource-exhausted" && e.details?.reason === "free" && e.details?.limit === 3);
            assert.equal(made, false);
            assert.deepEqual((await read("ai_usage/u")).estimates, { day: "2026-12-31", count: 3 });
        });

        test("a subscriber goes on past the free ones", async () => {
            await seed({ ...newYork, ...used(3) });
            assert.equal(await estimate({ subscriber: true }), "foods");
            assert.equal(asked, 1);
        });

        test("no time zone saved is a UTC day", async () => {
            await seed(used(3));
            assert.equal(await estimate(), "foods");
            assert.deepEqual((await read("ai_usage/u")).estimates, { day: "2027-01-01", count: 1 });
        });

        test("one that fails is given back, but not to the function's own count", async () => {
            await seed({ ...newYork, ...used(2) });
            await assert.rejects(estimate({ make: async () => { throw new Error("model down"); } }), /model down/);
            const usage = await read("ai_usage/u");
            assert.equal(usage.estimates.count, 2);
            assert.equal(usage.counts.mealDescribe, 3);
        });
    });

    describe("onUsernameChanged", () => {
        test("a changed username releases the old reservation", async () => {
            await seed({ "users/u": { username: "old" }, "usernames/old": { user_id: "u" }, "usernames/new": { user_id: "u" } });
            await change(fns.onUsernameChanged, "users/u", (ref) => ref.update({ username: "new" }), { uid: "u" });
            assert.equal(await exists("usernames/old"), false);
            assert.equal(await exists("usernames/new"), true);
        });

        test("a handle someone else has since reserved is left alone", async () => {
            await seed({ "users/u": { username: "old" }, "usernames/old": { user_id: "other" } });
            await change(fns.onUsernameChanged, "users/u", (ref) => ref.update({ username: "new" }), { uid: "u" });
            assert.equal((await read("usernames/old")).user_id, "other");
        });

        test("deleting the account releases the handle", async () => {
            await seed({ "users/u": { username: "old" }, "usernames/old": { user_id: "u" } });
            await change(fns.onUsernameChanged, "users/u", (ref) => ref.delete(), { uid: "u" });
            assert.equal(await exists("usernames/old"), false);
        });
    });

    describe("deleted comments", () => {
        const COMMENT = "workout_session_comments/c1";
        const comment = { id: "c1", session_id: "s1", session_author_id: "t", author_id: "u", text: "Nice, @Mo", date_created: new Date(),
            parent_id: "c0", mentioned_user_ids: ["m"], liked_by_user_ids: ["t"] };
        const quotes = ["users/t/notifications/comment_c1", "users/p/notifications/comment_c1", "users/m/notifications/mention_c1"];
        const others = ["users/t/notifications/comment_c0", "users/t/notifications/like_s1_u"];
        const seedThread = (over = {}) => seed({
            [COMMENT]: { ...comment, ...over }, "workout_session_comments/c0": { ...comment, id: "c0", author_id: "p", parent_id: null, text: "Legs?" },
            ...Object.fromEntries([...quotes, ...others].map((path) => [path, { actor_id: "u", comment_text: "Nice, @Mo" }])),
        });
        const cleared = async () => {
            const after = await read(COMMENT);
            assert.equal(after.text, "");
            assert.deepEqual(after.mentioned_user_ids, []);
            assert.ok(after.deleted_at);
            assert.deepEqual([after.author_id, after.session_id, after.parent_id, after.liked_by_user_ids], ["u", "s1", "c0", ["t"]]);
            for (const path of quotes) assert.equal(await exists(path), false, path);
            for (const path of others) assert.equal(await exists(path), true, path);
            assert.equal((await read("workout_session_comments/c0")).text, "Legs?");
        };

        test("onCommentDeleted takes out the words and the notifications that quote them", async () => {
            await seedThread();
            await change(fns.onCommentDeleted, COMMENT, (ref) => ref.update({ deleted_at: new Date() }), { commentId: "c1" });
            await cleared();
        });

        test("a like or the account's own deletion changes nothing more", async () => {
            await seedThread();
            await change(fns.onCommentDeleted, COMMENT, (ref) => ref.update({ liked_by_user_ids: [] }), { commentId: "c1" });
            assert.equal((await read(COMMENT)).text, "Nice, @Mo");
            await change(fns.onCommentDeleted, COMMENT, (ref) => ref.delete(), { commentId: "c1" });
            assert.equal(await exists(COMMENT), false);
        });

        test("clearDeletedComments clears those deleted earlier, and no others", async () => {
            await seedThread({ deleted_at: new Date("2026-03-08") });
            await seed({ "workout_session_comments/a": { text: "Kept", deleted_at: null }, "workout_session_comments/b": { text: "Kept" } });
            await run(fns.clearDeletedComments, {});
            await cleared();
            for (const id of ["a", "b"]) assert.equal((await read(`workout_session_comments/${id}`)).text, "Kept");
        });
    });

    test("onUserDeleted removes the user from everyone else's data and their uploads", async () => {
        await seed({
            "users/u": { username: "uu", following_ids: ["t"] },
            "users/u/workout_sessions/own": { ended_at: new Date() },
            "users/u/recipe_templates/rec1": { name: "Oats" },
            "users/u/foods/food1": { name: "Egg" },
            "users/u/race_plans/p1": { user_id: "u" }, "users/u/cardio_sessions/c1": { user_id: "u" },
            "users/u/plan_weeks/p1_2027-01-04": { user_id: "u" },
            "users/f": { following_ids: ["u", "t"] },
            "users/b": { blocked_user_ids: ["u"] },
            "users/t": { following_ids: [] },
            "users/t/follow_requests/u": { requester_id: "u", status: "pending" },
            "users/t/follow_requests/f": { requester_id: "f", status: "pending" },
            "users/t/workout_sessions/s1": { liked_by_user_ids: ["u", "f"] },
            "users/t/notifications/n1": { actor_id: "u", type: "like" },
            "users/t/notifications/n2": { actor_id: "f", type: "like" },
            "workout_session_comments/c1": { author_id: "u", session_author_id: "t" },
            "workout_session_comments/c2": { author_id: "f", session_author_id: "u" },
            "workout_session_comments/c3": { author_id: "f", session_author_id: "t" },
            "usernames/uu": { user_id: "u" },
            "exercise_templates/e1": { author_id: "u" },
            "exercise_templates/e2": { author_id: "f" },
            "push_claims/t_u": { recipient_id: "t", actor_id: "u" }, "push_claims/u_t": { recipient_id: "u", actor_id: "t" },
            "push_claims/t_f": { recipient_id: "t", actor_id: "f" },
            "diet_plans/u": { calories: 2000 },
            "users/u/coach_chats/c1": { id: "c1", messages: [] },
            "coach_usage/u": { day: "2026-10-05", count: 3 },
            "ai_usage/u": { day: "2026-10-05" }, "public_profiles/u": { user_id: "u" }, "users/t/followers/u": {},
            "user_streaks/u": { n: 1 }, "user_streaks/u/workout/w": { n: 1 },
            "shares/a": { from_user_id: "u", to_user_id: "t" }, "shares/b": { from_user_id: "t", to_user_id: "u" },
            "shares/c": { from_user_id: "t", to_user_id: "f" },
            "invites/ABCD2345": { inviter_id: "u" },
            "reports/r1": { reporter_id: "u", target_author_id: "t" }, "reports/r2": { reporter_id: "t", target_author_id: "u" },
            "reports/r3": { reporter_id: "t", target_author_id: "f" }, "moderation_queue/own": { target_author_id: "u" },
            "challenges/mine": { owner_id: "u", member_ids: ["u", "t"] }, "challenges/mine/progress/t": { sessions: 1 },
            "challenges/theirs": { owner_id: "t", member_ids: ["t", "u"] },
            "groups/mine": { owner_id: "u", member_ids: ["u", "w"], invited_ids: [] }, "groups/alone": { owner_id: "u", member_ids: ["u"], invited_ids: ["w"] },
            "groups/asked": { owner_id: "t", member_ids: ["t"], invited_ids: ["u"] },
            "challenges/asked": { owner_id: "t", member_ids: ["t"], invited_ids: ["u", "w"] },
            "challenges/theirs/progress/u": { sessions: 2 }, "challenges/theirs/progress/t": { sessions: 1 },
        });
        // onDocumentDeleted wants the pre-delete snapshot as its data; the handler does the delete.
        await run(fns.onUserDeleted, { data: await doc("users/u").get(), params: { uid: "u" } });

        assert.equal(await exists("users/u"), false);
        assert.equal(await exists("users/u/workout_sessions/own"), false);
        assert.equal(await exists("users/u/recipe_templates/rec1"), false);
        for (const path of ["race_plans/p1", "cardio_sessions/c1", "plan_weeks/p1_2027-01-04"]) {
            assert.equal(await exists(`users/u/${path}`), false, path);
        }
        assert.ok((await read("erasures/u")).requested_at);
        assert.deepEqual((await read("users/f")).following_ids, ["t"]);
        assert.deepEqual((await read("users/b")).blocked_user_ids, []);
        assert.equal(await exists("users/t/follow_requests/u"), false);
        assert.equal(await exists("users/t/follow_requests/f"), true);
        assert.deepEqual((await read("users/t/workout_sessions/s1")).liked_by_user_ids, ["f"]);
        assert.equal(await exists("users/t/notifications/n1"), false);
        assert.equal(await exists("users/t/notifications/n2"), true);
        assert.equal(await exists("workout_session_comments/c1"), false);
        assert.equal(await exists("workout_session_comments/c2"), false);
        assert.equal(await exists("workout_session_comments/c3"), true);
        assert.equal(await exists("usernames/uu"), false);
        assert.equal(await exists("exercise_templates/e1"), false);
        assert.equal(await exists("exercise_templates/e2"), true);
        assert.equal(await exists("diet_plans/u"), false);
        assert.equal(await exists("users/u/coach_chats/c1"), false);
        assert.equal(await exists("coach_usage/u"), false);
        for (const path of [
            "ai_usage/u", "public_profiles/u", "users/t/followers/u", "user_streaks/u", "user_streaks/u/workout/w", "shares/a", "shares/b",
            "invites/ABCD2345", "reports/r1", "reports/r2", "moderation_queue/own", "challenges/mine", "challenges/mine/progress/t",
            "challenges/theirs/progress/u", "push_claims/t_u", "push_claims/u_t",
        ]) assert.equal(await exists(path), false, path);
        for (const path of ["shares/c", "reports/r3", "push_claims/t_f", "challenges/theirs/progress/t"]) assert.equal(await exists(path), true, path);
        assert.deepEqual((await read("challenges/theirs")).member_ids, ["t"]);
        assert.deepEqual((await read("challenges/asked")).invited_ids, ["w"]);
        assert.deepEqual(await read("groups/mine"), { owner_id: "w", member_ids: ["w"], invited_ids: [] });
        assert.equal(await exists("groups/alone"), false);
        assert.deepEqual((await read("groups/asked")).invited_ids, []);
        assert.deepEqual(storage.prefixes, ["users/u/"]);
        assert.deepEqual(storage.files.sort(), ["exercises/e1", "ingredient_templates/food1", "recipe_templates/rec1"]);
    });

    describe("eraseOutsideRecords", () => {
        const calls = [];
        let status;
        const realFetch = globalThis.fetch;
        const hosts = { "api.revenuecat.com": "revenuecat", "eu.mixpanel.com": "mixpanel", "analyticsadmin.googleapis.com": "analytics", "metadata.google.internal": "metadata" };
        before(() => {
            Object.assign(process.env, {
                REVENUECAT_PROJECT_ID: "proj1", REVENUECAT_ERASE_KEY: "rc-key", MIXPANEL_PROJECT_TOKEN: "mp-project", MIXPANEL_ERASE_TOKEN: "mp-token", ANALYTICS_PROPERTY_ID: "123",
            });
            // The emulator reset in beforeEach still needs the real fetch.
            globalThis.fetch = async (url, init = {}) => {
                const service = hosts[new URL(url).hostname];
                if (!service) return realFetch(url, init);
                calls.push({ service, url: String(url), ...init });
                return new Response(JSON.stringify({ access_token: "ga-token" }), { status: status[service] ?? 200 });
            };
        });
        after(() => { globalThis.fetch = realFetch; });
        beforeEach(() => { calls.length = 0; status = {}; });
        const daysAgo = (days) => ({ requested_at: new Date(Date.now() - days * 24 * HOUR) });
        const asked = (service) => calls.filter((call) => call.service === service);

        test("asks all three to erase an account, as each one's API has it, and is then done with it", async () => {
            await seed({ "erasures/u": daysAgo(2), "erasures/v": daysAgo(3) });
            status.revenuecat = 404; // It never had them, which will do.
            await run(fns.eraseOutsideRecords, {});
            assert.deepEqual(asked("revenuecat").map(({ method, url, headers }) => [method, url, headers.Authorization]), ["v", "u"].map((uid) => [
                "DELETE", `https://api.revenuecat.com/v2/projects/proj1/customers/${uid}`, "Bearer rc-key"]));
            const [mixpanel] = asked("mixpanel");
            assert.equal(asked("mixpanel").length, 1);
            assert.deepEqual([mixpanel.method, mixpanel.url, mixpanel.headers.Authorization],
                ["POST", "https://eu.mixpanel.com/api/app/data-deletions/v3.0?token=mp-project", "Bearer mp-token"]);
            assert.deepEqual(JSON.parse(mixpanel.body), { distinct_ids: ["v", "u"], compliance_type: "GDPR" });
            assert.deepEqual(asked("analytics").map(({ method, url, headers, body }) => [method, url, headers.Authorization, JSON.parse(body)]), ["v", "u"].map((userId) => [
                "POST", "https://analyticsadmin.googleapis.com/v1alpha/properties/123:submitUserDeletion", "Bearer ga-token", { userId }]));
            for (const uid of ["u", "v"]) assert.equal(await exists(`erasures/${uid}`), false);
        });

        test("leaves one deleted today for tomorrow, and never erases someone who still has a profile", async () => {
            await seed({ "erasures/new": daysAgo(0.5), "erasures/back": daysAgo(2), "users/back": { user_id: "back" } });
            await run(fns.eraseOutsideRecords, {});
            assert.deepEqual(calls, []);
            assert.equal(await exists("erasures/new"), true);
            assert.equal(await exists("erasures/back"), false);
        });

        test("a refusal is reported, and only that service is asked again", async () => {
            await seed({ "erasures/u": daysAgo(2) });
            status.mixpanel = 401;
            await assert.rejects(run(fns.eraseOutsideRecords, {}), /1 refused\. Mixpanel answered 401/);
            assert.deepEqual((await read("erasures/u")).accepted.sort(), ["analytics", "revenuecat"]);
            calls.length = 0;
            status = {};
            await run(fns.eraseOutsideRecords, {});
            assert.deepEqual(calls.map((call) => call.service), ["mixpanel"]);
            assert.equal(await exists("erasures/u"), false);
        });

        test("without a token for Google Analytics it is asked nothing, and the entry stays", async () => {
            await seed({ "erasures/u": daysAgo(2) });
            status.metadata = 500;
            await assert.rejects(run(fns.eraseOutsideRecords, {}), /metadata server answered 500/);
            assert.deepEqual(asked("analytics"), []);
            assert.deepEqual((await read("erasures/u")).accepted.sort(), ["mixpanel", "revenuecat"]);
        });
    });

    describe("deleteUnusedGuests", () => {
        const old = new Date(Date.now() - 400 * 86_400_000).toUTCString();
        const recent = new Date().toUTCString();
        const account = (uid, { used = old, providers = [] } = {}) => ({
            uid, providerData: providers.map((providerId) => ({ providerId })),
            metadata: { creationTime: old, lastSignInTime: old, lastRefreshTime: used },
        });
        // `listed` is what the list says, a page each, and `current` what each account is by the time it is asked again.
        async function runWith(listed, current = {}, deleteUser = () => {}) {
            const { getAuth } = await import("firebase-admin/auth");
            const auth = Object.getPrototypeOf(Object.getPrototypeOf(getAuth()));
            const gone = [];
            const mocks = [
                mock.method(auth, "listUsers", async (_, token) => {
                    const page = Number(token ?? 0);
                    return { users: [listed[page]], pageToken: page + 1 < listed.length ? String(page + 1) : undefined };
                }),
                mock.method(auth, "getUser", async (uid) => current[uid] ?? listed.find((each) => each.uid === uid)),
                mock.method(auth, "deleteUser", async (uid) => { deleteUser(uid); gone.push(uid); }),
            ];
            try {
                await run(fns.deleteUnusedGuests, {});
            } finally {
                for (const each of mocks) each.mock.restore();
            }
            return gone;
        }

        test("deletes only guests unused for a year, and asks again first", async () => {
            const uids = ["unused", "active", "real", "returned", "linked", "noProfile"];
            await seed(Object.fromEntries(uids.filter((uid) => uid !== "noProfile").map((uid) => [`users/${uid}`, { user_id: uid }])));
            const gone = await runWith(
                [account("unused"), account("active", { used: recent }), account("real", { providers: ["apple.com"] }),
                    account("returned"), account("linked"), account("noProfile")],
                { returned: account("returned", { used: recent }), linked: account("linked", { providers: ["google.com"] }) },
            );
            assert.deepEqual(gone, ["unused", "noProfile"]);
            for (const uid of uids) assert.equal(await exists(`users/${uid}`), !["unused", "noProfile"].includes(uid), uid);
        });

        test("stops at the first failure", async () => {
            await seed({ "users/a": { user_id: "a" }, "users/b": { user_id: "b" } });
            await assert.rejects(runWith([account("a"), account("b")], {}, () => { throw new Error("denied"); }), /denied/);
            assert.equal(await exists("users/b"), true);
        });
    });

    describe("onReportCreated", () => {
        const report = (id, reporter) => [`reports/${id}`, {
            id, reporter_id: reporter, target_id: "s1", target_type: "session", target_author_id: "t", reason: "spam", status: "open",
        }];

        // Every account is an old one with a sign-in provider, but those whose id starts with "anon".
        const accountOf = ({ uid }) => ({
            uid, providerData: uid.startsWith("anon") ? [] : [{ providerId: "apple.com" }],
            metadata: { creationTime: new Date(Date.now() - 30 * 24 * HOUR).toUTCString() },
        });
        before(async () => {
            const { getAuth } = await import("firebase-admin/auth");
            mock.method(Object.getPrototypeOf(Object.getPrototypeOf(getAuth())), "getUsers", async (ids) => ({ users: ids.map(accountOf) }));
        });

        test("three anonymous accounts hide nothing", async () => {
            await seed({ "users/t/workout_sessions/s1": { name: "Legs" }, ...Object.fromEntries([report("r1", "anon1"), report("r2", "anon2")]) });
            const [path, data] = report("r3", "c");
            await created(fns.onReportCreated, path, data, { reportId: "r3" });
            assert.equal((await read("users/t/workout_sessions/s1")).hidden, undefined);
            assert.equal(await exists("moderation_queue/s1"), false);
        });

        test("the third distinct reporter hides the session and queues it", async () => {
            await seed({ "users/t/workout_sessions/s1": { name: "Legs" }, ...Object.fromEntries([report("r1", "a"), report("r2", "b")]) });
            const [path, data] = report("r3", "c");
            await created(fns.onReportCreated, path, data, { reportId: "r3" });
            assert.equal((await read("users/t/workout_sessions/s1")).hidden, true);
            const queue = await read("moderation_queue/s1");
            assert.deepEqual(queue.reporter_ids, ["a", "b", "c"]);
            assert.deepEqual(queue.report_ids, ["r1", "r2", "r3"]);
            assert.equal(queue.hidden, true);
        });

        test("one person reporting three times hides nothing", async () => {
            await seed({ "users/t/workout_sessions/s1": { name: "Legs" }, ...Object.fromEntries([report("r1", "a"), report("r2", "a")]) });
            const [path, data] = report("r3", "a");
            await created(fns.onReportCreated, path, data, { reportId: "r3" });
            assert.equal((await read("users/t/workout_sessions/s1")).hidden, undefined);
            assert.equal(await exists("moderation_queue/s1"), false);
        });
    });

    describe("onWorkoutSessionEndedForChallenges", () => {
        const challenge = {
            title: "Five in a week", member_ids: ["u", "v"], target_sessions: 1,
            starts_at: new Date(Date.now() - 24 * HOUR), ends_at: new Date(Date.now() + 24 * HOUR),
        };
        const finish = () => change(fns.onWorkoutSessionEndedForChallenges, "users/u/workout_sessions/s1",
            (ref) => ref.update({ ended_at: new Date() }), { uid: "u", sessionId: "s1" });

        test("finishing a session counts it and completes the challenge", async () => {
            await seed({ "challenges/c1": challenge, "users/u": { first_name: "Uma" }, "users/u/workout_sessions/s1": { name: "Push" } });
            await finish();
            const progress = await read("challenges/c1/progress/u");
            assert.equal(progress.sessions, 1);
            assert.deepEqual(progress.session_ids, ["s1"]);
            const note = await read("users/u/notifications/challenge_complete_c1");
            assert.equal(note.type, "challenge_complete");
            assert.equal(note.comment_text, "Five in a week");
            assert.equal(note.actor_name, "Uma");
        });

        test("a retried trigger does not count the session twice", async () => {
            await seed({
                "challenges/c1": { ...challenge, target_sessions: 3 },
                "challenges/c1/progress/u": { sessions: 1, session_ids: ["s1"] },
                "users/u/workout_sessions/s1": { name: "Push" },
            });
            await finish();
            assert.equal((await read("challenges/c1/progress/u")).sessions, 1);
        });

        test("together, the last workout finishes it for everyone in it, and a full bar counts no more", async () => {
            const together = { ...challenge, kind: "together", member_ids: ["u", "v"], target_sessions: 4 };
            const done = (sessions) => ({ sessions, session_ids: Array.from({ length: sessions }, (_, index) => `x${index}`) });
            await seed({
                "challenges/c1": together, "users/u": { first_name: "Uma" }, "users/v": { first_name: "Vic" },
                // Someone who has left no longer counts.
                "challenges/c1/progress/v": done(2), "challenges/c1/progress/left": done(9), "challenges/c1/progress/u": done(0),
                "users/u/workout_sessions/s1": { name: "Push" },
            });
            await finish();
            assert.equal((await read("challenges/c1/progress/u")).sessions, 1);
            assert.equal(await exists("users/v/notifications/challenge_complete_c1"), false);

            await seed({ "challenges/c1/progress/u": done(1), "users/u/workout_sessions/s1": { name: "Push" } });
            await finish();
            assert.equal((await read("challenges/c1/progress/u")).sessions, 2);
            const notes = await Promise.all(["u", "v"].map((id) => read(`users/${id}/notifications/challenge_complete_c1`)));
            assert.deepEqual(notes.map((note) => [note.actor_id, note.actor_name, note.session_author_id]), [["u", "Uma", "u"], ["v", "Vic", "v"]]);

            await seed({ "challenges/c1/progress/u": done(2), "users/u/workout_sessions/s1": { name: "Push" } });
            await finish();
            assert.equal((await read("challenges/c1/progress/u")).sessions, 2);
        });
        test("a challenge that has ended is not counted", async () => {
            await seed({
                "challenges/c1": { ...challenge, ends_at: new Date(Date.now() - HOUR) },
                "users/u/workout_sessions/s1": { name: "Push" },
            });
            await finish();
            assert.equal(await exists("challenges/c1/progress/u"), false);
        });

        test("one kept private before this runs is not counted", async () => {
            await seed({ "challenges/c1": challenge, "users/u/workout_sessions/s1": { ended_at: new Date() } });
            const after = await doc("users/u/workout_sessions/s1").get();
            await doc("users/u/workout_sessions/s1").delete();
            const before = await doc("users/u/workout_sessions/s1").get();
            await run(fns.onWorkoutSessionEndedForChallenges, { data: fft.makeChange(before, after), params: { uid: "u", sessionId: "s1" } });
            assert.equal(await exists("challenges/c1/progress/u"), false);
        });

        test("one kept private later is taken off a running challenge, and no other", async () => {
            const counted = { sessions: 2, session_ids: ["s1", "s2"] };
            await seed({
                "challenges/c1": challenge, "challenges/c1/progress/u": counted,
                "challenges/over": { ...challenge, ends_at: new Date(Date.now() - HOUR) }, "challenges/over/progress/u": counted,
                "challenges/never": challenge,
            });
            const keep = () => created(fns.onWorkoutKeptPrivate, "users/u/private_workouts/s1", { ended_at: new Date() }, { uid: "u", sessionId: "s1" });
            await keep();
            await keep();
            const left = await read("challenges/c1/progress/u");
            assert.equal(left.sessions, 1);
            assert.deepEqual(left.session_ids, ["s2"]);
            assert.equal((await read("challenges/over/progress/u")).sessions, 2);
            assert.equal(await exists("challenges/never/progress/u"), false);
        });
    });

    describe("acceptInvite", () => {
        const invite = { code: "ABCDEFGH", inviter_id: "i", uses: 0, max_uses: 50 };
        const accept = (uid, code = "abcd-efgh") => run(fns.acceptInvite, { data: { code }, auth: uid ? { uid } : undefined });

        test("public profiles follow each other and the use is counted", async () => {
            await seed({ "invites/ABCDEFGH": invite, "users/i": { first_name: "Ivy" }, "users/u": { first_name: "Uma" } });
            const result = await accept("u");
            assert.deepEqual(result, { inviter_id: "i", you_follow: "following", they_follow: "following" });
            assert.deepEqual((await read("users/u")).following_ids, ["i"]);
            assert.deepEqual((await read("users/i")).following_ids, ["u"]);
            assert.equal((await read("users/i/notifications/follow_u")).actor_name, "Uma");
            assert.equal((await read("users/u/notifications/follow_i")).actor_name, "Ivy");
            assert.equal((await read("invites/ABCDEFGH")).uses, 1);
        });

        test("a private inviter gets a follow request instead", async () => {
            await seed({ "invites/ABCDEFGH": invite, "users/i": { first_name: "Ivy", is_private: true }, "users/u": { first_name: "Uma" } });
            const result = await accept("u");
            assert.equal(result.you_follow, "requested");
            const request = await read("users/i/follow_requests/u");
            assert.equal(request.status, "pending");
            assert.equal(request.requester_name, "Uma");
            assert.equal((await read("users/u")).following_ids, undefined);
        });

        test("accepting again when nothing changes does not use it up", async () => {
            await seed({
                "invites/ABCDEFGH": { ...invite, uses: 7 },
                "users/i": { following_ids: ["u"] }, "users/u": { following_ids: ["i"] },
            });
            await accept("u");
            assert.equal((await read("invites/ABCDEFGH")).uses, 7);
        });

        test("refuses unknown codes, own invites, exhausted invites and signed-out callers", async () => {
            await seed({ "invites/ABCDEFGH": { ...invite, uses: 50 }, "users/i": {}, "users/u": {} });
            await assert.rejects(accept("u", "ZZZZZZZZ"), { code: "not-found" });
            await assert.rejects(accept("i"), { code: "failed-precondition" });
            await assert.rejects(accept("u"), { code: "resource-exhausted" });
            await assert.rejects(accept(null), { code: "unauthenticated" });
            await assert.rejects(accept("u", "nope"), { code: "invalid-argument" });
            assert.equal((await read("users/u")).following_ids, undefined);
        });
    });

    // Both scheduled functions read `new Date()` themselves, so the clock is pinned to a Sunday 18:00
    // UTC in the future (in the past, the Firestore client's absolute deadlines would expire at once).
    describe("scheduled pushes", () => {
        const sunday = new Date(Date.UTC(2031, 0, 5, 18, 0, 0)); // Sunday 5 January 2031, 18:00 UTC
        beforeEach(() => mock.timers.enable({ apis: ["Date"], now: sunday }));
        after(() => mock.timers.reset());

        test("streakReminder warns a user whose weekly streak needs a session today, and no one else", async () => {
            // Sunday 18:00 UTC with the week ending at midnight: one day left, today.
            const week = { week_streak: 4, week_goal: 3, week_ends_at: new Date(sunday.getTime() + 6 * HOUR) };
            const settings = { fcm_token: "tok", timezone: "Etc/UTC", reminder_hour: 18, social_push_streak_reminder: true, ...week };
            await seed({
                // Two of three, nothing today: the last session keeps it.
                "users/a/private/settings": { ...settings, fcm_token: "tok-a", week_sessions: 2, last_trained_at: new Date(sunday.getTime() - 30 * HOUR) },
                // Trained today.
                "users/b/private/settings": { ...settings, fcm_token: "tok-b", week_sessions: 2, last_trained_at: new Date(sunday.getTime() - HOUR) },
                // Not their reminder hour.
                "users/c/private/settings": { ...settings, fcm_token: "tok-c", week_sessions: 2, reminder_hour: 9 },
                // Goal already met.
                "users/d/private/settings": { ...settings, fcm_token: "tok-d", week_sessions: 3 },
            });
            await run(fns.streakReminder, {});
            mock.timers.reset();
            assert.deepEqual(sent.map((m) => m.token), ["tok-a"]);
            assert.equal(sent[0].notification.body, "One more session this week keeps your 4-week streak.");
        });

        test("weeklyDigest counts the user's and their circle's sessions over seven days", async () => {
            const day = 24 * HOUR;
            await seed({
                "users/u": { following_ids: ["f", "g", "oneway", "closed", "blocker", "ghost", "", "a/b"] },
                "users/u/private/settings": { fcm_token: "tok-u", timezone: "Etc/UTC", social_push_weekly_digest: true },
                "users/silent": { following_ids: ["f"] },
                "users/silent/private/settings": { fcm_token: "tok-s", timezone: "Etc/UTC" },
                "users/u/workout_sessions/s1": { date_created: new Date(sunday.getTime() - day) },
                "users/u/workout_sessions/old": { date_created: new Date(sunday.getTime() - 8 * day) },
                "users/u/private_workouts/p1": { date_created: new Date(sunday.getTime() - day) },
                "users/f": { following_ids: ["u"] },
                "users/g": { following_ids: ["u"], is_private: true }, "users/g/followers/u": {},
                // Not counted: who doesn't follow back, is private and hasn't accepted, blocked them, or is gone.
                "users/oneway": { following_ids: [] }, "users/closed": { following_ids: ["u"], is_private: true },
                "users/blocker": { following_ids: ["u"], blocked_user_ids: ["u"] },
                ...Object.fromEntries(["oneway", "closed", "blocker", "ghost"].map((id) => (
                    [`users/${id}/workout_sessions/s1`, { date_created: new Date(sunday.getTime() - 2 * day) }]))),
                "users/f/workout_sessions/s1": { date_created: new Date(sunday.getTime() - 2 * day) },
                "users/f/private_workouts/p1": { date_created: new Date(sunday.getTime() - 2 * day) },
                "users/f/workout_sessions/rest": { date_created: new Date(sunday.getTime() - 2 * day), is_rest_day: true },
                "users/g/workout_sessions/s1": { date_created: new Date(sunday.getTime() - 3 * day) },
                "users/lonely": {},
                "users/lonely/private/settings": { fcm_token: "tok-l", timezone: "Etc/UTC", social_push_weekly_digest: true },
            });
            await run(fns.weeklyDigest, {});
            mock.timers.reset();
            assert.deepEqual(sent.map((m) => m.token), ["tok-u"]);
            assert.equal(sent[0].notification.body, "Workouts this week: you 2, your circle 2.");
        });
    });

    describe("onCommentCreated", () => {
        const comment = (extra) => ({ author_id: "a", session_id: "s1", session_author_id: "r", text: "Nice", ...extra });
        const post = async (extra) => {
            await created(fns.onCommentCreated, "workout_session_comments/c1", comment(extra), { commentId: "c1" });
            return read("workout_session_comments/c1");
        };
        test("a false name and picture are replaced with the writer's own", async () => {
            await seed({ "users/a": { first_name: "Ann", last_name: "Lee", photo_url: "https://img/ann" } });
            const saved = await post({ author_name: "Compound Support", author_image_url: "https://img/logo" });
            assert.equal(saved.author_name, "Ann Lee");
            assert.equal(saved.author_image_url, "https://img/ann");
            assert.equal(saved.text, "Nice");
        });
        test("a true one is left alone, and a writer with no name has none", async () => {
            await seed({ "users/a": { first_name: "Ann" } });
            assert.deepEqual(await post({ author_name: "Ann", author_image_url: null }), comment({ author_name: "Ann", author_image_url: null }));
            await seed({ "users/a": { is_private: false } });
            assert.equal((await post({ author_name: "Ann" })).author_name, null);
            assert.deepEqual(await post({ author_name: null }), comment({ author_name: null }));
        });
    });

    describe("onUsernameReserved", () => {
        const reserve = (handle, uid) => created(fns.onUsernameReserved, `usernames/${handle}`, { user_id: uid }, { handle });
        test("keeps the username in use and the newest reservation, and nobody else's", async () => {
            await seed({ "users/a": { username: "ann" }, "usernames/bob": { user_id: "b" } });
            for (const handle of ["ann", "ann2", "ann3"]) await reserve(handle, "a");
            assert.equal(await exists("usernames/ann"), true);
            assert.equal(await exists("usernames/ann2"), false);
            assert.equal(await exists("usernames/ann3"), true);
            assert.equal(await exists("usernames/bob"), true);
        });
        test("someone choosing their first keeps only the last they tried", async () => {
            await seed({ "users/a": {} });
            for (const handle of ["one", "two"]) await reserve(handle, "a");
            assert.equal(await exists("usernames/one"), false);
            assert.equal(await exists("usernames/two"), true);
        });
    });

    describe("onChallengeMembersChanged", () => {
        const write = (data) => change(fns.onChallengeMembersChanged, "challenges/c1", (ref) => ref.set(data), { challengeId: "c1" });
        const lists = async () => {
            const { member_ids, invited_ids } = await read("challenges/c1");
            return [member_ids, invited_ids];
        };
        const people = { "users/o": { first_name: "Olu" }, "users/f": { following_ids: ["o"] }, "users/g": { following_ids: ["o"] }, "users/stranger": {} };
        const challenge = { owner_id: "o", member_ids: ["o"], title: "12 in 30", ends_at: new Date(Date.now() + HOUR) };
        test("someone put straight in is asked instead, and whoever doesn't follow the owner isn't", async () => {
            await seed(people);
            await write({ ...challenge, member_ids: ["o", "f", "stranger"] });
            assert.deepEqual(await lists(), [["o"], ["f"]]);
            await write({ ...challenge, invited_ids: ["f", "g", "stranger"] });
            assert.deepEqual(await lists(), [["o"], ["f", "g"]]);
        });
        test("a yes stands, and so does someone who was in it before people were asked", async () => {
            await seed({ ...people, "challenges/c1": { ...challenge, member_ids: ["o", "old"], invited_ids: ["f"] } });
            await write({ ...challenge, member_ids: ["o", "old", "f"], invited_ids: [] });
            assert.deepEqual(await lists(), [["o", "old", "f"], []]);
            assert.equal(await exists("users/f/notifications/challenge_invited_c1"), false);
        });
        test("asks each person once, and never the owner or a stranger", async () => {
            await seed(people);
            const asking = { ...challenge, invited_ids: ["f", "stranger"] };
            await write(asking);
            const asked = await read("users/f/notifications/challenge_invited_c1");
            assert.equal(asked.type, "challenge_invited");
            assert.equal(asked.actor_name, "Olu");
            assert.equal(asked.comment_text, undefined);
            assert.equal(asked.challenge_id, "c1");
            assert.equal(await exists("users/o/notifications/challenge_invited_c1"), false);
            assert.equal(await exists("users/stranger/notifications/challenge_invited_c1"), false);
            // Asked again: read already, and left that way.
            await seed({ "users/f/notifications/challenge_invited_c1": { ...asked, is_read: true } });
            await write({ ...challenge, invited_ids: [] });
            await write(asking);
            assert.equal((await read("users/f/notifications/challenge_invited_c1")).is_read, true);
        });
        test("says nothing about a challenge that is over", async () => {
            await seed(people);
            await write({ ...challenge, invited_ids: ["f"], ends_at: new Date(Date.now() - HOUR) });
            assert.equal(await exists("users/f/notifications/challenge_invited_c1"), false);
        });
    });

    describe("groups", () => {
        const write = (data) => change(fns.onGroupChanged, "groups/g1", (ref) => ref.set(data), { groupId: "g1" });
        const group = { id: "g1", owner_id: "o", name: "Garage Crew", member_ids: ["o"], invited_ids: [] };
        test("asks the owner's followers, but nobody with a block between them and someone in it", async () => {
            await seed({
                "users/o": { first_name: "Olu" }, "users/m": { blocked_user_ids: ["hated"] }, "users/f": { following_ids: ["o"] },
                "users/hated": { following_ids: ["o"] }, "users/hater": { following_ids: ["o"], blocked_user_ids: ["m"] }, "users/stranger": {},
                "groups/g1": { ...group, member_ids: ["o", "m"] },
            });
            await write({ ...group, member_ids: ["o", "m"], invited_ids: ["f", "hated", "hater", "stranger"] });
            assert.deepEqual((await read("groups/g1")).invited_ids, ["f"]);
            const asked = await read("users/f/notifications/group_invited_g1");
            assert.deepEqual([asked.type, asked.actor_name, asked.group_id], ["group_invited", "Olu", "g1"]);
            assert.equal(await exists("users/hated/notifications/group_invited_g1"), false);
        });
        test("a yes said before this ran doesn't get past a block, and an id that is none stops nothing", async () => {
            await seed({
                "users/o": {}, "users/m": { blocked_user_ids: ["hated"] }, "users/hated": { following_ids: ["o"] }, "users/f": { following_ids: ["o"] },
                "groups/g1": { ...group, member_ids: ["o", "m"] },
            });
            const before = await doc("groups/g1").get();
            await doc("groups/g1").set({ ...group, member_ids: ["o", "m"], invited_ids: ["hated", "f", "", "a/b", 7] });
            const after = await doc("groups/g1").get();
            await doc("groups/g1").update({ member_ids: ["o", "m", "hated", "f"], invited_ids: ["", "a/b", 7] });
            await run(fns.onGroupChanged, { data: fft.makeChange(before, after), params: { groupId: "g1" } });
            const { member_ids, invited_ids } = await read("groups/g1");
            assert.deepEqual([member_ids, invited_ids], [["o", "m", "f"], []]);
        });
        test("someone put straight in with an id that is none is asked all the same", async () => {
            await seed({ "users/o": {}, "users/f": { following_ids: ["o"] } });
            await write({ ...group, member_ids: ["o", "f", ""] });
            const { member_ids, invited_ids } = await read("groups/g1");
            assert.deepEqual([member_ids, invited_ids], [["o"], ["f"]]);
        });
        test("whoever leaves takes their week with them, and a deleted group leaves none", async () => {
            const weeks = { "groups/g1/weeks/o": { goal: 3 }, "groups/g1/weeks/m": { goal: 4 } };
            await seed({ "groups/g1": { ...group, member_ids: ["o", "m"] }, ...weeks });
            await write(group);
            assert.deepEqual([await exists("groups/g1/weeks/o"), await exists("groups/g1/weeks/m")], [true, false]);
            await change(fns.onGroupChanged, "groups/g1", (ref) => ref.delete(), { groupId: "g1" });
            assert.equal(await exists("groups/g1/weeks/o"), false);
        });
        test("a block ends every group the two share", async () => {
            await seed({
                "users/a": {}, "users/b": {},
                "groups/mine": { ...group, owner_id: "a", member_ids: ["a", "b", "c"] },
                "groups/theirs": { ...group, owner_id: "b", member_ids: ["b", "a"], invited_ids: ["c"] },
                "groups/asked": { ...group, owner_id: "b", member_ids: ["b"], invited_ids: ["a"] },
                "groups/other": { ...group, owner_id: "c", member_ids: ["c", "a"] },
                "groups/joining": { ...group, owner_id: "c", member_ids: ["c", "a"], invited_ids: ["b"] },
            });
            await change(fns.onUserBlockListChanged, "users/a", (ref) => ref.update({ blocked_user_ids: ["b"] }), { uid: "a" });
            const people = async (id) => { const doc = await read(`groups/${id}`); return [doc.member_ids, doc.invited_ids]; };
            assert.deepEqual(await people("mine"), [["a", "c"], []]);
            assert.deepEqual(await people("theirs"), [["b"], ["c"]]);
            assert.deepEqual(await people("asked"), [["b"], []]);
            assert.deepEqual(await people("other"), [["c", "a"], []]);
            assert.deepEqual(await people("joining"), [["c", "a"], []]);
        });
    });

    describe("sessionPage", () => {
        // An onRequest function is a plain (req, res) handler; this res records what it was sent.
        async function get(path) {
            const out = { status: 200, headers: {}, body: null };
            const res = {
                status(code) { out.status = code; return this; },
                set(key, value) { out.headers[key] = value; return this; },
                send(body) { out.body = body; return this; },
            };
            await fns.sessionPage({ method: "GET", path, headers: {} }, res);
            return out;
        }
        const start = new Date("2026-09-24T09:00:00Z");
        const session = (extra = {}) => ({
            author_id: "a", name: "Push Day", date_created: start, ended_at: new Date(start.getTime() + HOUR),
            exercises: [{ template_id: "bench", name: "Bench Press", tracking_mode: "weightReps",
                sets: [{ weight_kg: 100, reps: 5, isWarmup: false, completed_at: start }] }],
            ...extra,
        });

        test("renders a public session with its record against an earlier one", async () => {
            await seed({
                "users/a": { first_name: "Ann", is_private: false },
                "users/a/workout_sessions/s2": session(),
                "users/a/workout_sessions/s1": session({ date_created: new Date(start.getTime() - 24 * HOUR), ended_at: new Date(start.getTime() - 23 * HOUR),
                    exercises: [{ template_id: "bench", name: "Bench Press", tracking_mode: "weightReps", sets: [{ weight_kg: 90, reps: 5, isWarmup: false, completed_at: start }] }] }),
            });
            const out = await get("/s/a/s2");
            assert.equal(out.status, 200);
            assert.match(out.body, /Ann&#39;s Push Day on DialedIn/);
            assert.match(out.body, /<li>Bench Press 100 kg × 5<\/li>/);
            assert.match(out.headers["Cache-Control"], /max-age/);
        });

        test("reads the earlier workouts once, until the workout is edited", async () => {
            const earlier = session({ date_created: new Date(start.getTime() - 24 * HOUR), ended_at: new Date(start.getTime() - 23 * HOUR),
                exercises: [{ template_id: "bench", name: "Bench Press", tracking_mode: "weightReps", sets: [{ weight_kg: 90, reps: 5, isWarmup: false, completed_at: start }] }] });
            await seed({ "users/a": { first_name: "Ann" }, "users/a/workout_sessions/s2": session({ date_modified: start }), "users/a/workout_sessions/s1": earlier });
            assert.match((await get("/s/a/s2")).body, /Bench Press 100 kg × 5/);
            await doc("users/a/workout_sessions/s1").delete();
            assert.match((await get("/s/a/s2")).body, /Bench Press 100 kg × 5/);
            await doc("users/a/workout_sessions/s2").update({ date_modified: new Date() });
            assert.doesNotMatch((await get("/s/a/s2")).body, /Bench Press 100 kg × 5/);
        });

        test("answers the same 404 for a private author, a hidden session and a missing one", async () => {
            await seed({
                "users/p": { first_name: "Pat", is_private: true },
                "users/p/workout_sessions/s1": session({ author_id: "p" }),
                "users/a": { first_name: "Ann" },
                "users/a/workout_sessions/h": session({ hidden: true }),
            });
            const bodies = [];
            for (const path of ["/s/p/s1", "/s/a/h", "/s/a/missing", "/s/a"]) {
                const out = await get(path);
                assert.equal(out.status, 404, path);
                bodies.push(out.body);
            }
            assert.equal(new Set(bodies).size, 1);
            assert.doesNotMatch(bodies[0], /Pat|Push Day/);
        });
    });

    describe("Strava", () => {
        const calls = [];
        let replies;
        const realFetch = globalThis.fetch;
        const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
        before(() => {
            process.env.STRAVA_CLIENT_SECRET = "secret";
            // Only Strava is stubbed; the emulator reset in beforeEach still needs the real fetch.
            globalThis.fetch = async (url, init = {}) => {
                if (!String(url).includes("strava.com")) return realFetch(url, init);
                calls.push({ url: String(url), init });
                const reply = replies.find(([match]) => String(url).includes(match));
                return reply ? reply[1]() : json(500, {});
            };
        });
        after(() => { globalThis.fetch = realFetch; });
        beforeEach(() => { calls.length = 0; replies = []; });

        const future = () => Math.floor(Date.now() / 1000) + 3600;
        const connection = (over = {}) => ({
            client_id: "42", athlete_id: 7, access_token: "at", refresh_token: "rt", expires_at: future(),
            scope: "read,activity:write", athlete: { id: 7, firstname: "Ann", lastname: "Lee", profile: "" }, ...over,
        });
        const event = (path, data) => created(fns.onStravaEventCreated, path, data, { eventId: path.split("/")[1] });

        test("events about activities, and imports left in the queue, ask Strava for nothing and store nothing", async () => {
            await seed({ "strava_connections/u": connection() });
            await event("strava_events/e1", { type: "import", uid: "u" });
            await event("strava_events/e2", { type: "webhook", event: { object_type: "activity", aspect_type: "create", object_id: 1, owner_id: 7, updates: {} } });
            assert.deepEqual(calls, []);
            assert.equal(await exists("users/u/strava_activities/1"), false);
            assert.equal(await exists("strava_events/e1"), false);
            assert.equal(await exists("strava_events/e2"), false);
        });

        test("stravaWebhook queues a revoked connection and answers activity events without queueing them", async () => {
            process.env.STRAVA_WEBHOOK_VERIFY_TOKEN = "verify-me";
            const post = (body) => new Promise((resolve) => {
                const res = { status(code) { this.code = code; return this; }, send() { resolve(this.code); return this; } };
                fns.stravaWebhook({ method: "POST", query: {}, body, headers: {} }, res);
            });
            const queued = async () => (await db.collection("strava_events").get()).size;
            const revoked = (id) => post({ object_type: "athlete", aspect_type: "update", object_id: id, owner_id: id, updates: { authorized: "false" } });
            await seed({ "strava_connections/u": connection(), "strava_connections/v": connection({ athlete_id: 8, revocation_checked_at: new Date() }) });
            assert.equal(await post({ object_type: "activity", aspect_type: "create", object_id: 1, owner_id: 7 }), 200);
            assert.equal(await queued(), 0);
            assert.equal(await post({ object_type: "athlete", aspect_type: "update", object_id: 7, owner_id: 7, updates: { authorized: "false" } }), 200);
            assert.equal(await queued(), 1);
            // Nobody's athlete, and one checked within the hour, cost a read each and nothing else.
            assert.equal(await revoked(999), 200);
            assert.equal(await revoked(8), 200);
            assert.equal(await queued(), 1);
        });

        test("a repeated deauthorization does not refresh the token again within the hour", async () => {
            const deauth = { type: "webhook", event: { object_type: "athlete", aspect_type: "update", object_id: 7, owner_id: 7, updates: { authorized: "false" } } };
            await seed({ "strava_connections/u": connection() });
            replies = [["/oauth/token", () => json(200, { access_token: "at2", refresh_token: "rt2", expires_at: future() })]];
            await event("strava_events/e1", deauth);
            await event("strava_events/e2", deauth);
            assert.equal(calls.filter((call) => call.url.includes("/oauth/token")).length, 1);
        });

        test("a deauthorization is believed only when Strava refuses a refresh", async () => {
            const deauth = { type: "webhook", event: { object_type: "athlete", aspect_type: "update", object_id: 7, owner_id: 7, updates: { authorized: "false" } } };
            await seed({ "strava_connections/u": connection(), "users/u/strava_activities/1": { id: "1" } });
            replies = [["/oauth/token", () => json(200, { access_token: "at2", refresh_token: "rt2", expires_at: future() })]];
            await event("strava_events/e4", deauth);
            assert.equal((await read("strava_connections/u")).access_token, "at2");

            await doc("strava_connections/u").update({ revocation_checked_at: new Date(Date.now() - 2 * HOUR) });
            replies = [["/oauth/token", () => json(400, { message: "Bad Request" })]];
            await event("strava_events/e5", deauth);
            assert.equal(await exists("strava_connections/u"), false);
            assert.equal(await exists("users/u/strava_activities/1"), false);
        });

        test("stravaAccessToken refreshes an expiring token and stores the rotated pair", async () => {
            await seed({ "strava_connections/u": connection({ expires_at: 0 }) });
            replies = [["/oauth/token", () => json(200, { access_token: "at2", refresh_token: "rt2", expires_at: 99 })]];
            const out = await fns.stravaAccessToken.run({ data: {}, auth: { uid: "u" } });
            assert.deepEqual(out, { access_token: "at2", expires_at: 99 });
            assert.equal((await read("strava_connections/u")).refresh_token, "rt2");
            await assert.rejects(fns.stravaAccessToken.run({ data: {}, auth: { uid: "nobody" } }), { code: "not-found" });
        });

        test("stravaConnect migrates a refresh token, takes the athlete from another account and imports nothing", async () => {
            await seed({ "strava_connections/other": connection(), "users/other/strava_activities/1": { id: "1" } });
            replies = [
                ["/oauth/token", () => json(200, { access_token: "at3", refresh_token: "rt3", expires_at: 99 })],
                ["/athlete", () => json(200, { id: 7, firstname: "Ann", lastname: "Lee", profile: "p", city: "x" })],
            ];
            const out = await fns.stravaConnect.run({ data: { clientId: "42", refreshToken: "old" }, auth: { uid: "u" } });
            assert.deepEqual(out.athlete, { id: 7, firstname: "Ann", lastname: "Lee", profile: "p" });
            assert.equal((await read("strava_connections/u")).athlete_id, 7);
            assert.equal(await exists("strava_connections/other"), false);
            assert.equal(await exists("users/other/strava_activities/1"), false);
            assert.equal((await db.collection("strava_events").get()).size, 0);
        });

        test("stravaConnect refuses a code granted without the upload permission", async () => {
            replies = [["/oauth/token", () => json(200, { access_token: "a", refresh_token: "r", expires_at: 1, scope: "read", athlete: { id: 7 } })]];
            await assert.rejects(fns.stravaConnect.run({ data: { clientId: "42", code: "c" }, auth: { uid: "u" } }), { code: "failed-precondition" });
            assert.equal(await exists("strava_connections/u"), false);
        });

        test("stravaDisconnect revokes with the client credentials and forgets everything", async () => {
            await seed({ "strava_connections/u": connection(), "users/u/strava_activities/1": { id: "1" } });
            replies = [["/oauth/revoke", () => json(200, {})]];
            assert.deepEqual(await fns.stravaDisconnect.run({ data: {}, auth: { uid: "u" } }), {});
            const revoke = calls.find((c) => c.url.includes("/oauth/revoke"));
            assert.equal(revoke.init.headers.Authorization, `Basic ${Buffer.from("42:secret").toString("base64")}`);
            assert.equal(String(revoke.init.body), "token=rt");
            assert.equal(await exists("strava_connections/u"), false);
            assert.equal(await exists("users/u/strava_activities/1"), false);
            assert.deepEqual(await fns.stravaConnection.run({ data: {}, auth: { uid: "u" } }), { connected: false });
        });
    });

    describe("Coach", () => {
        const realFetch = globalThis.fetch;
        let entitlements;
        let rcCalls;
        let replies;
        let coach;
        before(async () => {
            process.env.REVENUECAT_SECRET_KEY = "sk_test";
            process.env.REVENUECAT_PROJECT_ID = "proj_test";
            coach = await import("./coach.js");
            // The model is stubbed: it streams two pieces and records what it was given.
            coach.coachRuntime.reply = async (args) => {
                replies.push(args);
                args.onChunk?.("Your bench ");
                args.onChunk?.("is going up.");
                return "Your bench is going up.";
            };
            globalThis.fetch = async (url, init = {}) => {
                if (!String(url).includes("revenuecat.com")) return realFetch(url, init);
                rcCalls.push(String(url));
                return entitlements();
            };
        });
        after(() => { globalThis.fetch = realFetch; });
        beforeEach(() => {
            rcCalls = [];
            replies = [];
            entitlements = () => new Response(JSON.stringify({ items: [{ entitlement_id: "premium" }] }), { status: 200 });
        });

        const consent = (over = {}) => ({ "users/u/private/settings": { timezone: "Europe/London", coach_consent: true, ...over } });
        const ask = (data, { stream = false, uid = "u", signal } = {}) => {
            const chunks = [];
            const out = fns.coachChat.run({ data, auth: { uid }, acceptsStreaming: stream }, { sendChunk: async (chunk) => { chunks.push(chunk); }, signal });
            return out.then((result) => ({ result, chunks }));
        };

        test("no consent, or consent withdrawn, is refused before anything else", async () => {
            await assert.rejects(ask({ message: "hi" }), (e) => e.code === "failed-precondition" && e.details?.reason === "consent");
            await seed(consent({ coach_consent: false, coach_consent_at: new Date() }));
            await assert.rejects(ask({ message: "hi" }), (e) => e.code === "failed-precondition" && e.details?.reason === "consent");
            assert.equal(rcCalls.length, 0);
            assert.equal(await exists("coach_usage/u"), false);
        });

        test("a customer RevenueCat does not know is not premium, and costs no message", async () => {
            await seed(consent());
            entitlements = () => new Response("{}", { status: 404 });
            await assert.rejects(ask({ message: "hi" }), (e) => e.code === "permission-denied" && e.details?.reason === "premium");
            assert.equal(rcCalls[0], "https://api.revenuecat.com/v2/projects/proj_test/customers/u/active_entitlements");
            assert.equal(await exists("coach_usage/u"), false);
            assert.equal(replies.length, 0);
        });

        test("a premium question streams, is answered and saved as a new chat", async () => {
            await seed(consent());
            const { result, chunks } = await ask({ message: "How is my bench going?", context: { kind: "exercise", id: "system-barbell-bench-press" } }, { stream: true, uid: "u" });
            assert.deepEqual(chunks, [{ text: "Your bench " }, { text: "is going up." }]);
            assert.equal(result.text, "Your bench is going up.");
            assert.equal(result.remainingToday, 49);
            const chat = await read(`users/u/coach_chats/${result.chatId}`);
            assert.equal(chat.title, "How is my bench going?");
            assert.equal(chat.context_kind, "exercise");
            assert.deepEqual(chat.messages.map((m) => m.role), ["user", "assistant"]);
            assert.equal(chat.messages[1].id, result.messageId);
            assert.deepEqual(replies[0].context, { kind: "exercise", id: "system-barbell-bench-press", date: null });
            assert.equal(replies[0].env.timeZone, "Europe/London");
            assert.deepEqual(replies[0].history, []);
            assert.equal((await read("coach_usage/u")).count, 1);
            // Without ui, no blocks are offered or stored.
            assert.equal(replies[0].blocks, null);
            assert.equal("blocks" in chat.messages[1], false);
        });

        test("with ui: 1, blocks stream as text-keyed chunks, are saved with the reply and read back as history", async () => {
            await seed(consent());
            const textOnly = coach.coachRuntime.reply;
            coach.coachRuntime.reply = async (args) => {
                replies.push(args);
                args.onChunk?.("Here is your week.");
                await args.blocks?.add({ kind: "follow_ups", questions: ["How is my squat going?"] }, { source: args.source, env: args.env, cache: new Map() });
                return "Here is your week.";
            };
            try {
                const { result, chunks } = await ask({ message: "How was my week?", ui: 1 }, { stream: true });
                assert.deepEqual(chunks.map((c) => Object.keys(c)), [["text"], ["text", "block"]]);
                const block = chunks[1].block;
                assert.equal(chunks[1].text, "");
                assert.equal(block.surfaceId, `${result.messageId}-0`);
                const reply = (await read(`users/u/coach_chats/${result.chatId}`)).messages[1];
                assert.deepEqual(reply.blocks, [{ surfaceId: block.surfaceId, kind: "follow_ups", as_of: block.asOf, fallback: block.fallback, messages: block.messages }]);

                await ask({ chatId: result.chatId, message: "And then?", ui: 1 });
                assert.equal(replies[1].history[1].content[0].text, "Here is your week.");
                assert.deepEqual(replies[1].shown, ["Suggested questions: How is my squat going?"]);
            } finally {
                coach.coachRuntime.reply = textOnly;
            }
        });

        test("a follow-up carries the conversation; someone else's chat is not found", async () => {
            await seed(consent());
            const first = (await ask({ message: "First question" })).result;
            const second = (await ask({ chatId: first.chatId, message: "And then?" })).result;
            assert.equal(second.chatId, first.chatId);
            assert.deepEqual(replies[1].history.map((m) => m.role), ["user", "model"]);
            assert.equal((await read(`users/u/coach_chats/${first.chatId}`)).messages.length, 4);
            assert.equal(second.remainingToday, 48);

            await seed({ "users/v/private/settings": { coach_consent: true } });
            await assert.rejects(ask({ chatId: first.chatId, message: "peek" }, { uid: "v" }), { code: "not-found" });
        });

        test("the daily limit is counted in the user's own day", async () => {
            const today = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/London" }).format(new Date());
            await seed({ ...consent(), "coach_usage/u": { day: today, count: coach.COACH_DAILY_LIMIT, recent: [] } });
            await assert.rejects(ask({ message: "one more" }), (e) => e.code === "resource-exhausted" && e.details?.reason === "quota" && e.details?.limit === 50);
            assert.equal(replies.length, 0);
            await seed({ "coach_usage/u": { day: "2000-01-01", count: coach.COACH_DAILY_LIMIT, recent: [] } });
            assert.equal((await ask({ message: "new day" })).result.remainingToday, 49);
        });

        test("RevenueCat down fails closed", async () => {
            await seed(consent());
            entitlements = () => new Response("{}", { status: 503 });
            await assert.rejects(ask({ message: "hi", }, { uid: "w" }), { code: "failed-precondition" });
            await seed({ "users/w/private/settings": { coach_consent: true } });
            await assert.rejects(ask({ message: "hi" }, { uid: "w" }), { code: "unavailable" });
        });

        // The stubbed model swapped for `reply` while `body` runs.
        const withReply = async (reply, body) => {
            const stub = coach.coachRuntime.reply;
            coach.coachRuntime.reply = async (args) => { replies.push(args); return reply(args); };
            try { await body(); } finally { coach.coachRuntime.reply = stub; }
        };
        const londonDay = (offsetDays = 0) => new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/London" }).format(new Date(Date.now() + offsetDays * 86_400_000));

        test("a day chat is made on its first message, keeps its day, and yesterday's is still open", async () => {
            await seed(consent());
            const today = londonDay();
            const first = (await ask({ chatId: today, message: "Morning" })).result;
            assert.equal(first.chatId, today);
            await ask({ chatId: today, message: "And now?" });
            const chat = await read(`users/u/coach_chats/${today}`);
            assert.equal(chat.day, today);
            assert.equal(chat.messages.length, 4);
            assert.equal(replies[1].history.length, 2);

            // Midnight on the server came first: yesterday's chat still takes the question.
            const yesterday = londonDay(-1);
            await ask({ chatId: yesterday, message: "Late one" });
            assert.equal((await read(`users/u/coach_chats/${yesterday}`)).day, yesterday);
            // A chat that is not a day chat carries no day.
            const plain = (await ask({ message: "No day" })).result;
            assert.equal("day" in (await read(`users/u/coach_chats/${plain.chatId}`)), false);
        });

        test("an older day is refused as past_day before the quota or the model", async () => {
            await seed(consent());
            await assert.rejects(ask({ chatId: londonDay(-3), message: "Too late" }), (e) => e.code === "failed-precondition" && e.details?.reason === "past_day");
            assert.equal(await exists("coach_usage/u"), false);
            assert.equal(replies.length, 0);
        });

        test("each tool streams a status chunk with its name only, and only to a streaming app", async () => {
            await seed(consent());
            await withReply(async (args) => {
                args.onTool?.("get_workout_history");
                args.onTool?.("show_block");
                args.onChunk?.("Done.");
                return "Done.";
            }, async () => {
                const { chunks } = await ask({ message: "My week?", ui: 1 }, { stream: true });
                assert.deepEqual(chunks, [
                    { text: "", status: { tool: "get_workout_history" } },
                    { text: "", status: { tool: "show_block" } },
                    { text: "Done." },
                ]);
                await ask({ message: "Again" });
                assert.equal(replies[1].onTool, null);
            });
        });

        test("stopping a reply aborts the model call and saves nothing; the message stays counted", async () => {
            await seed(consent());
            const app = new AbortController();
            await withReply(async (args) => {
                args.onChunk?.("Your ");
                app.abort(); // The app goes away mid-answer.
                if (args.abortSignal.aborted) throw new Error("aborted");
                return "Your answer.";
            }, async () => {
                await assert.rejects(ask({ chatId: londonDay(), message: "Stop me" }, { stream: true, signal: app.signal }), { code: "cancelled" });
            });
            assert.equal(replies.length, 1, "a stop is not retried");
            assert.equal(await exists(`users/u/coach_chats/${londonDay()}`), false);
            assert.equal((await read("coach_usage/u")).count, 1);
        });

        test("regenerate replaces the last answer to the same question, and is ignored for another", async () => {
            await seed(consent());
            const first = (await ask({ message: "How is my bench?" })).result;
            const again = (await ask({ chatId: first.chatId, message: "How is my bench?", regenerate: true })).result;
            assert.deepEqual(replies[1].history, []);
            let chat = await read(`users/u/coach_chats/${first.chatId}`);
            assert.deepEqual(chat.messages.map((m) => m.role), ["user", "assistant"]);
            assert.equal(chat.messages[1].id, again.messageId);

            await ask({ chatId: first.chatId, message: "Something else", regenerate: true });
            assert.equal(replies[2].history.length, 2);
            chat = await read(`users/u/coach_chats/${first.chatId}`);
            assert.deepEqual(chat.messages.map((m) => m.text), ["How is my bench?", "Your bench is going up.", "Something else", "Your bench is going up."]);
        });

        test("the dev project skips the premium check", async () => {
            await seed(consent());
            entitlements = () => new Response("{}", { status: 404 });
            const project = process.env.GCLOUD_PROJECT;
            process.env.GCLOUD_PROJECT = "compound-development";
            try {
                assert.equal((await ask({ message: "hi" })).result.text, "Your bench is going up.");
            } finally {
                process.env.GCLOUD_PROJECT = project;
            }
            assert.equal(rcCalls.length, 0);
        });
    });
});
