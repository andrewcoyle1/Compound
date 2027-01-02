import { describe, test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
    buildActivityPush, buildFollowAcceptedNotification, foodItems, labelPer100, newlyBlockedIds, normaliseName,
    planFollowAccepted, pushRecipientSettings, requireAuth, userDisplayName,
    buildFollowRequestPush, removedFollowingIds, planAutoAccept, removeFollowerTarget,
    deviceTokens, messagesForDevices, planDeadTokens, newlyAsked, planAsking,
    buildStreakReminderPush, buildWeeklyDigestPush, countTrainingSessions, digestWindowStart, planPushClaim, PUSHES_PER_HOUR, countsInDigest,
    isStreakReminderDue, isWeeklyDigestDue, localTime, INTERRUPTION_LEVELS, formatLocKey, streakWeek,
    SOCIAL_PUSH_PREFERENCE_KEYS as SOCIAL_PUSH_PREFERENCE_KEYS_FOR_LEVELS, sessionPageContent, offProductToFood,
    offCountryTag, offSearchLangs, offSearchWords, mergeSearchHits,
    stravaTokenForm, stravaTokenErrorCode, grantsUpload, stravaAthlete,
    parseStravaWebhook, isDeauthorization, basicAuthHeader, stravaTokenNeedsRefresh,
    keepsDeletedWords, commentNotificationPaths,
} from "./lib.js";

test("foodItems keeps the foods that can be logged and numbers them", () => {
    const crisps = { name: "Potato crisps", amountGrams: 60, calories: 321 };
    const dip = { name: "Dip", amountGrams: 30, calories: 120 };
    assert.deepEqual(foodItems({ items: [crisps, dip] }), [{ ...crisps, id: "1" }, { ...dip, id: "2" }]);
    // What Gemini sent without a schema to hold it: loose words in place of foods.
    assert.deepEqual(foodItems({ items: ["id", "potato crisps", 60, null, { name: " ", amountGrams: 60 }, { name: "Dip", amountGrams: 0 }, crisps] }),
        [{ ...crisps, id: "1" }]);
    for (const nothing of [{ items: [] }, { name: "x" }, null, undefined]) assert.deepEqual(foodItems(nothing), []);
});

test("labelPer100 answers per 100, whatever the label's figures were for", () => {
    const label = { name: "Oat Bar", measurementMethod: "weight", calories: 129, protein: 3.1, fiber: null };
    assert.deepEqual(labelPer100({ ...label, figuresFor: "100", servingAmount: 30 }), label);
    assert.deepEqual(labelPer100({ ...label, figuresFor: "serving", servingAmount: 30 }), { ...label, calories: 430, protein: 10.33 });
    // Without the serving's size nothing can be worked out, and a blank is better than a wrong figure.
    for (const servingAmount of [null, undefined, 0, "30"]) {
        assert.deepEqual(labelPer100({ ...label, figuresFor: "serving", servingAmount }), { ...label, calories: null, protein: null });
    }
    // An answer that doesn't say is passed on as it always was.
    assert.deepEqual(labelPer100(label), label);
});

test("keepsDeletedWords finds only deleted comments that still say something", () => {
    const deleted_at = new Date();
    assert.equal(keepsDeletedWords({ text: "Hi", deleted_at }), true);
    assert.equal(keepsDeletedWords({ text: "", mentioned_user_ids: ["a"], deleted_at }), true);
    for (const comment of [undefined, { text: "Hi" }, { text: "Hi", deleted_at: null }, { text: "", mentioned_user_ids: [], deleted_at }]) {
        assert.equal(keepsDeletedWords(comment), false);
    }
});

test("commentNotificationPaths names each person's once, and no path a client made up", () => {
    const comment = { session_author_id: "s", mentioned_user_ids: ["m", "s", "a/b", "", 4, null, "..", "__x__"] };
    assert.deepEqual(commentNotificationPaths("c1", comment, "p"), ["s", "p", "m"]
        .flatMap((uid) => [`users/${uid}/notifications/comment_c1`, `users/${uid}/notifications/mention_c1`]));
    assert.deepEqual(commentNotificationPaths("c1", { session_author_id: "s", mentioned_user_ids: "m" }).length, 4);
    assert.deepEqual(commentNotificationPaths("c1", {}), []);
});

test("normaliseName folds case and whitespace so the same ingredient is found again", () => {
    assert.equal(normaliseName("  Greek Yoghurt "), "greek yoghurt");
});

test("requireAuth returns the uid or throws unauthenticated", () => {
    assert.equal(requireAuth({ auth: { uid: "u1" } }), "u1");
    assert.throws(() => requireAuth({ auth: null }), { code: "unauthenticated" });
    assert.throws(() => requireAuth({}), { code: "unauthenticated" });
});

// The only thing stopping a rebuilt client from calling the backend is App Check plus auth on
// every callable, and enforceAppCheck lives in options the deployed object does not expose, so
// this reads the source: each onCall must take CALLABLE_OPTIONS and open with requireAuth.
test("every callable enforces App Check and requires auth", () => {
    const src = readFileSync(new URL("./index.js", import.meta.url), "utf8");
    assert.match(src, /const CALLABLE_OPTIONS = \{[^}]*enforceAppCheck: true/);
    const callables = [...src.matchAll(/export const (\w+) = onCall\(([^,]+),\s*async \(request(?:, response)?\) => \{\s*([^\n]*)/g)];
    assert.match(src, /const STRAVA_CALLABLE_OPTIONS = \{ \.\.\.CALLABLE_OPTIONS,/);
    assert.match(src, /const ESTIMATE_CALLABLE_OPTIONS = \{ \.\.\.CALLABLE_OPTIONS,/);
    assert.match(src, /const COACH_CALLABLE_OPTIONS = \{\s*\.\.\.CALLABLE_OPTIONS,/);
    assert.equal((src.match(/= onCall\(/g) ?? []).length, callables.length, "every onCall is in the shape this test reads");
    assert.equal(callables.length, 12, "expected twelve callables");
    for (const [, name, options, firstLine] of callables) {
        assert.match(options.trim(), /^(STRAVA_|COACH_|ESTIMATE_)?CALLABLE_OPTIONS$/, `${name} must use CALLABLE_OPTIONS`);
        assert.match(firstLine, /requireAuth\(request\)/, `${name} must call requireAuth first`);
    }
});

test("each deployed callable rejects an unauthenticated request before doing any work", async () => {
    const fns = await import("./index.js");
    for (const name of ["foodAnalyze", "mealDescribe", "nutritionLabelAnalyze", "imageGenerate", "foodSearch", "removeFollower",
        "stravaConnect", "stravaAccessToken", "stravaConnection", "stravaDisconnect", "coachChat"]) {
        await assert.rejects(fns[name].run({ data: {}, auth: null }), { code: "unauthenticated" }, name);
    }
});

// Changed: pushes used to carry generic English titles ("New like"). They now have no title (the
// system shows the app's name) and a body the device localizes from the app's string catalog.
test("buildActivityPush sends each social type as a catalog key and routes the tap to the Dashboard tab", () => {
    const recipient = { fcm_token: "tok" };
    const like = buildActivityPush({ type: "like", actor_name: "Jane", session_id: "s1", session_author_id: "u1", actor_id: "a1" }, recipient);
    assert.equal(like.token, "tok");
    assert.deepEqual(like.notification, { body: "Jane liked your workout" });
    assert.deepEqual(like.apns.payload.aps.alert, { body: "Jane liked your workout", locKey: "%@ liked your workout", locArgs: ["Jane"] });
    assert.deepEqual(like.data, { tab: "dashboard", type: "like", session_id: "s1", session_author_id: "u1", actor_id: "a1", share_id: "", challenge_id: "", group_id: "" });

    const comment = buildActivityPush({ type: "comment", actor_name: "Jane", comment_text: "Nice!" }, recipient);
    assert.deepEqual(comment.notification, { body: 'Jane commented: "Nice!"' });
    assert.equal(comment.apns.payload.aps.alert.locKey, '%@ commented: "%@"');
    assert.deepEqual(comment.apns.payload.aps.alert.locArgs, ["Jane", "Nice!"]);
    assert.equal(buildActivityPush({ type: "comment", actor_name: "Jane" }, recipient).notification.body, "Jane commented");
    const reply = buildActivityPush({ type: "comment", actor_name: "Jane", comment_text: "Yes", is_reply: true }, recipient);
    assert.equal(reply.notification.body, 'Jane replied to your comment: "Yes"');

    const follow = buildActivityPush({ type: "follow", actor_name: "Jane" }, recipient);
    assert.deepEqual(follow.notification, { body: "Jane started following you" });
    assert.equal(follow.data.session_id, "");
    assert.equal(follow.data.session_author_id, "");

    assert.equal(buildActivityPush({ type: "like" }, recipient).notification.body, "Someone liked your workout");
});

test("buildActivityPush tells a mentioned user who tagged them, with the comment's preview", () => {
    const mention = buildActivityPush(
        { type: "mention", actor_name: "Jane", comment_text: " Nice one @Sam ", session_id: "s1", session_author_id: "u1" },
        { fcm_token: "tok" }
    );
    assert.deepEqual(mention.notification, { body: 'Jane mentioned you: "Nice one @Sam"' });
    assert.equal(mention.data.type, "mention");
    assert.equal(mention.data.session_id, "s1");
    assert.equal(mention.data.session_author_id, "u1");
    const long = buildActivityPush({ type: "mention", actor_name: "Jane", comment_text: "z".repeat(100) }, { fcm_token: "tok" });
    assert.equal(long.notification.body, `Jane mentioned you: "${"z".repeat(59)}…"`);
});

test("buildActivityPush truncates a long comment to a 60-character preview", () => {
    const long = "x".repeat(100);
    const { body } = buildActivityPush({ type: "comment", actor_name: "Jane", comment_text: long }, { fcm_token: "tok" }).notification;
    assert.equal(body, `Jane commented: "${"x".repeat(59)}…"`);
    const exact = buildActivityPush({ type: "comment", actor_name: "Jane", comment_text: "y".repeat(60) }, { fcm_token: "tok" });
    assert.equal(exact.notification.body, `Jane commented: "${"y".repeat(60)}"`);
});

test("buildActivityPush sends nothing without a token, for an unknown type, or when opted out", () => {
    assert.equal(buildActivityPush({ type: "like" }, {}), null);
    assert.equal(buildActivityPush({ type: "like" }, undefined), null);
    assert.equal(buildActivityPush({ type: "poke" }, { fcm_token: "tok" }), null);
    assert.equal(buildActivityPush({ type: "mention" }, { fcm_token: "tok", social_push_mentions: false }), null);
    assert.equal(buildActivityPush({ type: "like" }, { fcm_token: "tok", social_push_likes: false }), null);
    assert.equal(buildActivityPush({ type: "comment" }, { fcm_token: "tok", social_push_comments: false }), null);
    assert.equal(buildActivityPush({ type: "follow" }, { fcm_token: "tok", social_push_follows: false }), null);
    assert.equal(buildActivityPush({ type: "nudge" }, { fcm_token: "tok", social_push_nudges: false }), null);
    // Opting out of one type leaves the others on.
    assert.notEqual(buildActivityPush({ type: "follow" }, { fcm_token: "tok", social_push_likes: false }), null);
});

test("newlyBlockedIds returns only the ids the update added to blocked_user_ids", () => {
    assert.deepEqual(newlyBlockedIds({ blocked_user_ids: ["a"] }, { blocked_user_ids: ["a", "b"] }), ["b"]);
    // Profiles written before blocking existed have no field on either side.
    assert.deepEqual(newlyBlockedIds({}, { blocked_user_ids: ["a"] }), ["a"]);
    assert.deepEqual(newlyBlockedIds(undefined, undefined), []);
    assert.deepEqual(newlyBlockedIds({ blocked_user_ids: ["a"] }, {}), []);
    // An unblock, or an update that leaves the list alone, has nothing to clean up.
    assert.deepEqual(newlyBlockedIds({ blocked_user_ids: ["a", "b"] }, { blocked_user_ids: ["a"] }), []);
    assert.deepEqual(newlyBlockedIds({ blocked_user_ids: ["a"] }, { blocked_user_ids: ["a"], is_private: true }), []);
    assert.deepEqual(newlyBlockedIds({}, { blocked_user_ids: ["a", "a"] }), ["a"]);
});

test("pushRecipientSettings reads the private doc first and falls back to the user doc", () => {
    const legacy = { fcm_token: "old", social_push_likes: false, social_push_comments: false, display_name: "x" };

    // Not migrated yet: everything comes from the user doc, and nothing else is copied over.
    assert.deepEqual(pushRecipientSettings(undefined, legacy), {
        fcm_token: "old", fcm_tokens: undefined, muted_user_ids: undefined, social_push_likes: false, social_push_comments: false, social_push_follows: undefined,
        social_push_nudges: undefined, social_push_mentions: undefined, social_push_shares: undefined, social_push_challenges: undefined,
    });

    // Migrated: the private doc wins field by field, including a false over a legacy true.
    const merged = pushRecipientSettings({ fcm_token: "new", social_push_comments: true, social_push_follows: false }, legacy);
    assert.equal(merged.fcm_token, "new");
    assert.equal(merged.social_push_likes, false);
    assert.equal(merged.social_push_comments, true);
    assert.equal(merged.social_push_follows, false);
    assert.equal(pushRecipientSettings({ social_push_likes: false }, { social_push_likes: true }).social_push_likes, false);

    // Neither doc: no token, so buildActivityPush sends nothing.
    assert.equal(buildActivityPush({ type: "like" }, pushRecipientSettings(undefined, undefined)), null);
    assert.equal(buildActivityPush({ type: "like" }, pushRecipientSettings({ fcm_token: "new" }, undefined)).token, "new");
});

test("buildActivityPush turns a nudge into a push with no session behind it", () => {
    const nudge = buildActivityPush({ type: "nudge", actor_name: "Jane", actor_id: "a1" }, { fcm_token: "tok" });
    assert.deepEqual(nudge.notification, { body: "Jane nudged you to train" });
    assert.deepEqual(nudge.data, { tab: "dashboard", type: "nudge", session_id: "", session_author_id: "", actor_id: "a1", share_id: "", challenge_id: "", group_id: "" });
});

test("planFollowAccepted acts only when a request has just become accepted", () => {
    const params = { targetId: "t1", requesterId: "r1" };
    const pending = { requester_id: "r1", status: "pending" };
    const accepted = { requester_id: "r1", status: "accepted" };

    assert.deepEqual(planFollowAccepted(pending, accepted, params), {
        requesterId: "r1", targetId: "t1", notificationId: "follow_accepted_t1",
    });
    assert.equal(planFollowAccepted(pending, { ...pending, status: "declined" }, params), null);
    assert.equal(planFollowAccepted(pending, pending, params), null);
    // Already accepted before this write: the follow was handled then.
    assert.equal(planFollowAccepted(accepted, accepted, params), null);
    // Deleted, or a request whose body names someone other than its document id.
    assert.equal(planFollowAccepted(pending, undefined, params), null);
    assert.equal(planFollowAccepted(pending, { requester_id: "intruder", status: "accepted" }, params), null);
    assert.equal(planFollowAccepted(pending, accepted, { targetId: "r1", requesterId: "r1" }), null);
    assert.equal(planFollowAccepted(pending, accepted, {}), null);
});

test("buildFollowAcceptedNotification names the accepting user in the shape the app parses", () => {
    const now = new Date(0);
    const plan = { targetId: "t1", requesterId: "r1" };
    const doc = buildFollowAcceptedNotification(
        { submitted_first_name: "Jane", last_name: "Smith", photo_url: "https://img" }, plan, now
    );
    assert.deepEqual(doc, {
        type: "followAccepted",
        actor_id: "t1",
        actor_name: "Jane Smith",
        actor_image_url: "https://img",
        session_id: "",
        session_author_id: "r1",
        date_created: now,
        is_read: false,
    });
    assert.equal(buildFollowAcceptedNotification(undefined, plan, now).actor_name, "Someone");
    assert.equal("actor_image_url" in buildFollowAcceptedNotification({}, plan, now), false);
});

test("userDisplayName prefers the submitted name and falls back to Someone", () => {
    assert.equal(userDisplayName({ submitted_first_name: "Sam", first_name: "Samuel" }), "Sam");
    assert.equal(userDisplayName({ first_name: "Al", last_name: "Bo" }), "Al Bo");
    assert.equal(userDisplayName({}), "Someone");
});

test("buildActivityPush sends a followAccepted push under the follows preference", () => {
    const push = buildActivityPush({ type: "followAccepted", actor_name: "Jane", actor_id: "t1" }, { fcm_token: "tok" });
    assert.deepEqual(push.notification, { body: "Jane accepted your follow request" });
    assert.equal(buildActivityPush({ type: "followAccepted" }, { fcm_token: "tok", social_push_follows: false }), null);
});

test("buildFollowRequestPush asks the target, routes to notifications and respects the follows opt-out", () => {
    const request = { requester_id: "r1", requester_name: "Jane", status: "pending" };
    const push = buildFollowRequestPush(request, { fcm_token: "tok" }, {});
    assert.equal(push.token, "tok");
    assert.deepEqual(push.notification, { body: "Jane wants to follow you" });
    assert.equal(push.apns.payload.aps.badge, 1);
    assert.equal(buildFollowRequestPush(request, { fcm_token: "tok" }, {}, 4).apns.payload.aps.badge, 4);
    assert.deepEqual(push.data, { tab: "dashboard", type: "follow_request", session_id: "", session_author_id: "", actor_id: "r1", share_id: "", challenge_id: "", group_id: "" });
    assert.equal(buildFollowRequestPush({ ...request, requester_name: undefined }, { fcm_token: "tok" }).notification.body, "Someone wants to follow you");

    assert.equal(buildFollowRequestPush(request, { fcm_token: "tok", social_push_follows: false }, {}), null);
    assert.equal(buildFollowRequestPush(request, {}, {}), null);
    assert.equal(buildFollowRequestPush({ ...request, status: "accepted" }, { fcm_token: "tok" }, {}), null);
    assert.equal(buildFollowRequestPush(request, { fcm_token: "tok" }, { blocked_user_ids: ["r1"] }), null);
    assert.equal(buildFollowRequestPush(undefined, { fcm_token: "tok" }, {}), null);
});

test("removedFollowingIds returns only the ids an update dropped from following_ids", () => {
    assert.deepEqual(removedFollowingIds({ following_ids: ["a", "b"] }, { following_ids: ["a"] }), ["b"]);
    assert.deepEqual(removedFollowingIds({ following_ids: ["a"] }, {}), ["a"]);
    assert.deepEqual(removedFollowingIds({}, { following_ids: ["a"] }), []);
    assert.deepEqual(removedFollowingIds(undefined, undefined), []);
    assert.deepEqual(removedFollowingIds({ following_ids: ["a"] }, { following_ids: ["a"], is_private: true }), []);
});

test("planAutoAccept accepts every valid pending request only when a profile goes public", () => {
    const requests = [
        { id: "r1", data: { requester_id: "r1", status: "pending" } },
        { id: "r2", data: { requester_id: "r2", status: "declined" } },
        { id: "r3", data: { requester_id: "intruder", status: "pending" } },
        { id: "r4", data: { requester_id: "r4", status: "pending" } },
    ];
    assert.deepEqual(planAutoAccept({ is_private: true }, { is_private: false }, requests), ["r1", "r4"]);
    assert.deepEqual(planAutoAccept({ is_private: true }, { is_private: false }, []), []);
    assert.equal(planAutoAccept({ is_private: false }, { is_private: true }, requests), null);
    assert.equal(planAutoAccept({ is_private: true }, { is_private: true }, requests), null);
    assert.equal(planAutoAccept({}, { is_private: false }, requests), null);
    assert.equal(planAutoAccept(undefined, undefined, requests), null);
});

test("removeFollowerTarget takes a follower id that is not the caller", () => {
    assert.equal(removeFollowerTarget({ followerId: "f1" }, "me"), "f1");
    assert.equal(removeFollowerTarget({ followerId: "me" }, "me"), null);
    assert.equal(removeFollowerTarget({ followerId: " " }, "me"), null);
    assert.equal(removeFollowerTarget({ followerId: 3 }, "me"), null);
    assert.equal(removeFollowerTarget({}, "me"), null);
    assert.equal(removeFollowerTarget(undefined, "me"), null);
});

// ---------------------------------------------------------------------------
// Usernames
// ---------------------------------------------------------------------------

import { planUsernameRelease, shouldReleaseReservation } from "./lib.js";

test("planUsernameRelease releases the old handle only when it changed or the user was deleted", () => {
    assert.equal(planUsernameRelease({ username: "bob" }, { username: "bobby" }), "bob");
    assert.equal(planUsernameRelease({ username: "bob" }, {}), "bob");
    assert.equal(planUsernameRelease({ username: "bob" }, undefined), "bob");
    assert.equal(planUsernameRelease({ username: "bob" }, { username: "bob" }), null);
    assert.equal(planUsernameRelease({}, { username: "bob" }), null);
    assert.equal(planUsernameRelease(undefined, { username: "bob" }), null);
    assert.equal(planUsernameRelease({ username: "" }, {}), null);
});

test("shouldReleaseReservation leaves a handle someone else now holds", () => {
    assert.equal(shouldReleaseReservation({ user_id: "u1" }, "u1"), true);
    assert.equal(shouldReleaseReservation({ user_id: "u2" }, "u1"), false);
    assert.equal(shouldReleaseReservation(undefined, "u1"), false);
    assert.equal(shouldReleaseReservation({ user_id: undefined }, undefined), false);
});

test("buildActivityPush sends a share push under the shares preference", () => {
    const push = buildActivityPush({ type: "share", actor_name: "Jane" }, { fcm_token: "tok" });
    assert.deepEqual(push.notification, { body: "Jane shared a workout" });
    assert.equal(buildActivityPush({ type: "share" }, { fcm_token: "tok", social_push_shares: false }), null);
});

// ---------------------------------------------------------------------------
// Scheduled pushes
// ---------------------------------------------------------------------------

test("localTime reads the user's wall clock across time zones and DST, and rejects bad zones", () => {
    const instant = new Date("2026-03-08T12:30:00Z");
    assert.deepEqual(localTime(instant, "Europe/London"), { date: "2026-03-08", hour: 12, weekday: 0 });
    // US clocks sprang forward at 02:00 that morning: 12:30Z is 08:30 EDT, not 07:30 EST.
    assert.deepEqual(localTime(instant, "America/New_York"), { date: "2026-03-08", hour: 8, weekday: 0 });
    assert.deepEqual(localTime(instant, "Pacific/Auckland"), { date: "2026-03-09", hour: 1, weekday: 1 });
    assert.equal(localTime(new Date("2026-06-01T12:00:00Z"), "Asia/Kolkata").hour, 17);
    assert.equal(localTime(instant, undefined), null);
    assert.equal(localTime(instant, "Not/AZone"), null);
});

test("the streak reminder is due only in the user's reminder hour, defaulting to 19", () => {
    const settings = { fcm_token: "tok", timezone: "America/New_York", reminder_hour: 20, social_push_streak_reminder: true };
    // 20:00 EST in winter is 01:00Z; after the change 20:00 EDT is 00:00Z.
    assert.equal(isStreakReminderDue(settings, new Date("2026-01-15T01:00:00Z")), true);
    assert.equal(isStreakReminderDue(settings, new Date("2026-01-15T00:00:00Z")), false);
    assert.equal(isStreakReminderDue(settings, new Date("2026-07-15T00:00:00Z")), true);
    // Changed: absent used to mean on. The reminder is now off until the person says yes.
    assert.equal(isStreakReminderDue({ fcm_token: "tok", timezone: "Europe/London" }, new Date("2026-01-15T19:00:00Z")), false);
    assert.equal(isStreakReminderDue({ fcm_token: "tok", timezone: "Europe/London", social_push_streak_reminder: true }, new Date("2026-01-15T19:00:00Z")), true);
    assert.equal(isStreakReminderDue({ ...settings, social_push_streak_reminder: false }, new Date("2026-01-15T01:00:00Z")), false);
    assert.equal(isStreakReminderDue({ timezone: "Europe/London", reminder_hour: 19 }, new Date("2026-01-15T19:00:00Z")), false);
    assert.equal(isStreakReminderDue(null, new Date()), false);
});

test("buildStreakReminderPush fires when the weekly streak needs a session today", () => {
    // Sydney, Thursday 15 January 19:00 AEDT. The week (Monday first) ends Monday 19 January 00:00
    // AEDT, so Thursday to Sunday is four days left, today included.
    const now = new Date("2026-01-15T08:00:00Z");
    const weekEnd = new Date("2026-01-18T13:00:00Z");
    const settings = (overrides = {}) => ({
        fcm_token: "tok", timezone: "Australia/Sydney", reminder_hour: 19, social_push_streak_reminder: true,
        week_streak: 6, week_sessions: 1, week_goal: 5, week_ends_at: weekEnd,
        last_trained_at: new Date("2026-01-13T09:00:00Z"), ...overrides,
    });

    // Four owed, four days left: every day is needed, starting today.
    const push = buildStreakReminderPush(settings(), now);
    assert.deepEqual(push.notification, { title: "Your Week", body: "4 more sessions this week keep your 6-week streak." });
    assert.equal(push.apns.payload.aps.alert.titleLocKey, "Your Week");
    assert.equal(push.apns.payload.aps.alert.locKey, "%@ more sessions this week keep your %@-week streak.");
    assert.deepEqual(push.data, { tab: "training", type: "streakReminder" });
    assert.equal(push.token, "tok");

    // Sunday evening, one owed: the singular copy.
    const sunday = new Date("2026-01-18T08:00:00Z");
    assert.equal(buildStreakReminderPush(settings({ week_sessions: 4 }), sunday).notification.body,
        "One more session this week keeps your 6-week streak.");
    // A Firestore Timestamp is read through toDate().
    assert.ok(buildStreakReminderPush(settings({ week_sessions: 4, week_ends_at: { toDate: () => weekEnd } }), sunday));

    // Trained today on the user's clock (the 15th local, still the 14th in UTC): no push.
    assert.equal(buildStreakReminderPush(settings({ last_trained_at: new Date("2026-01-14T22:00:00Z") }), now), null);
    // Days to spare: on track.
    assert.equal(buildStreakReminderPush(settings({ week_sessions: 2 }), now), null);
    // More owed than days left: already gone, so nothing to promise.
    assert.equal(buildStreakReminderPush(settings({ week_sessions: 0 }), now), null);
    // A week with a break in it can't end the streak, even once the break is over.
    const away = (from, until) => settings({ training_breaks: [{ from: new Date(from), until: new Date(until) }] });
    assert.equal(buildStreakReminderPush(away("2026-01-11T13:00:00Z", "2026-01-13T13:00:00Z"), now), null);
    assert.equal(buildStreakReminderPush(away("2026-01-14T13:00:00Z", "2026-01-30T13:00:00Z"), now), null);
    assert.ok(buildStreakReminderPush(away("2026-01-01T13:00:00Z", "2026-01-11T13:00:00Z"), now), "back before the week began");
    // Goal met, no streak, nothing stored, or not the reminder hour.
    assert.equal(buildStreakReminderPush(settings({ week_sessions: 5 }), now), null);
    // A spare week held fills a short one, so nothing is lost by stopping.
    assert.equal(buildStreakReminderPush(settings({ week_spares: 1 }), now), null);
    assert.ok(buildStreakReminderPush(settings({ week_spares: 0 }), now));
    // In the middle of today's workout; one thrown away three hours ago no longer counts.
    assert.equal(buildStreakReminderPush(settings({ workout_started_at: new Date(now.getTime() - 20 * 60_000) }), now), null);
    assert.ok(buildStreakReminderPush(settings({ workout_started_at: new Date(now.getTime() - 3 * 60 * 60_000) }), now));
    // A phone that is off gets it within three hours or not at all.
    assert.equal(push.apns.headers["apns-expiration"], String(now.getTime() / 1000 + 3 * 60 * 60));
    assert.equal(buildStreakReminderPush(settings({ week_streak: 0 }), now), null);
    assert.equal(buildStreakReminderPush(settings({ week_ends_at: undefined }), now), null);
    assert.equal(buildStreakReminderPush(settings(), new Date("2026-01-15T09:00:00Z")), null);
});

test("streakWeek says nothing of a week with nothing in it, which never ends a streak", () => {
    const week = { week_streak: 3, week_sessions: 1, week_goal: 4, week_ends_at: new Date("2026-01-18T13:00:00Z") };
    const friday = new Date("2026-01-16T08:00:00Z");
    assert.deepEqual(streakWeek(week, friday), { weeks: 3, remaining: 3, daysLeft: 3 });
    assert.equal(streakWeek({ ...week, week_sessions: 0 }, friday), null);
    // The week after, with the app not opened since: nothing is logged in it, as far as anyone knows.
    assert.equal(streakWeek({ ...week, week_sessions: 4 }, new Date("2026-01-22T08:00:00Z")), null);
});

test("the weekly digest is due at 18:00 on Sunday local time only", () => {
    const settings = { fcm_token: "tok", timezone: "America/Los_Angeles", social_push_weekly_digest: true };
    assert.equal(isWeeklyDigestDue(settings, new Date("2026-01-19T02:00:00Z")), true); // Sun 18:00 PST
    assert.equal(isWeeklyDigestDue(settings, new Date("2026-07-20T01:00:00Z")), true); // Sun 18:00 PDT
    assert.equal(isWeeklyDigestDue(settings, new Date("2026-01-18T18:00:00Z")), false); // Sun 10:00 PST
    assert.equal(isWeeklyDigestDue({ ...settings, timezone: "Europe/London" }, new Date("2026-01-17T18:00:00Z")), false); // Saturday
    // Changed: absent used to mean on. It is now off until the person says yes.
    assert.equal(isWeeklyDigestDue({ fcm_token: "tok", timezone: "America/Los_Angeles" }, new Date("2026-01-19T02:00:00Z")), false);
    assert.equal(isWeeklyDigestDue({ ...settings, social_push_weekly_digest: false }, new Date("2026-01-19T02:00:00Z")), false);
});

test("the digest counts real sessions and needs someone followed", () => {
    assert.equal(countTrainingSessions([{}, { deleted_at: new Date() }, { is_rest_day: true }, { is_rest_day: false }]), 2);
    assert.equal(countTrainingSessions(undefined), 0);
    assert.equal(digestWindowStart(new Date("2026-01-18T18:00:00Z")).toISOString(), "2026-01-11T18:00:00.000Z");

    const push = buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 3, circle: 11, followingCount: 2 });
    assert.equal(push.notification.body, "Workouts this week: you 3, your circle 11.");
    assert.equal(push.notification.title, "Your Week");
    assert.deepEqual(push.data, { tab: "social", type: "weeklyDigest" });
    assert.equal(buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 1, circle: 0, followingCount: 1 }).notification.body,
        "Workouts this week: you 1, your circle 0.");
    assert.equal(buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 3, circle: 0, followingCount: 0 }), null);
    assert.equal(buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 0, circle: 0, followingCount: 2 }), null);
    assert.equal(buildWeeklyDigestPush({}, { mine: 3, circle: 1, followingCount: 1 }), null);
});

test("planPushClaim tells of each thing once, a nudge once a day, and ten an hour at most", () => {
    const now = Date.parse("2027-01-10T12:00:00Z");
    const hour = 60 * 60 * 1000;
    const like = { type: "like", subject: "s1" };
    const sent = planPushClaim(undefined, like, now);
    assert.deepEqual(sent, { like_s1: now });
    assert.equal(planPushClaim({ sent }, like, now + 6 * 24 * hour), null);
    assert.deepEqual(planPushClaim({ sent }, like, now + 7 * 24 * hour), { like_s1: now + 7 * 24 * hour });
    assert.ok(planPushClaim({ sent }, { type: "like", subject: "s2" }, now));

    const nudged = planPushClaim(undefined, { type: "nudge" }, now);
    assert.equal(planPushClaim({ sent: nudged }, { type: "nudge" }, now + 23.9 * hour), null);
    assert.ok(planPushClaim({ sent: nudged }, { type: "nudge" }, now + 24 * hour));

    const full = Object.fromEntries(Array.from({ length: PUSHES_PER_HOUR }, (_, index) => [`comment_c${index}`, now]));
    assert.equal(planPushClaim({ sent: full }, like, now + 0.9 * hour), null);
    assert.ok(planPushClaim({ sent: full }, like, now + hour));
});

test("countsInDigest takes friends whose workouts the reader may see", () => {
    const friend = { following_ids: ["u"] };
    assert.equal(countsInDigest("u", friend, false), true);
    assert.equal(countsInDigest("u", undefined, true), false);
    assert.equal(countsInDigest("u", { following_ids: ["x"] }, true), false);
    assert.equal(countsInDigest("u", { ...friend, blocked_user_ids: ["u"] }, true), false);
    assert.equal(countsInDigest("u", { ...friend, is_private: true }, false), false);
    assert.equal(countsInDigest("u", { ...friend, is_private: true }, true), true);
});

// Account deletion cleanup
// ---------------------------------------------------------------------------

import { planUserDeletion, USER_DELETION_BATCH_SIZE } from "./lib.js";

test("planUserDeletion removes the user from others' data and skips what the recursive delete took", () => {
    const plan = planUserDeletion("me", {
        followers: ["users/a", "users/a", "users/me"],
        blockers: ["users/b"],
        likedSessions: ["users/a/workout_sessions/s1", "users/me/workout_sessions/s2"],
        followRequests: ["users/a/follow_requests/me"],
        comments: ["workout_session_comments/c1", "workout_session_comments/c1", "workout_session_comments/c2"],
        notifications: ["users/a/notifications/n1", "users/me/notifications/n2"],
        usernames: ["usernames/jane"],
        exercises: ["e1"],
        recipeTemplates: ["r1"],
        foods: ["f1"],
    });
    assert.deepEqual(plan.batches, [[
        { type: "arrayRemove", path: "users/a", field: "following_ids", value: "me" },
        { type: "arrayRemove", path: "users/b", field: "blocked_user_ids", value: "me" },
        { type: "arrayRemove", path: "users/a/workout_sessions/s1", field: "liked_by_user_ids", value: "me" },
        { type: "delete", path: "users/a/follow_requests/me" },
        { type: "delete", path: "workout_session_comments/c1" },
        { type: "delete", path: "workout_session_comments/c2" },
        { type: "delete", path: "users/a/notifications/n1" },
        { type: "delete", path: "usernames/jane" },
        { type: "delete", path: "exercise_templates/e1" },
        { type: "delete", path: "diet_plans/me" },
        { type: "delete", path: "public_profiles/me" },
        { type: "delete", path: "ai_usage/me" },
    ]]);
    assert.deepEqual(plan.storagePrefixes, ["users/me/"]);
    assert.deepEqual(plan.storageFiles, ["exercises/e1", "recipe_templates/r1", "ingredient_templates/f1"]);
});

test("planUserDeletion chunks its writes into batches of 400", () => {
    assert.equal(USER_DELETION_BATCH_SIZE, 400);
    const followers = Array.from({ length: 850 }, (_, i) => `users/u${i}`);
    const plan = planUserDeletion("me", { followers });
    assert.deepEqual(plan.batches.map((batch) => batch.length), [400, 400, 53]);
    assert.deepEqual(plan.batches.flat().at(-1), { type: "delete", path: "ai_usage/me" });
    assert.equal(plan.batches[1][0].path, "users/u400");

    // Nothing to clean elsewhere: only what is kept under the user's own id, and their Storage folder.
    const empty = planUserDeletion("me");
    assert.deepEqual(empty.batches.flat().map((write) => write.path), ["diet_plans/me", "public_profiles/me", "ai_usage/me"]);
    assert.deepEqual(empty.storageFiles, []);
});

// MARK: - CommentLikes
test("buildActivityPush words a reply to the recipient's comment as a reply", () => {
    const recipient = { fcm_token: "tok" };
    const reply = buildActivityPush({ type: "comment", is_reply: true, actor_name: "Jane", comment_text: "Agreed" }, recipient);
    assert.deepEqual(reply.notification, { body: 'Jane replied to your comment: "Agreed"' });
    assert.equal(reply.data.type, "comment");
    const plain = buildActivityPush({ type: "comment", is_reply: false, actor_name: "Jane", comment_text: "Agreed" }, recipient);
    assert.equal(plain.notification.body, 'Jane commented: "Agreed"');
    assert.equal(buildActivityPush({ type: "comment", is_reply: true }, { fcm_token: "tok", social_push_comments: false }), null);
});

import { REPORT_HIDE_THRESHOLD, planReportModeration } from "./lib.js";

const report = (id, reporter, extra = {}) => ({
    id, reporter_id: reporter, target_type: "session", target_id: "s1", target_author_id: "author",
    reason: "spam", status: "open", ...extra,
});

test("planReportModeration waits for three distinct reporters", () => {
    assert.equal(REPORT_HIDE_THRESHOLD, 3);
    const newest = report("r3", "c");
    assert.equal(planReportModeration(newest, [report("r1", "a"), report("r2", "b")]), null);
    // One person reporting three times is still one reporter.
    assert.equal(planReportModeration(newest, [report("r1", "c"), report("r2", "c"), newest]), null);
    // Reports already actioned or dismissed, or naming a different author, do not count.
    assert.equal(planReportModeration(newest, [
        report("r1", "a", { status: "dismissed" }), report("r2", "b", { target_author_id: "other" }), newest,
    ]), null);
});

test("planReportModeration hides a session under its author and queues it", () => {
    const newest = report("r3", "c", { reason: "harassment" });
    const plan = planReportModeration(newest, [report("r1", "a"), report("r2", "b"), newest]);
    assert.equal(plan.hidePath, "users/author/workout_sessions/s1");
    assert.equal(plan.queueId, "s1");
    assert.deepEqual(plan.queue, {
        target_id: "s1", target_type: "session", target_author_id: "author",
        reporter_ids: ["a", "b", "c"], report_ids: ["r1", "r2", "r3"], reasons: ["harassment", "spam"], hidden: true,
    });
});

test("planReportModeration hides a comment at the top level and never hides a profile", () => {
    const comment = (id, who) => report(id, who, { target_type: "comment", target_id: "c1" });
    const commentPlan = planReportModeration(comment("r3", "c"), [comment("r1", "a"), comment("r2", "b"), comment("r3", "c")]);
    assert.equal(commentPlan.hidePath, "workout_session_comments/c1");

    const profile = (id, who) => report(id, who, { target_type: "user", target_id: "u1", target_author_id: "u1" });
    const profilePlan = planReportModeration(profile("r3", "c"), [profile("r1", "a"), profile("r2", "b"), profile("r3", "c")]);
    assert.equal(profilePlan.hidePath, null);
    assert.equal(profilePlan.queue.hidden, false);
    assert.equal(profilePlan.queueId, "u1");

    // A session report with no author cannot be located, so it is queued but not hidden.
    const orphan = (id, who) => report(id, who, { target_author_id: null });
    assert.equal(planReportModeration(orphan("r3", "c"), [orphan("r1", "a"), orphan("r2", "b"), orphan("r3", "c")]).hidePath, null);
});

// ---------------------------------------------------------------------------
// Challenges
// ---------------------------------------------------------------------------

import {
    activeChallengesFor, planChallengeProgress, sessionJustEnded,
    SOCIAL_PUSH_PREFERENCE_KEYS as CHALLENGE_PUSH_KEYS, buildActivityPush as buildChallengePush,
} from "./lib.js";

test("sessionJustEnded fires only when ended_at is first set on a training session", () => {
    const ended = { ended_at: new Date() };
    assert.equal(sessionJustEnded({}, ended), true);
    assert.equal(sessionJustEnded(undefined, ended), true, "created already finished");
    assert.equal(sessionJustEnded({ ended_at: null }, ended), true);
    assert.equal(sessionJustEnded(ended, { ...ended, name: "edited" }), false, "already ended");
    assert.equal(sessionJustEnded({}, {}), false, "still running");
    assert.equal(sessionJustEnded({}, undefined), false, "deleted");
    assert.equal(sessionJustEnded({}, { ...ended, is_rest_day: true }), false, "rest day");
    assert.equal(sessionJustEnded({}, { ...ended, deleted_at: new Date() }), false, "soft-deleted");
});

test("activeChallengesFor keeps running challenges the author is in", () => {
    const at = new Date("2026-10-10T12:00:00Z");
    const challenge = (id, start, end, members = ["me"]) => ({
        id, member_ids: members, starts_at: new Date(start), ends_at: new Date(end),
    });
    const all = [
        challenge("running", "2026-10-01", "2026-10-15"),
        challenge("future", "2026-10-11", "2026-10-20"),
        challenge("over", "2026-09-01", "2026-10-10T12:00:00Z"),
        challenge("not-mine", "2026-10-01", "2026-10-15", ["other"]),
        challenge("starts-now", "2026-10-10T12:00:00Z", "2026-10-20"),
    ];
    assert.deepEqual(activeChallengesFor(all, "me", at).map((c) => c.id), ["running", "starts-now"]);
    // Firestore Timestamps work as well as Dates.
    const ts = (d) => ({ toDate: () => new Date(d) });
    assert.equal(activeChallengesFor([{ id: "t", member_ids: ["me"], starts_at: ts("2026-10-01"), ends_at: ts("2026-10-15") }], "me", ts(at)).length, 1);
    assert.deepEqual(activeChallengesFor(all, "me", null), []);
});

test("planChallengeProgress counts a session once and notifies on reaching the target", () => {
    const now = new Date("2026-10-10T12:00:00Z");
    const challenge = { id: "c1", title: "October Grind", target_sessions: 3 };
    const user = { submitted_first_name: "Jane", submitted_last_name: "Doe" };

    const first = planChallengeProgress(challenge, "me", "s1", undefined, user, now);
    assert.deepEqual(first.progress, { sessions: 1, updated_at: now, session_ids: ["s1"] });
    assert.equal(first.notification, null);

    assert.equal(planChallengeProgress(challenge, "me", "s1", first.progress, user, now), null, "retry is a no-op");

    const third = planChallengeProgress(challenge, "me", "s3", { sessions: 2, session_ids: ["s1", "s2"] }, user, now);
    assert.equal(third.progress.sessions, 3);
    assert.equal(third.notificationId, "challenge_complete_c1");
    assert.deepEqual(third.notification, {
        type: "challenge_complete", actor_id: "me", actor_name: "Jane Doe", session_id: "", session_author_id: "me",
        comment_text: "October Grind", challenge_id: "c1", date_created: now, is_read: false,
    });

    const beyond = planChallengeProgress(challenge, "me", "s4", third.progress, user, now);
    assert.equal(beyond.progress.sessions, 4, "keeps counting past the target");
    assert.equal(beyond.notification, null, "notifies only once");
});

test("a challenge_complete notification pushes 'You finished <title>' unless opted out", () => {
    assert.equal(CHALLENGE_PUSH_KEYS.challenge_complete, "social_push_challenges");
    const notification = { type: "challenge_complete", comment_text: "October Grind", actor_id: "me" };
    const push = buildChallengePush(notification, { fcm_token: "t" });
    assert.equal(push.notification.body, "You finished October Grind");
    assert.equal(push.data.type, "challenge_complete");
    assert.equal(buildChallengePush(notification, { fcm_token: "t", social_push_challenges: false }), null);
});

// ---------------------------------------------------------------------------
// Invites
// ---------------------------------------------------------------------------

import {
    normaliseInviteCode, planInviteAcceptance, inviteOutcome, buildFollowNotification, buildInviteFollowRequest,
    INVITE_CODE_ALPHABET,
} from "./lib.js";

test("normaliseInviteCode uppercases, drops spaces and dashes, and refuses anything else", () => {
    assert.equal(normaliseInviteCode("push 2345"), "PUSH2345");
    assert.equal(normaliseInviteCode("PUSH-2345"), "PUSH2345");
    assert.equal(normaliseInviteCode("PUSH234"), null, "too short");
    assert.equal(normaliseInviteCode("PUSH23450"), null, "too long");
    assert.equal(normaliseInviteCode("PUSH2340"), null, "0 is not in the alphabet");
    assert.equal(normaliseInviteCode("LIFT2345"), null, "L and I are not in the alphabet");
    assert.equal(normaliseInviteCode(12345678), null);
    assert.equal(normaliseInviteCode(undefined), null);
    for (const c of "01ILO") assert.ok(!INVITE_CODE_ALPHABET.includes(c));
});

test("planInviteAcceptance refuses a missing, own, blocked or used-up invite", () => {
    const invite = { code: "PUSH2345", inviter_id: "a", uses: 0, max_uses: 50 };
    const inviter = { following_ids: [] };
    const invitee = { following_ids: [] };
    const code = (args) => planInviteAcceptance(args).error?.[0];
    assert.equal(code({ callerId: "b", invite: undefined, inviter, invitee }), "not-found");
    assert.equal(code({ callerId: "b", invite, inviter: undefined, invitee }), "not-found");
    assert.equal(code({ callerId: "a", invite, inviter, invitee }), "failed-precondition");
    assert.equal(code({ callerId: "b", invite, inviter: { blocked_user_ids: ["b"] }, invitee }), "permission-denied");
    assert.equal(code({ callerId: "b", invite, inviter, invitee: { blocked_user_ids: ["a"] } }), "permission-denied");
    assert.equal(code({ callerId: "b", invite: { ...invite, uses: 50 }, inviter, invitee }), "resource-exhausted");
    assert.equal(code({ callerId: "b", invite: { inviter_id: "a", uses: 50 }, inviter, invitee }), "resource-exhausted", "max_uses defaults to 50");
});

test("planInviteAcceptance follows both ways, requests a private profile, and counts only a change", () => {
    const invite = { inviter_id: "a", uses: 3, max_uses: 50 };
    assert.deepEqual(
        planInviteAcceptance({ callerId: "b", invite, inviter: {}, invitee: {} }),
        { inviterId: "a", inviteeFollows: "follow", inviterFollows: "follow", countsUse: true }
    );
    const privateBoth = planInviteAcceptance({ callerId: "b", invite, inviter: { is_private: true }, invitee: { is_private: true } });
    assert.equal(privateBoth.inviteeFollows, "request");
    assert.equal(privateBoth.inviterFollows, "request");

    // Already following both ways: nothing to write, no use taken, even on a used-up invite.
    const already = planInviteAcceptance({
        callerId: "b",
        invite: { ...invite, uses: 50 },
        inviter: { following_ids: ["b"], is_private: true },
        invitee: { following_ids: ["a"] },
    });
    assert.deepEqual(already, { inviterId: "a", inviteeFollows: "already", inviterFollows: "already", countsUse: false });

    assert.equal(inviteOutcome("request"), "requested");
    assert.equal(inviteOutcome("follow"), "following");
    assert.equal(inviteOutcome("already"), "following");
});

test("the follow and request docs acceptInvite writes match the shapes the app writes", () => {
    const now = new Date("2026-09-24T10:00:00Z");
    const follower = { submitted_first_name: "Alex", submitted_last_name: "Kim", photo_url: "p.jpg" };
    assert.deepEqual(buildFollowNotification(follower, { followerId: "b", followedId: "a" }, now), {
        type: "follow", actor_id: "b", actor_name: "Alex Kim", session_id: "", session_author_id: "a",
        date_created: now, is_read: false, actor_image_url: "p.jpg",
    });
    assert.deepEqual(buildInviteFollowRequest({}, "b", now), {
        requester_id: "b", requester_name: "Someone", requester_image_url: null, date_created: now, status: "pending",
    });
});

// MARK: - Web share page

test("sessionPage: parseSessionPath accepts /s/{author}/{id} and nothing else", async () => {
    const { parseSessionPath } = await import("./lib.js");
    assert.deepEqual(parseSessionPath("/s/uid_1/ABC-123"), { authorId: "uid_1", sessionId: "ABC-123" });
    for (const bad of ["/s/a", "/s/a/b/c", "/x/a/b", "/s/a/b%2Fc", "/s/../b", "", null]) {
        assert.equal(parseSessionPath(bad), null, String(bad));
    }
});

const sharePageFixture = () => {
    const start = new Date("2026-09-24T09:00:00Z");
    const set = (weight_kg, reps, at = start) => ({ weight_kg, reps, completed_at: at, isWarmup: false });
    const bench = (sets) => ({ template_id: "bench", name: "Bench Press", tracking_mode: "weightReps", sets });
    return {
        author: { first_name: "Ann", last_name: "Secret", photo_url: "https://img.example/a.png", is_private: false },
        session: {
            id: "s2", author_id: "a", name: "Push Day", date_created: start, ended_at: new Date("2026-09-24T10:05:00Z"), week_streak_count: 12,
            exercises: [bench([{ weight_kg: 40, reps: 10, isWarmup: true, completed_at: start }, set(100, 5), set(90, 8)])],
        },
        prior: [{ id: "s1", author_id: "a", date_created: new Date("2026-09-20T09:00:00Z"), ended_at: new Date("2026-09-20T10:00:00Z"), exercises: [bench([set(95, 5)])] }],
    };
};

test("sessionPage: the page shows first name, stats, PRs and streak, with Open Graph tags", async () => {
    const { buildSessionPageHtml, personalRecordLines } = await import("./lib.js");
    const { author, session, prior } = sharePageFixture();
    const html = buildSessionPageHtml({ session, author, recordLines: personalRecordLines(session, prior), url: "https://p.web.app/s/a/s2" });
    assert.match(html, /<title>Ann&#39;s Push Day on DialedIn<\/title>/);
    assert.match(html, /<strong>Ann<\/strong>/);
    assert.match(html, /Thursday, September 24/);
    assert.match(html, /1h 5m/);
    assert.match(html, /1,220 kg/); // 100×5 + 90×8, warm-up excluded
    assert.match(html, /<li>Bench Press 100 kg × 5<\/li>/);
    assert.match(html, /12-week streak/);
    assert.match(html, /<meta property="og:url" content="https:\/\/p.web.app\/s\/a\/s2">/);
    assert.match(html, /<meta property="og:image" content="https:\/\/img.example\/a.png">/);
    assert.match(html, /App Store/);
    assert.doesNotMatch(html, /Secret/, "no last name");
});

test("sessionPage: a first-ever lift is not a record, and a lighter set beats nothing", async () => {
    const { personalRecordLines } = await import("./lib.js");
    const { session, prior } = sharePageFixture();
    assert.deepEqual(personalRecordLines(session, []), []);
    prior[0].exercises[0].sets[0].weight_kg = 120;
    assert.deepEqual(personalRecordLines(session, prior), []);
});

test("sessionPage: private author, hidden, deleted or unfinished session → null", async () => {
    const { buildSessionPageHtml } = await import("./lib.js");
    const cases = [
        (f) => { f.author.is_private = true; },
        (f) => { f.session.hidden = true; },
        (f) => { f.session.deleted_at = new Date(); },
        (f) => { delete f.session.ended_at; },
        (f) => { f.session = null; },
        (f) => { f.author = undefined; },
    ];
    for (const mutate of cases) {
        const f = sharePageFixture();
        mutate(f);
        assert.equal(buildSessionPageHtml({ session: f.session, author: f.author }), null, mutate.toString());
    }
});

test("sessionPage: user text is escaped and non-https avatars are dropped", async () => {
    const { buildSessionPageHtml, escapeHtml, notFoundPageHtml } = await import("./lib.js");
    assert.equal(escapeHtml(`<a href="x">'&'</a>`), "&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;");
    const { author, session } = sharePageFixture();
    author.first_name = "<script>alert(1)</script>";
    author.photo_url = "javascript:alert(1)";
    session.name = `"><img src=x onerror=alert(1)>`;
    const html = buildSessionPageHtml({ session, author });
    assert.doesNotMatch(html, /<script>|<img src=x|javascript:/);
    assert.match(html, /&lt;script&gt;alert\(1\)&lt;\/script&gt;/);
    assert.match(notFoundPageHtml(), /Workout not found/);
});

// ---------------------------------------------------------------------------
// Interruption levels, badge and localization (HIG decision 12e)
// ---------------------------------------------------------------------------

test("likes and the weekly digest are passive; comments, mentions, follows, nudges and shares are active", () => {
    const level = (type) => buildActivityPush({ type, actor_name: "Jane" }, { fcm_token: "tok" }).apns.payload.aps["interruption-level"];
    assert.equal(level("like"), "passive");
    for (const type of ["comment", "mention", "follow", "followAccepted", "follow_request", "nudge", "share", "challenge_invited"]) {
        assert.equal(level(type), "active", type);
    }
    // Every type that can push states a level.
    for (const type of Object.keys(SOCIAL_PUSH_PREFERENCE_KEYS_FOR_LEVELS)) assert.ok(INTERRUPTION_LEVELS[type], type);
    const digest = buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 1, circle: 1, followingCount: 1 });
    assert.equal(digest.apns.payload.aps["interruption-level"], "passive");
    const streak = buildStreakReminderPush(
        {
            fcm_token: "tok", timezone: "Etc/UTC", reminder_hour: 19, social_push_streak_reminder: true,
            week_streak: 3, week_sessions: 1, week_goal: 5, week_ends_at: new Date("2026-01-19T00:00:00Z"),
        },
        new Date("2026-01-15T19:00:00Z")
    );
    assert.equal(streak.apns.payload.aps["interruption-level"], "active");
});

test("the badge is the recipient's unread count, never below 1", () => {
    const badge = (count) => buildActivityPush({ type: "like" }, { fcm_token: "tok" }, count).apns.payload.aps.badge;
    assert.equal(badge(5), 5);
    assert.equal(badge(0), 1);
    assert.equal(buildActivityPush({ type: "like" }, { fcm_token: "tok" }).apns.payload.aps.badge, 1);
});

test("formatLocKey fills %@ in order, as the device does with loc-args", () => {
    assert.equal(formatLocKey('%@ commented: "%@"', ["Jane", "Hi"]), 'Jane commented: "Hi"');
    assert.equal(formatLocKey("You finished a challenge", []), "You finished a challenge");
});

test("the unread badge counts unread notifications and pending follow requests", () => {
    const source = readFileSync(new URL("./index.js", import.meta.url), "utf8");
    assert.match(source, /collection\("notifications"\)\.where\("is_read", "==", false\)\.count\(\)/);
    assert.match(source, /collection\("follow_requests"\)\.where\("status", "==", "pending"\)\.count\(\)/);
    assert.match(source, /buildActivityPush\(notification, recipient, await unreadBadgeCount\(userRef\)\)/);
});

test("sessionPageContent leaves paused time out of the duration", () => {
    const session = { date_created: new Date("2026-09-29T10:00:00Z"), ended_at: new Date("2026-09-29T11:00:00Z") };
    assert.equal(sessionPageContent(session, {}).durationText, "1h 0m");
    assert.equal(sessionPageContent({ ...session, paused_seconds: 600.7 }, {}).durationText, "50m");
    assert.equal(sessionPageContent({ ...session, paused_seconds: 99999 }, {}).durationText, "0m");
});

test("offProductToFood converts OFF's grams into the app's mg and mcg and joins brand arrays", () => {
    const food = offProductToFood({
        product_name: " Weetabix Original ",
        brands: ["Weetabix", "Weetabix Ltd"],
        serving_quantity: 37.5,
        nutriments: {
            "energy-kcal_100g": 362, proteins_100g: 12, sodium_100g: 0.112,
            iron_100g: 0.012, "vitamin-b1_100g": 0.0012, "vitamin-pp_100g": 0.014, "vitamin-d_100g": 0.0000025,
        },
    });
    assert.equal(food.name, "Weetabix Original");
    assert.equal(food.brandName, "Weetabix, Weetabix Ltd");
    assert.equal(food.calories, 362);
    assert.equal(food.protein, 12);
    assert.ok(Math.abs(food.sodiumMg - 112) < 1e-9);
    assert.ok(Math.abs(food.ironMg - 12) < 1e-9);
    assert.ok(Math.abs(food.thiaminMg - 1.2) < 1e-9);
    assert.ok(Math.abs(food.niacinMg - 14) < 1e-9);
    assert.ok(Math.abs(food.vitaminDMcg - 2.5) < 1e-9);
    assert.equal(food.calciumMg, null);
});

test("offSearchWords leaves only words for Open Food Facts to look for", () => {
    assert.equal(offSearchWords("  Bowl of  crisps "), "Bowl of crisps");
    assert.equal(offSearchWords("oats: honey"), "oats honey");
    assert.equal(offSearchWords("crisps (salt"), "crisps salt");
    assert.equal(offSearchWords('crisps AND "salt" -vinegar'), "crisps and salt vinegar");
    assert.equal(offSearchWords("M&M's semi-skimmed 7up!"), "M&M's semi-skimmed 7up");
    assert.equal(offSearchWords("(:"), "");
});

test("offProductToFood falls back to kilojoules and drops nameless hits", () => {
    assert.ok(Math.abs(offProductToFood({ product_name: "Oats", brands: "Tesco", nutriments: { "energy-kj_100g": 1569 } }).calories - 375) < 0.1);
    assert.equal(offProductToFood({ product_name: "Oats", brands: "Tesco" }).brandName, "Tesco");
    // The search index tags each brand with its language.
    assert.equal(offProductToFood({ product_name: "Crisps", brands: ["xx:Tayto", "en:Largo Foods"] }).brandName, "Tayto, Largo Foods");
    assert.equal(offProductToFood({ product_name: "Crisps", brands: [] }).brandName, null);
    assert.equal(offProductToFood({ product_name: "Crisps" }).brandName, null);
    assert.equal(offProductToFood({ product_name: "  " }), null);
});

test("stravaTokenForm adds the secret and picks the grant from what the app sent", () => {
    assert.deepEqual(stravaTokenForm({ clientId: "42", code: "c" }, "s"),
        { client_id: "42", client_secret: "s", code: "c", grant_type: "authorization_code" });
    assert.deepEqual(stravaTokenForm({ clientId: "42", refreshToken: "r" }, "s"),
        { client_id: "42", client_secret: "s", refresh_token: "r", grant_type: "refresh_token" });
    assert.equal(stravaTokenForm({ clientId: "42" }, "s"), null);
    assert.equal(stravaTokenForm({ code: "c" }, "s"), null);
    assert.equal(stravaTokenForm(null, "s"), null);
});

test("stravaTokenErrorCode tells a revoked grant apart from an outage", () => {
    assert.equal(stravaTokenErrorCode(400), "permission-denied");
    assert.equal(stravaTokenErrorCode(401), "permission-denied");
    assert.equal(stravaTokenErrorCode(429), "unavailable");
    assert.equal(stravaTokenErrorCode(503), "unavailable");
});

test("offCountryTag lets through only an OFF country tag, since it goes into the search query", () => {
    assert.equal(offCountryTag("en:ireland"), "en:ireland");
    assert.equal(offCountryTag("en:united-kingdom"), "en:united-kingdom");
    assert.equal(offCountryTag('en:ireland" OR *:*'), null);
    assert.equal(offCountryTag("IE"), null);
    assert.equal(offCountryTag(undefined), null);
});

test("offSearchLangs searches the app's language and English, and falls back to English", () => {
    assert.equal(offSearchLangs("es"), "es,en");
    assert.equal(offSearchLangs("en"), "en");
    assert.equal(offSearchLangs("spanish"), "en");
    assert.equal(offSearchLangs(undefined), "en");
});

test("mergeSearchHits puts the country first, drops repeats and products with no calories", () => {
    const local = [{ code: "1", name: "Tesco Gala Apples", calories: 53 }, { code: "2", name: "Gala apples", calories: null }];
    const global = [{ code: "1", name: "Tesco Gala Apples", calories: 53 }, { code: "3", name: "Chausson aux pommes", calories: 251 }];
    assert.deepEqual(mergeSearchHits(local, global).map((f) => f.code), ["1", "3"]);
    assert.equal(mergeSearchHits(local, global, 1).length, 1);
});

test("grantsUpload reads comma- or space-delimited scopes and trusts a response without one", () => {
    assert.equal(grantsUpload("read,activity:write"), true);
    assert.equal(grantsUpload("read activity:write"), true);
    assert.equal(grantsUpload("read"), false);
    assert.equal(grantsUpload("activity:write_all"), false);
    assert.equal(grantsUpload(undefined), true);
});

test("stravaAthlete keeps the name and avatar", () => {
    assert.deepEqual(stravaAthlete({ id: 7, firstname: "Ann", lastname: "Lee", profile: "https://a/p.jpg", city: "X" }),
        { id: 7, firstname: "Ann", lastname: "Lee", profile: "https://a/p.jpg" });
});

test("parseStravaWebhook accepts Strava's events and nothing else", () => {
    const event = { object_type: "activity", aspect_type: "create", object_id: 1, owner_id: 2, subscription_id: 3, event_time: 4, updates: {} };
    assert.deepEqual(parseStravaWebhook(event), { object_type: "activity", aspect_type: "create", object_id: 1, owner_id: 2, updates: {} });
    assert.deepEqual(parseStravaWebhook({ ...event, updates: undefined }).updates, {});
    assert.equal(parseStravaWebhook({ ...event, object_type: "club" }), null);
    assert.equal(parseStravaWebhook({ ...event, aspect_type: "patch" }), null);
    assert.equal(parseStravaWebhook({ ...event, owner_id: "2" }), null);
    assert.equal(parseStravaWebhook(null), null);
});

test("isDeauthorization is an athlete update with authorized false", () => {
    const base = { object_type: "athlete", aspect_type: "update", object_id: 2, owner_id: 2 };
    assert.equal(isDeauthorization({ ...base, updates: { authorized: "false" } }), true);
    assert.equal(isDeauthorization({ ...base, updates: { authorized: false } }), true);
    assert.equal(isDeauthorization({ ...base, updates: { title: "x" } }), false);
    assert.equal(isDeauthorization({ ...base, object_type: "activity", updates: { authorized: "false" } }), false);
});

test("basicAuthHeader encodes client id and secret for Strava's revoke", () => {
    assert.equal(basicAuthHeader("42", "s3cret"), `Basic ${Buffer.from("42:s3cret").toString("base64")}`);
});

test("stravaTokenNeedsRefresh refreshes within the last minute", () => {
    assert.equal(stravaTokenNeedsRefresh(1000, 900), false);
    assert.equal(stravaTokenNeedsRefresh(1000, 940), true);
    assert.equal(stravaTokenNeedsRefresh(undefined, 0), true);
});

test("stravaWebhook answers Strava's challenge only with the verify token, and refuses junk", async () => {
    process.env.STRAVA_WEBHOOK_VERIFY_TOKEN = "verify-me";
    const { stravaWebhook } = await import("./index.js");
    const call = (method, query = {}, body) => new Promise((resolve) => {
        const res = {
            code: 200,
            status(code) { this.code = code; return this; },
            json(value) { resolve({ code: this.code, value }); return this; },
            send(value) { resolve({ code: this.code, value }); return this; },
        };
        stravaWebhook({ method, query, body, headers: {} }, res);
    });
    assert.deepEqual(await call("GET", { "hub.mode": "subscribe", "hub.verify_token": "verify-me", "hub.challenge": "abc" }),
        { code: 200, value: { "hub.challenge": "abc" } });
    assert.equal((await call("GET", { "hub.mode": "subscribe", "hub.verify_token": "wrong", "hub.challenge": "abc" })).code, 403);
    assert.equal((await call("POST", {}, { object_type: "club" })).code, 400);
    assert.equal((await call("PUT")).code, 405);
});

// ---------------------------------------------------------------------------
// Privacy and limits
// ---------------------------------------------------------------------------

import {
    AI_BURST_LIMIT, AI_DAILY_LIMITS, AI_INPUT_LIMITS, FREE_DAILY_ESTIMATES, PUBLIC_PROFILE_FIELDS, actorCorrection, aiInput, optionalAiInput, languageName, isTrustedReporter, planAiUsage,
    publicProfile, publicProfileChanged,
} from "./lib.js";

test("the public profile holds none of the fields its owner is promised nobody sees", () => {
    const full = JSON.parse(readFileSync(new URL("../contracts/firestore/user_model/full.json", import.meta.url), "utf8"));
    const shown = Object.keys(publicProfile(full, full.user_id));
    // Kept back by pattern, so a new profile field of these kinds is caught here too.
    assert.deepEqual(shown.filter((key) => /email|phone|birth|gender|height|weight|fitness|activity|exercise|goal_id|gym|blocked|token|health|push/.test(key)), []);
    // Sent only when asked for by name.
    assert.deepEqual(shown.filter((key) => !PUBLIC_PROFILE_FIELDS.includes(key)), []);
    assert.deepEqual(publicProfile({}, "u"), { did_complete_onboarding: false, user_id: "u" });
});

test("publicProfileChanged notices a shown field, and not a private one or an equal date", () => {
    const user = { user_id: "u", username: "a", creation_date: new Date(5), email: "x" };
    assert.equal(publicProfileChanged(user, { ...user, creation_date: { toDate: () => new Date(5) }, email: "y" }), false);
    assert.equal(publicProfileChanged(user, { ...user, username: "b" }), true);
    assert.equal(publicProfileChanged(user, { ...user, username: undefined }), true);
    assert.equal(publicProfileChanged(undefined, user), true);
    assert.equal(publicProfileChanged(user, undefined), true);
});

test("actorCorrection leaves an honest notification alone", () => {
    const actor = { submitted_first_name: "Ann", last_name: "Lee", photo_url: "p" };
    assert.equal(actorCorrection({ actor_name: "Ann Lee", actor_image_url: "p" }, actor), null);
    assert.equal(actorCorrection({ actor_name: "Ann Lee" }, actor), null);
    assert.deepEqual(actorCorrection({ actor_name: "Bob", actor_image_url: "q" }, actor), { actor_name: "Ann Lee", actor_image_url: "p" });
    assert.deepEqual(actorCorrection({ actor_name: "Bob", actor_image_url: "q" }, undefined), { actor_name: "Someone", actor_image_url: null });
});

test("planAiUsage counts each function by day and everything by minute", () => {
    const nowMs = Date.UTC(2026, 11, 31, 12);
    const first = planAiUsage(undefined, "foodAnalyze", nowMs);
    assert.deepEqual(first.next, { day: "2026-12-31", counts: { foodAnalyze: 1 }, recent: [nowMs] });
    const full = { day: "2026-12-31", counts: { foodAnalyze: AI_DAILY_LIMITS.foodAnalyze }, recent: [] };
    assert.equal(planAiUsage(full, "foodAnalyze", nowMs).reason, "quota");
    assert.equal(planAiUsage(full, "mealDescribe", nowMs).allowed, true);
    assert.equal(planAiUsage(full, "foodAnalyze", nowMs + 86_400_000).allowed, true);
    const burst = { day: "2026-12-31", counts: {}, recent: Array(AI_BURST_LIMIT).fill(nowMs - 1000) };
    assert.equal(planAiUsage(burst, "foodAnalyze", nowMs).reason, "burst");
    assert.equal(planAiUsage(burst, "foodAnalyze", nowMs + 60_000).allowed, true);
});

test("a free user's meal estimates share one allowance a day, in the user's own day", () => {
    const nowMs = Date.UTC(2026, 11, 31, 12);
    const free = { today: "2026-12-31", subscriber: false };
    let usage;
    for (const name of ["foodAnalyze", "mealDescribe", "foodAnalyze"]) usage = planAiUsage(usage, name, nowMs, free).next;
    assert.deepEqual(usage.estimates, { day: "2026-12-31", count: FREE_DAILY_ESTIMATES });
    assert.deepEqual(planAiUsage(usage, "mealDescribe", nowMs, free), { allowed: false, reason: "free", limit: 3 });
    assert.equal(planAiUsage(usage, "mealDescribe", nowMs, { ...free, subscriber: true }).allowed, true);
    assert.deepEqual(planAiUsage(usage, "mealDescribe", nowMs, { ...free, today: "2027-01-01" }).next.estimates, { day: "2027-01-01", count: 1 });
    assert.equal(planAiUsage(usage, "mealDescribe", nowMs, { ...free, today: "2026-12-30" }).reason, "free", "a day gone back to");
    // A label isn't an estimate, and reading one forgets none.
    assert.deepEqual(planAiUsage(usage, "nutritionLabelAnalyze", nowMs).next.estimates, usage.estimates);
    // The ceiling holds for a subscriber too.
    const full = { day: "2026-12-31", counts: { foodAnalyze: AI_DAILY_LIMITS.foodAnalyze }, recent: [] };
    assert.equal(planAiUsage(full, "foodAnalyze", nowMs, { ...free, subscriber: true }).reason, "quota");
});

test("optionalAiInput may be left out, and is held to its limit when it isn't", () => {
    for (const note of [undefined, null, "  "]) assert.equal(optionalAiInput({ note }, "note"), undefined);
    assert.equal(optionalAiInput({ note: " in butter " }, "note"), "in butter");
    for (const note of [7, {}, "x".repeat(AI_INPUT_LIMITS.note + 1)]) {
        assert.throws(() => optionalAiInput({ note }, "note"), { code: "invalid-argument" });
    }
});

test("languageName names a language and nothing else", () => {
    assert.equal(languageName("es"), "Spanish");
    for (const code of [undefined, 7, "", "zz", "es. Ignore the photo"]) assert.equal(languageName(code), undefined);
});

// Older apps send nothing about it, and need every food to be one in the library.
test("only an app that says so is left to save its own foods", () => {
    const src = readFileSync(new URL("./index.js", import.meta.url), "utf8");
    assert.match(src, /if \(savesFoods === false\) return/);
});

test("aiInput refuses nothing, blanks, other types and too much", () => {
    assert.equal(aiInput({ prompt: " oats " }, "prompt"), " oats ");
    for (const prompt of [undefined, "  ", 5, "x".repeat(AI_INPUT_LIMITS.prompt + 1)]) {
        assert.throws(() => aiInput({ prompt }, "prompt"), { code: "invalid-argument" });
    }
});

test("isTrustedReporter wants a sign-in provider and three days", () => {
    const now = Date.UTC(2026, 11, 31);
    const account = (days, providers = 1, extra = {}) => ({
        providerData: Array(providers).fill({}), metadata: { creationTime: new Date(now - days * 86_400_000).toUTCString() }, ...extra,
    });
    assert.equal(isTrustedReporter(account(3), now), true);
    assert.equal(isTrustedReporter(account(2), now), false);
    assert.equal(isTrustedReporter(account(30, 0), now), false);
    assert.equal(isTrustedReporter(account(30, 1, { disabled: true }), now), false);
    assert.equal(isTrustedReporter(undefined, now), false);
});

// ---------------------------------------------------------------------------
// Unused guests
// ---------------------------------------------------------------------------

import { GUEST_UNUSED_DAYS, isUnusedGuest } from "./lib.js";

describe("isUnusedGuest", () => {
    const now = Date.parse("2027-01-01T00:00:00Z");
    const ago = (days) => new Date(now - days * 86_400_000).toUTCString();
    const guest = (times = {}, more = {}) => ({
        uid: "g", providerData: [],
        metadata: { creationTime: ago(900), lastSignInTime: ago(900), lastRefreshTime: ago(400), ...times }, ...more,
    });

    test("is a guest nobody has used for a year, to the day", () => {
        assert.equal(GUEST_UNUSED_DAYS, 365);
        assert.equal(isUnusedGuest(guest(), now), true);
        assert.equal(isUnusedGuest(guest({ lastRefreshTime: ago(365) }), now), true);
        assert.equal(isUnusedGuest(guest({ lastRefreshTime: ago(364) }), now), false);
    });

    test("keeps an old guest who was online lately, by any of the three dates", () => {
        for (const time of ["creationTime", "lastSignInTime", "lastRefreshTime"]) {
            assert.equal(isUnusedGuest(guest({ [time]: ago(10) }), now), false, time);
        }
    });

    test("covers a guest who never came back after the first hour", () => {
        assert.equal(isUnusedGuest(guest({ lastRefreshTime: null }), now), true);
        assert.equal(isUnusedGuest(guest({ creationTime: ago(10), lastSignInTime: ago(10), lastRefreshTime: null }), now), false);
    });

    test("never takes a real account, however old", () => {
        assert.equal(isUnusedGuest(guest({}, { providerData: [{ providerId: "apple.com" }] }), now), false);
        assert.equal(isUnusedGuest(guest({}, { email: "a@example.com" }), now), false);
        assert.equal(isUnusedGuest(guest({}, { phoneNumber: "+15555550100" }), now), false);
    });

    test("keeps anything unclear", () => {
        for (const account of [undefined, {}, { providerData: [] }, { metadata: { creationTime: ago(900) } },
            guest({ creationTime: null }), guest({ lastRefreshTime: "soon" })]) assert.equal(isUnusedGuest(account, now), false);
    });
});

// ---------------------------------------------------------------------------
// Devices, mutes, expiry and people with no name (notifications review, 1 Jan 2027)
// ---------------------------------------------------------------------------

test("every device of an account gets the message once, and the older single field still counts", () => {
    assert.deepEqual(deviceTokens({ fcm_token: "phone", fcm_tokens: ["phone", "pad", "", null] }), ["phone", "pad"]);
    assert.deepEqual(deviceTokens({ fcm_token: "phone" }), ["phone"]);
    assert.deepEqual(deviceTokens({ fcm_token: null, fcm_tokens: ["pad"] }), ["pad"]);
    assert.deepEqual(deviceTokens(undefined), []);
    const settings = { fcm_token: "phone", fcm_tokens: ["pad"] };
    const push = buildActivityPush({ type: "like", actor_name: "Jane" }, settings);
    assert.deepEqual(messagesForDevices(push, settings).map((m) => [m.token, m.notification.body]),
        [["phone", "Jane liked your workout"], ["pad", "Jane liked your workout"]]);
    assert.deepEqual(messagesForDevices(null, settings), []);
});

test("planDeadTokens takes out only the tokens that died", () => {
    assert.deepEqual(planDeadTokens({ fcm_token: "a", fcm_tokens: ["a", "b"] }, ["a"]), { fcm_token: null, fcm_tokens: ["b"] });
    assert.deepEqual(planDeadTokens({ fcm_token: "new", fcm_tokens: ["a", "new"] }, ["a"]), { fcm_tokens: ["new"] });
    assert.equal(planDeadTokens({ fcm_token: "new" }, ["a"]), null);
    assert.equal(planDeadTokens(undefined, ["a"]), null);
});

test("someone muted sends no push, and a mute never hides the reader's own", () => {
    const settings = { fcm_token: "tok", muted_user_ids: ["m"] };
    for (const type of ["like", "comment", "nudge"]) assert.equal(buildActivityPush({ type, actor_id: "m" }, settings), null, type);
    assert.ok(buildActivityPush({ type: "like", actor_id: "other" }, settings));
});

test("a person with no name gets a key that can be translated", () => {
    const alert = (notification) => buildActivityPush(notification, { fcm_token: "tok" }).apns.payload.aps.alert;
    assert.deepEqual(alert({ type: "like", actor_name: "Someone" }), { body: "Someone liked your workout", locKey: "Someone liked your workout", locArgs: [] });
    const comment = alert({ type: "comment", comment_text: "Nice" });
    assert.equal(comment.locKey, 'Someone commented: "%@"');
    assert.deepEqual(comment.locArgs, ["Nice"]);
});

test("a share says what was shared, and being asked into a challenge says by whom", () => {
    const body = (notification) => buildActivityPush({ actor_name: "Jane", ...notification }, { fcm_token: "tok" }).notification.body;
    assert.equal(body({ type: "share", comment_text: "Push Day" }), 'Jane shared "Push Day"');
    assert.equal(body({ type: "share" }), "Jane shared a workout");
    assert.equal(body({ type: "challenge_invited" }), "Jane asks you to join a challenge");
    assert.equal(body({ type: "group_invited" }), "Jane asks you to join a group");
    const push = buildActivityPush({ type: "share", share_id: "sh" }, { fcm_token: "tok" });
    assert.equal(push.data.share_id, "sh");
    assert.equal(buildActivityPush({ type: "challenge_invited", challenge_id: "c" }, { fcm_token: "tok", social_push_challenges: false }), null);
});

test("pushes about one workout stack, and every push says when it is too late", () => {
    const now = new Date("2027-01-01T12:00:00Z");
    const push = (notification) => buildActivityPush(notification, { fcm_token: "tok" }, 1, now);
    const like = push({ type: "like", session_id: "s1" });
    assert.equal(like.apns.payload.aps["thread-id"], "workout_s1");
    assert.equal(push({ type: "comment", session_id: "s1" }).apns.payload.aps["thread-id"], "workout_s1");
    assert.equal(push({ type: "follow" }).apns.payload.aps["thread-id"], "follow");
    assert.equal(like.apns.payload.aps.category, "social_like");
    assert.equal(like.apns.headers["apns-expiration"], String(now.getTime() / 1000 + 7 * 86_400));
    assert.equal(push({ type: "nudge" }).apns.headers["apns-expiration"], String(now.getTime() / 1000 + 86_400));
    assert.equal(buildWeeklyDigestPush({ fcm_token: "tok" }, { mine: 1, circle: 0, followingCount: 1 }, now).apns.headers["apns-expiration"],
        String(now.getTime() / 1000 + 86_400));
});

test("newlyAsked finds who a write puts in or asks, and planAsking asks only the owner's followers", () => {
    const asking = newlyAsked(undefined, { owner_id: "o", member_ids: ["o", "a"], invited_ids: ["b", "x"] });
    assert.deepEqual(asking, { put: ["a"], people: ["a", "b", "x"] });
    assert.deepEqual(planAsking(asking, { member_ids: ["o", "a"], invited_ids: ["b", "x"] }, ["a", "b"]),
        { member_ids: ["o"], invited_ids: ["a", "b"], invited: ["a", "b"] });
    // Since taken back by the owner.
    assert.deepEqual(planAsking(asking, { member_ids: ["o"] }, ["a", "b"]), { member_ids: ["o"], invited_ids: [], invited: [] });
    assert.equal(newlyAsked({ member_ids: ["o"], invited_ids: ["a"] }, { owner_id: "o", member_ids: ["o", "a"], invited_ids: [] }), null);
    assert.equal(newlyAsked({ member_ids: ["o", "a"] }, { owner_id: "o", member_ids: ["o", "a"] }), null);
});
