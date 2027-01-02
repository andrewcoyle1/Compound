import { HttpsError } from "firebase-functions/v2/https";

// Callers must be signed in, so AI spend and writes are attributable to a uid.
export function requireAuth(request) {
    if (!request.auth) {
        throw new HttpsError("unauthenticated", "Sign in required to call this function.");
    }
    return request.auth.uid;
}

// The foods in a model's answer that can be logged, numbered for the apps. An item without a name or an
// amount is left out: looking for its food in the library failed the whole meal.
export function foodItems(answer) {
    return (Array.isArray(answer?.items) ? answer.items : [])
        .filter((item) => typeof item?.name === "string" && item.name.trim() && item.amountGrams > 0)
        .map((item, index) => ({ ...item, id: String(index + 1) }));
}

// What a label's figures can be for, as `nutritionLabelAnalyze` asks the model to say.
const LABEL_FIGURES = [
    "calories", "protein", "carbs", "fatTotal", "fatSaturated", "fiber", "sugar", "sodiumMg", "potassiumMg", "calciumMg", "ironMg",
];

// A label as the apps read it: the same fields, with every figure per 100 g or 100 ml. The model
// only copies what is printed and says what it is for (`figuresFor`, `servingAmount`), and the sum is
// done here. A serving of no known size can't be converted, so its figures are null: the apps show
// those as blank, where they used to be stored as if a serving weighed 100 g.
export function labelPer100(label) {
    const { figuresFor, servingAmount, ...food } = label;
    if (figuresFor !== "serving") return food;
    const amount = typeof servingAmount === "number" && Number.isFinite(servingAmount) && servingAmount > 0 ? servingAmount : null;
    for (const key of LABEL_FIGURES) {
        const value = food[key];
        if (typeof value !== "number") continue;
        food[key] = amount == null ? null : Math.round((value * 100 / amount) * 100) / 100;
    }
    return food;
}

export function normaliseName(name) {
    return name.trim().toLowerCase();
}

// The boolean in users/{uid}/private/settings that opts a recipient out of each social push.
// Absent means on, so profiles written before the setting existed keep getting pushes.
export const SOCIAL_PUSH_PREFERENCE_KEYS = {
    like: "social_push_likes",
    comment: "social_push_comments",
    follow: "social_push_follows",
    nudge: "social_push_nudges",
    mention: "social_push_mentions",
    followAccepted: "social_push_follows",
    follow_request: "social_push_follows",
    share: "social_push_shares",
    challenge_complete: "social_push_challenges",
    challenge_invited: "social_push_challenges",
    group_invited: "social_push_challenges",
};

// The token and preferences moved from the public user doc to users/{uid}/private/settings. Each
// field is read from the private doc, else the user doc, so a user whose app has not written the
// private doc yet still gets pushes and keeps their opt-outs.
// ponytail: the user-doc fallback can go once every active install writes the private doc.
export function pushRecipientSettings(privateSettings, userDoc) {
    const keys = ["fcm_token", "fcm_tokens", "muted_user_ids", ...Object.values(SOCIAL_PUSH_PREFERENCE_KEYS)];
    return Object.fromEntries(keys.map((key) => [key, privateSettings?.[key] ?? userDoc?.[key]]));
}

// Every device of one account: `fcm_tokens`, which each device adds itself to, and `fcm_token`, the last
// one opened, which is all an older app writes.
export function deviceTokens(settings) {
    const tokens = Array.isArray(settings?.fcm_tokens) ? settings.fcm_tokens : [];
    return [...new Set([settings?.fcm_token, ...tokens])].filter((token) => typeof token === "string" && token !== "");
}

// One message for each device. The builders below address the first.
export function messagesForDevices(message, settings) {
    return message ? deviceTokens(settings).map((token) => ({ ...message, token })) : [];
}

// FCM says the app is gone from that device, or its token was replaced: it will never work again.
export const isDeadToken = (error) => error?.code === "messaging/registration-token-not-registered";

// The change that takes dead tokens out of a private settings doc, or null when it holds none of them: the
// device may have saved a new one since.
export function planDeadTokens(settings, dead) {
    const change = {};
    const held = settings?.fcm_tokens;
    if (Array.isArray(held) && held.some((token) => dead.includes(token))) change.fcm_tokens = held.filter((token) => !dead.includes(token));
    if (dead.includes(settings?.fcm_token)) change.fcm_token = null;
    return Object.keys(change).length > 0 ? change : null;
}

// The recipient muted whoever did this. Their own doings (a finished challenge) always reach them.
export const isMuted = (notification, recipient) =>
    Array.isArray(recipient?.muted_user_ids) && recipient.muted_user_ids.includes(notification?.actor_id);

const COMMENT_PREVIEW_LENGTH = 60;

// What a doc says for someone who never gave a name.
export const NO_NAME = "Someone";

function commentPreview(notification) {
    const text = (notification.comment_text || "").trim();
    return text.length > COMMENT_PREVIEW_LENGTH
        ? `${text.slice(0, COMMENT_PREVIEW_LENGTH - 1)}…`
        : text;
}

// How urgently each social type interrupts. A like waits quietly in Notification Center; the rest
// are about someone waiting on the recipient, so they stay active (said explicitly, as the HIG asks).
// "Rest complete" is time sensitive, but that one is a local notification set in the app.
export const INTERRUPTION_LEVELS = {
    like: "passive",
    comment: "active",
    mention: "active",
    follow: "active",
    followAccepted: "active",
    follow_request: "active",
    nudge: "active",
    share: "active",
    challenge_complete: "active",
    challenge_invited: "active",
    group_invited: "active",
};

// How long APNs keeps trying a phone that is off. Without it, that is up to a month.
const HOUR_MS = 60 * 60 * 1000;
const SOCIAL_LIFESPAN_MS = 7 * 24 * HOUR_MS;
const NUDGE_LIFESPAN_MS = 24 * HOUR_MS;
const STREAK_LIFESPAN_MS = 3 * HOUR_MS;
const DIGEST_LIFESPAN_MS = 24 * HOUR_MS;
const expiresIn = (ms, now) => ({ "apns-expiration": String(Math.floor((now.getTime() + ms) / 1000)) });

// Fills a catalog key's %@ placeholders in order, for the English text sent beside the key.
export function formatLocKey(key, args) {
    let index = 0;
    return key.replace(/%@/g, () => args[index++] ?? "");
}

// The body of each social push as a key in the app's string catalog (most are the keys the
// Notifications screen already shows for the same activity) and its arguments. The device looks
// the key up, so the push arrives in the recipient's language. No title: the generic ones ("New
// like", "Mention") said less than the app's name, which the system shows instead.
// Someone with no name gets a key of their own, because an argument can't be translated.
export function activityAlert(notification) {
    const actor = notification.actor_name || NO_NAME;
    const by = (key, ...args) => (actor === NO_NAME ? { key: key.replace("%@", NO_NAME), args } : { key, args: [actor, ...args] });
    const preview = commentPreview(notification);
    switch (notification.type) {
    case "like": return by("%@ liked your workout");
    case "comment":
        // is_reply: the comment answers the recipient's own comment, not their workout.
        if (notification.is_reply === true) return by("%@ replied to your comment: \"%@\"", preview);
        return preview ? by("%@ commented: \"%@\"", preview) : by("%@ commented");
    case "mention": return preview ? by("%@ mentioned you: \"%@\"", preview) : by("%@ mentioned you");
    case "follow": return by("%@ started following you");
    case "nudge": return by("%@ nudged you to train");
    case "followAccepted": return by("%@ accepted your follow request");
    case "follow_request": return by("%@ wants to follow you");
    // comment_text: the name of the workout or plan.
    case "share": return preview ? by("%@ shared \"%@\"", preview) : by("%@ shared a workout");
    case "challenge_invited": return by("%@ asks you to join a challenge");
    case "group_invited": return by("%@ asks you to join a group");
    // comment_text: the challenge's title.
    case "challenge_complete":
        return notification.comment_text
            ? { key: "You finished %@", args: [notification.comment_text] }
            : { key: "You finished a challenge", args: [] };
    default: return null;
    }
}

// The APNs alert for a catalog key: English beside the key, for a build whose catalog lacks it.
function localizedAlert({ key, args }, title = null) {
    const alert = { body: formatLocKey(key, args), locKey: key, locArgs: args };
    if (title) Object.assign(alert, { title: formatLocKey(title.key, title.args), titleLocKey: title.key, titleLocArgs: title.args });
    return alert;
}

// Builds the push for a users/{uid}/notifications doc, or null when it should not be sent:
// no token, an unknown type, or the recipient turned that type off. `badge` is the recipient's
// unread count, read by the caller. `data.tab` is what DeepLink(pushUserInfo:) reads, so a tap lands
// on the Dashboard where the bell lives; with `session_id` and `session_author_id` as well, the
// Dashboard then opens that session. `thread-id` stacks what happened to one workout; `category` is what
// iOS shows in place of the words with previews hidden ("New comment"), from PushCategory in the app.
export function buildActivityPush(notification, recipient, badge = 1, now = new Date()) {
    const [token] = deviceTokens(recipient);
    const preferenceKey = SOCIAL_PUSH_PREFERENCE_KEYS[notification?.type];
    if (!token || !preferenceKey || recipient[preferenceKey] === false || isMuted(notification, recipient)) return null;

    const alert = localizedAlert(activityAlert(notification));
    return {
        token,
        notification: { body: alert.body },
        apns: {
            headers: expiresIn(notification.type === "nudge" ? NUDGE_LIFESPAN_MS : SOCIAL_LIFESPAN_MS, now),
            payload: {
                aps: {
                    alert,
                    badge: Math.max(1, badge),
                    sound: "default",
                    "interruption-level": INTERRUPTION_LEVELS[notification.type],
                    "thread-id": notification.session_id ? `workout_${notification.session_id}` : notification.type,
                    category: `social_${notification.type}`,
                },
            },
        },
        data: {
            tab: "dashboard",
            type: notification.type,
            session_id: notification.session_id || "",
            session_author_id: notification.session_author_id || "",
            actor_id: notification.actor_id || "",
            share_id: notification.share_id || "",
            challenge_id: notification.challenge_id || "",
            group_id: notification.group_id || "",
        },
    };
}

// The ids in `after.blocked_user_ids` that were not in `before.blocked_user_ids`, for the trigger
// that makes a block also end the blocked person's follow. Either side may lack the field.
export function newlyBlockedIds(before, after) {
    const previous = new Set(before?.blocked_user_ids ?? []);
    return [...new Set(after?.blocked_user_ids ?? [])].filter((id) => !previous.has(id));
}

// ---------------------------------------------------------------------------
// Follow requests: users/{targetId}/follow_requests/{requesterId}
// ---------------------------------------------------------------------------

// The name the app shows for a user doc, mirroring UserModel.fullNameCalculated: the submitted
// name where there is one, else the one from auth.
export function userDisplayName(user) {
    const first = user?.submitted_first_name ?? user?.first_name;
    const last = user?.submitted_last_name ?? user?.last_name;
    return [first, last].filter(Boolean).join(" ") || NO_NAME;
}

// Decides whether an update to a follow request is an acceptance to act on. Returns null unless the
// status has just become "accepted" on a request whose requester_id matches its document id (the id
// the rules pin to the requester's uid); otherwise the ids the trigger needs.
export function planFollowAccepted(before, after, params) {
    if (!after || after.status !== "accepted" || before?.status === "accepted") return null;
    const { targetId, requesterId } = params ?? {};
    if (!targetId || !requesterId || after.requester_id !== requesterId || targetId === requesterId) return null;
    return { requesterId, targetId, notificationId: `follow_accepted_${targetId}` };
}

// The users/{requesterId}/notifications doc telling the requester they were accepted, in the shape
// the app's FirebaseActivityNotificationService parses. The accepting user is the actor.
export function buildFollowAcceptedNotification(target, { targetId, requesterId }, now = new Date()) {
    const notification = {
        type: "followAccepted",
        actor_id: targetId,
        actor_name: userDisplayName(target),
        session_id: "",
        session_author_id: requesterId,
        date_created: now,
        is_read: false,
    };
    const image = target?.submitted_profile_image ?? target?.photo_url;
    if (image) notification.actor_image_url = image;
    return notification;
}

// ---------------------------------------------------------------------------
// Follow requests, live: push, removal and auto-accept
// ---------------------------------------------------------------------------

// The push for a new users/{targetId}/follow_requests/{requesterId} doc, in buildActivityPush's
// shape with type "follow_request", which the app routes to its notifications screen. Null for a
// request that is not pending, one from someone the target blocked, or when buildActivityPush would
// send nothing (no token, follows opted out).
export function buildFollowRequestPush(request, recipient, target, badge = 1) {
    if (request?.status !== "pending" || !request.requester_id) return null;
    if ((target?.blocked_user_ids ?? []).includes(request.requester_id)) return null;
    return buildActivityPush(
        { type: "follow_request", actor_name: request.requester_name, actor_id: request.requester_id },
        recipient,
        badge
    );
}

// The ids that `after.following_ids` dropped since `before`: an unfollow, a block, or a follower
// removed by the person they followed. Any pending request between the pair is then deleted.
export function removedFollowingIds(before, after) {
    const current = new Set(after?.following_ids ?? []);
    return [...new Set(before?.following_ids ?? [])].filter((id) => !current.has(id));
}

// The requester ids to accept when a profile goes from private to public, or null for any other
// update, so the trigger can return before reading any requests. `requests` are the pending docs as { id, data }; one whose requester_id disagrees with
// its document id is skipped, as planFollowAccepted would refuse it anyway.
export function planAutoAccept(before, after, requests) {
    if (before?.is_private !== true || after?.is_private !== false) return null;
    return (requests ?? [])
        .filter(({ id, data }) => data?.status === "pending" && data.requester_id === id)
        .map(({ id }) => id);
}

// Validates removeFollower's input against the caller: a non-empty id that is not the caller.
export function removeFollowerTarget(data, uid) {
    const followerId = data?.followerId;
    if (typeof followerId !== "string" || followerId.trim() === "" || followerId === uid) return null;
    return followerId;
}

// ---------------------------------------------------------------------------
// Usernames: usernames/{handle} reservations
// ---------------------------------------------------------------------------

// The handle to release after a write to users/{uid}: the old username when it changed or the
// document was deleted, else null. `after` is undefined for a delete.
export function planUsernameRelease(before, after) {
    const previous = before?.username;
    if (typeof previous !== "string" || previous === "") return null;
    return previous === after?.username ? null : previous;
}

// A reservation is released only while it still names the user who moved off it, so a handle that
// someone else has since reserved is never taken from them.
export function shouldReleaseReservation(reservation, uid) {
    return Boolean(uid) && reservation?.user_id === uid;
}

// Scheduled pushes: streak reminder and Sunday digest
// ---------------------------------------------------------------------------

// The scheduled pushes' switches, in users/{uid}/private/settings. Both are off until the person says yes
// (the app offers the streak reminder at a two-week streak; the digest is a switch in its settings).
export const SCHEDULED_PUSH_PREFERENCE_KEYS = {
    streakReminder: "social_push_streak_reminder",
    weeklyDigest: "social_push_weekly_digest",
};

// The local hour the streak reminder goes out when the user has not picked one. Must match
// PrivateUserSettings.defaultReminderHour in the app.
export const DEFAULT_REMINDER_HOUR = 19;
export const DIGEST_WEEKDAY = 0; // Sunday
export const DIGEST_HOUR = 18;
const DAY_MS = 24 * 60 * 60 * 1000;
const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

// A Firestore Timestamp, a Date, or nothing, as a Date or null.
export function toDate(value) {
    if (value instanceof Date) return value;
    return typeof value?.toDate === "function" ? value.toDate() : null;
}

// The wall-clock date ("YYYY-MM-DD"), hour (0-23) and weekday (0 = Sunday) of `date` in an IANA
// time zone, or null when the zone is missing or unknown. Intl carries the DST rules, so the hour
// is the one on the user's clock whichever side of a change they are on.
export function localTime(date, timeZone) {
    if (!timeZone || !date) return null;
    let parts;
    try {
        parts = new Intl.DateTimeFormat("en-US", {
            timeZone, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", weekday: "short",
        }).formatToParts(date);
    } catch {
        return null;
    }
    const part = (type) => parts.find((p) => p.type === type).value;
    return {
        date: `${part("year")}-${part("month")}-${part("day")}`,
        hour: Number(part("hour")),
        weekday: WEEKDAYS.indexOf(part("weekday")),
    };
}

function previousDay(isoDate) {
    const [y, m, d] = isoDate.split("-").map(Number);
    return new Date(Date.UTC(y, m - 1, d - 1)).toISOString().slice(0, 10);
}

function scheduledPushBase(settings, preferenceKey, now) {
    if (deviceTokens(settings).length === 0 || settings[preferenceKey] !== true) return null;
    return localTime(now, settings.timezone);
}

// Whether it is this user's reminder hour on their clock and they want the reminder. The
// scheduled function checks this before reading the user's streak.
export function isStreakReminderDue(settings, now) {
    const local = scheduledPushBase(settings, SCHEDULED_PUSH_PREFERENCE_KEYS.streakReminder, now);
    return !!local && local.hour === (settings.reminder_hour ?? DEFAULT_REMINDER_HOUR);
}

// Whether any of the person's breaks from training (training_breaks in the private settings, each up to the
// day they are back) has time in common with [start, end).
function touchesBreak(settings, start, end) {
    return (settings?.training_breaks ?? []).some(({ from, until } = {}) => {
        const [first, back] = [toDate(from), toDate(until)];
        return !!first && !!back && first < back && first < end && back > start;
    });
}

// Whether someone is away from training now. Nobody may nudge them then.
export function isOnTrainingBreak(settings, now) {
    return touchesBreak(settings, now, new Date(now.getTime() + 1));
}

// This week as the server can know it, from the app's WeeklyStreak copy in the private settings
// (week_streak, week_sessions, week_goal, week_ends_at, week_spares), or null when nothing would be lost by
// stopping now (maths/src/weeklyStreak.ts): a week with nothing in it never ends a streak, so neither does one
// the app hasn't been opened in, a spare week fills one that comes up short, and one with a day of a break in
// it changes nothing. An older app writes no week_spares, and is taken to hold none.
export function streakWeek(settings, now) {
    const endsAt = toDate(settings?.week_ends_at);
    const sessions = settings?.week_sessions ?? 0;
    const goal = settings?.week_goal ?? 0;
    const weeks = settings?.week_streak ?? 0;
    if (!endsAt || now >= endsAt || goal <= 0 || weeks <= 0 || sessions <= 0 || (settings.week_spares ?? 0) > 0) return null;
    if (touchesBreak(settings, new Date(endsAt.getTime() - 7 * DAY_MS), endsAt)) return null;
    return { weeks, remaining: Math.max(goal - sessions, 0), daysLeft: Math.ceil((endsAt - now) / DAY_MS) };
}

// How long a workout that was started counts as under way. The app writes only its start, so one left
// running or thrown away stops counting by itself.
const WORKOUT_UNDER_WAY_MS = 3 * HOUR_MS;

export function isWorkoutUnderWay(settings, now) {
    const startedAt = toDate(settings?.workout_started_at);
    return !!startedAt && startedAt <= now && now - startedAt < WORKOUT_UNDER_WAY_MS;
}

// The "one more session keeps your streak" push for one user, or null. Sent in the reminder hour
// when keeping the weekly streak needs a session today: as many sessions still owed as days left,
// today included, and none logged today on the user's clock. Not when more are owed than days
// remain: the streak is already gone, and the push would promise what cannot happen.
export function buildStreakReminderPush(settings, now) {
    if (!isStreakReminderDue(settings, now) || isWorkoutUnderWay(settings, now)) return null;
    const week = streakWeek(settings, now);
    if (!week || week.remaining === 0 || week.remaining !== week.daysLeft) return null;
    const lastTrained = localTime(toDate(settings.last_trained_at), settings.timezone);
    if (lastTrained && lastTrained.date === localTime(now, settings.timezone).date) return null;

    const body = week.remaining === 1
        ? { key: "One more session this week keeps your %@-week streak.", args: [String(week.weeks)] }
        : { key: "%@ more sessions this week keep your %@-week streak.", args: [String(week.remaining), String(week.weeks)] };
    const alert = localizedAlert(body, { key: "Your Week", args: [] });
    return {
        token: deviceTokens(settings)[0],
        notification: { title: alert.title, body: alert.body },
        apns: {
            headers: expiresIn(STREAK_LIFESPAN_MS, now),
            payload: { aps: { alert, sound: "default", "interruption-level": "active", category: "streak_reminder" } },
        },
        data: { tab: "training", type: "streakReminder" },
    };
}

// Whether it is 18:00 on Sunday on this user's clock and they want the digest. The scheduled
// function checks this before reading anything else about the user.
export function isWeeklyDigestDue(settings, now) {
    const local = scheduledPushBase(settings, SCHEDULED_PUSH_PREFERENCE_KEYS.weeklyDigest, now);
    return !!local && local.weekday === DIGEST_WEEKDAY && local.hour === DIGEST_HOUR;
}

// The start of the digest's week: the seven days up to now.
export function digestWindowStart(now) {
    return new Date(now.getTime() - 7 * DAY_MS);
}

// Sessions that count as training: not deleted and not a logged rest day.
export function countTrainingSessions(sessions) {
    return (sessions ?? []).filter((s) => !s.deleted_at && !s.is_rest_day).length;
}

// The Sunday digest, or null when there is no token, nobody is followed, or nobody trained.
export function buildWeeklyDigestPush(settings, { mine, circle, followingCount }, now = new Date()) {
    const [token] = deviceTokens(settings);
    if (!token || !followingCount || mine + circle === 0) return null;
    // Counts as %@ arguments: loc-args are strings, and "Workouts this week" reads right for 1 too.
    const alert = localizedAlert(
        { key: "Workouts this week: you %@, your circle %@.", args: [String(mine), String(circle)] },
        { key: "Your Week", args: [] }
    );
    return {
        token,
        notification: { title: alert.title, body: alert.body },
        apns: {
            headers: expiresIn(DIGEST_LIFESPAN_MS, now),
            payload: { aps: { alert, sound: "default", "interruption-level": "passive", category: "weekly_digest" } },
        },
        // Social, not Today ("dashboard"): the digest is about the circle.
        data: { tab: "social", type: "weeklyDigest" },
    };
}

// How many people's weeks one digest reads. A client writes the list it follows.
export const DIGEST_MOST_FOLLOWED = 300;

// Whether the digest may count this person's workouts for `uid`: each follows the other, and `uid` may see
// them, as canSeeWorkoutsOf in firestore.rules has it. `isAccepted` is whether they have `uid` as a follower.
export function countsInDigest(uid, person, isAccepted) {
    return !!person
        && (person.following_ids ?? []).includes(uid)
        && !(person.blocked_user_ids ?? []).includes(uid)
        && (person.is_private !== true || isAccepted);
}

// ---------------------------------------------------------------------------
// How often one person's doings reach another's phone
// ---------------------------------------------------------------------------

// The same thing isn't pushed twice within this: a like taken back and given again, say. A nudge is asked
// for anew each day.
const REPEAT_MS = 7 * DAY_MS;
// What one person can push to another in an hour, whatever it is. Compound's own choice.
export const PUSHES_PER_HOUR = 10;

// push_claims/{recipientId}_{actorId}: when each thing was last pushed, which only the functions read or
// write. Returns what to store, or null when this one may not be pushed. The time is the server's own.
export function planPushClaim(claim, { type, subject = "" }, nowMs) {
    const sent = Object.fromEntries(Object.entries(claim?.sent ?? {}).filter(([, ms]) => nowMs - ms < REPEAT_MS));
    const key = `${type}_${subject}`;
    if (nowMs - (sent[key] ?? -Infinity) < (type === "nudge" ? DAY_MS : REPEAT_MS)) return null;
    if (Object.values(sent).filter((ms) => nowMs - ms < HOUR_MS).length >= PUSHES_PER_HOUR) return null;
    return { ...sent, [key]: nowMs };
}

// Account deletion: everything a deleted users/{uid} leaves behind
// ---------------------------------------------------------------------------

export const USER_DELETION_BATCH_SIZE = 400;

// Turns what onUserDeleted read into the writes that remove the user from everyone else's data.
// Each list holds document paths (the ids for recipeTemplates, foods and exercises, which are also
// Storage names): followers and blockers have uid removed from following_ids / blocked_user_ids;
// sent follow requests, likes, comments, notifications, username reservations and exercises go.
// Paths under users/{uid} are dropped, as the recursive delete has already taken them, and an update
// to a missing document would fail its whole batch. Writes come back in batches of 400.
export function planUserDeletion(uid, lists = {}) {
    const own = `users/${uid}`;
    const isOwn = (path) => path === own || path.startsWith(`${own}/`);
    const writes = [];
    const deleted = new Set();
    const remove = (path) => {
        if (isOwn(path) || deleted.has(path)) return;
        deleted.add(path);
        writes.push({ type: "delete", path });
    };
    const pull = (paths, field) => {
        for (const path of new Set(paths ?? [])) {
            if (!isOwn(path)) writes.push({ type: "arrayRemove", path, field, value: uid });
        }
    };

    pull(lists.followers, "following_ids");
    pull(lists.blockers, "blocked_user_ids");
    pull(lists.likedSessions, "liked_by_user_ids");
    for (const path of lists.followRequests ?? []) remove(path);
    for (const path of lists.comments ?? []) remove(path);
    for (const path of lists.notifications ?? []) remove(path);
    for (const path of lists.usernames ?? []) remove(path);
    for (const id of lists.exercises ?? []) remove(`exercise_templates/${id}`);
    remove(`diet_plans/${uid}`);
    remove(`public_profiles/${uid}`);
    remove(`ai_usage/${uid}`);
    // Whom they followed: a private account keeps its accepted followers under itself.
    for (const id of new Set(lists.following ?? [])) remove(`users/${id}/followers/${uid}`);
    for (const path of lists.owned ?? []) remove(path);
    // A challenge someone else runs goes on without them.
    pull(lists.joinedChallenges, "member_ids");
    pull(lists.invitedChallenges, "invited_ids");
    for (const path of new Set(lists.joinedChallenges ?? [])) remove(`${path}/progress/${uid}`);

    const batches = [];
    for (let start = 0; start < writes.length; start += USER_DELETION_BATCH_SIZE) {
        batches.push(writes.slice(start, start + USER_DELETION_BATCH_SIZE));
    }
    // The upload paths the app uses: everything under users/{uid}/ (profile, workout templates, gym
    // profiles), and one file per exercise, recipe template and food, named by its id.
    const storageFiles = [
        ...(lists.exercises ?? []).map((id) => `exercises/${id}`),
        ...(lists.recipeTemplates ?? []).map((id) => `recipe_templates/${id}`),
        ...(lists.foods ?? []).map((id) => `ingredient_templates/${id}`),
    ];
    return { batches, storagePrefixes: [`${own}/`], storageFiles };
}

// Report moderation: hide a session or comment once three people have reported it
// ---------------------------------------------------------------------------

export const REPORT_HIDE_THRESHOLD = 3;
export const REPORTER_MIN_AGE_MS = 3 * DAY_MS;

// Whether an account's reports count towards hiding something: it signed in with a provider and is
// at least three days old. Anonymous accounts are free and instant, so three of them prove nothing.
// `account` is the Admin SDK's UserRecord.
export function isTrustedReporter(account, nowMs) {
    const createdAt = Date.parse(account?.metadata?.creationTime ?? "");
    return !account?.disabled && (account?.providerData?.length ?? 0) > 0 && nowMs - createdAt >= REPORTER_MIN_AGE_MS;
}

// Decides what onReportCreated writes for a new report, given every report on the same target_id
// (the new one included). Only open reports that agree on target type and author count, and each
// reporter counts once, so one person reporting three times hides nothing. Below the threshold it
// returns null. At it: the document to set hidden on (a session lives under its author, a comment
// is top level, a profile is never hidden) and the moderation_queue/{targetId} document.
export function planReportModeration(report, reports, threshold = REPORT_HIDE_THRESHOLD) {
    if (!report?.target_id || !report.target_type) return null;
    const matching = (reports ?? []).filter((other) =>
        other.status === "open"
        && other.target_id === report.target_id
        && other.target_type === report.target_type
        && (other.target_author_id ?? null) === (report.target_author_id ?? null)
    );
    const reporterIds = [...new Set(matching.map((other) => other.reporter_id).filter(Boolean))].sort();
    if (reporterIds.length < threshold) return null;

    let hidePath = null;
    if (report.target_type === "comment") hidePath = `workout_session_comments/${report.target_id}`;
    if (report.target_type === "session" && report.target_author_id) {
        hidePath = `users/${report.target_author_id}/workout_sessions/${report.target_id}`;
    }
    return {
        hidePath,
        queueId: report.target_id,
        queue: {
            target_id: report.target_id,
            target_type: report.target_type,
            target_author_id: report.target_author_id ?? null,
            reporter_ids: reporterIds,
            report_ids: matching.map((other) => other.id).filter(Boolean).sort(),
            reasons: [...new Set(matching.map((other) => other.reason).filter(Boolean))].sort(),
            hidden: hidePath !== null,
        },
    };
}

// ---------------------------------------------------------------------------
// Challenges: challenges/{id} and challenges/{id}/progress/{uid}
// ---------------------------------------------------------------------------

// Whether a write to users/{uid}/workout_sessions/{id} is the session being finished: ended_at goes
// from unset to set, on a session that is neither a rest day nor deleted. `before` is undefined for
// a session created already finished, which counts too.
export function sessionJustEnded(before, after) {
    if (!after || !after.ended_at || before?.ended_at) return false;
    return !after.is_rest_day && !after.deleted_at;
}

// The challenges a finished session counts towards: those `uid` is a member of that are running at
// `endedAt` (starts_at <= endedAt < ends_at). `challenges` are docs as { id, ...data }.
export function activeChallengesFor(challenges, uid, endedAt) {
    const at = toDate(endedAt);
    if (!uid || !at) return [];
    return (challenges ?? []).filter((challenge) => {
        const start = toDate(challenge.starts_at);
        const end = toDate(challenge.ends_at);
        return (challenge.member_ids ?? []).includes(uid) && start && end && start <= at && at < end;
    });
}

// The `kind` of a challenge with one target between everyone. Any other, or none, is a race.
export const TOGETHER = "together";

// One member's progress write for one finished session, or null when that session was already
// counted (a trigger retry). `progress` is the current progress doc or undefined. When this session
// takes the member to the target, `notification` is the challenge_complete doc for
// users/{uid}/notifications/{notificationId}, in the shape FirebaseActivityNotificationService parses.
// A challenge together has one target for everyone: `othersSessions` is what the other members have done, a full
// bar counts no more, and the last workout finishes it for everybody in `completedFor`.
export function planChallengeProgress(challenge, uid, sessionId, progress, user, now = new Date(), othersSessions = 0) {
    const counted = progress?.session_ids ?? [];
    if (counted.includes(sessionId)) return null;
    const isTogether = challenge.kind === TOGETHER;
    const own = progress?.sessions ?? 0;
    const previous = isTogether ? own + othersSessions : own;
    const target = challenge.target_sessions ?? 0;
    if (isTogether && previous >= target) return null;
    const plan = {
        progress: { sessions: own + 1, updated_at: now, session_ids: [...counted, sessionId] },
        notificationId: null,
        notification: null,
        completedFor: [],
    };
    if (target > 0 && previous < target && previous + 1 >= target) {
        plan.completedFor = isTogether ? [...new Set(challenge.member_ids ?? [])].filter(isUsableId) : [uid];
        plan.notificationId = `challenge_complete_${challenge.id}`;
        plan.notification = {
            type: "challenge_complete",
            actor_id: uid,
            actor_name: userDisplayName(user),
            session_id: "",
            session_author_id: uid,
            comment_text: challenge.title ?? "",
            challenge_id: challenge.id,
            date_created: now,
            is_read: false,
        };
    }
    return plan;
}

// One member's progress without a workout they have since kept to themselves, or null when it was never
// counted. A challenge that is over keeps its result.
export function withoutChallengeSession(challenge, sessionId, progress, now = new Date()) {
    const counted = progress?.session_ids ?? [];
    const end = toDate(challenge.ends_at);
    if (!counted.includes(sessionId) || !end || end <= now) return null;
    return {
        ...progress, sessions: Math.max((progress.sessions ?? 0) - 1, 0), updated_at: now,
        session_ids: counted.filter((id) => id !== sessionId),
    };
}

// ---------------------------------------------------------------------------
// Invites: invites/{code} { code, inviter_id, date_created, uses, max_uses }
// ---------------------------------------------------------------------------

// Mirrors InviteCode in the app and the invites rule: 8 characters, no 0/O or 1/I/L.
export const INVITE_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
export const INVITE_CODE_LENGTH = 8;
export const INVITE_MAX_USES = 50;

// The code acceptInvite was sent, uppercased with spaces and dashes dropped, or null if it is not
// a code at all.
export function normaliseInviteCode(raw) {
    if (typeof raw !== "string") return null;
    const code = raw.toUpperCase().replace(/[\s-]/g, "");
    if (code.length !== INVITE_CODE_LENGTH) return null;
    return [...code].every((c) => INVITE_CODE_ALPHABET.includes(c)) ? code : null;
}

// Whether `id` can name a document. A client's list can hold anything, and one bad id must not stop the rest.
export function isUsableId(id) {
    return typeof id === "string" && id.length > 0 && id.length <= 128 && !id.includes("/") && id !== "." && id !== ".." && !/^__.*__$/.test(id);
}

// What a write to a challenge (or a group) asks of people, or null when it asks nobody anything new. Everyone it
// put in member_ids or invited_ids is someone to ask, except one who was asked already and moved themselves,
// which the rules let only that person do. Someone already in it stays, whoever they follow now.
export function newlyAsked(before, after) {
    const was = new Set([...(before?.member_ids ?? []), ...(before?.invited_ids ?? []), after?.owner_id]);
    const put = (after?.member_ids ?? []).filter((id) => !was.has(id));
    const asked = (after?.invited_ids ?? []).filter((id) => !was.has(id));
    const people = [...new Set([...put, ...asked])];
    return people.length > 0 ? { put, people } : null;
}

// The lists of `current` once `people` are asked and not in it: only those in `allowedIds`, so that a stranger
// can't be asked. `invited` are the ones who really were. Someone who isn't allowed is out of it even where they
// said yes before this ran.
export function planAsking({ put, people }, current, allowedIds) {
    const allowed = new Set(allowedIds);
    const members = (current?.member_ids ?? [])
        .filter((id) => isUsableId(id) && !put.includes(id) && (!people.includes(id) || allowed.has(id)));
    const waiting = (current?.invited_ids ?? []).filter((id) => isUsableId(id) && !people.includes(id));
    const listed = new Set([...(current?.member_ids ?? []), ...(current?.invited_ids ?? [])]);
    const invited = people.filter((id) => isUsableId(id) && allowed.has(id) && listed.has(id) && !members.includes(id));
    return { member_ids: members, invited_ids: [...waiting, ...invited], invited };
}

// users/{memberId}/notifications/challenge_invited_{id} or group_invited_{id}: the owner asks them to join.
// Without the title or the name, which are the owner's words. `kind` is "challenge" or "group".
export function buildInvitedNotification(kind, id, ownerId, owner, memberId, now = new Date()) {
    const notification = {
        type: `${kind}_invited`,
        actor_id: ownerId,
        actor_name: userDisplayName(owner),
        session_id: "",
        session_author_id: memberId,
        [`${kind}_id`]: id,
        date_created: now,
        is_read: false,
    };
    const image = owner?.submitted_profile_image ?? owner?.photo_url;
    if (image) notification.actor_image_url = image;
    return notification;
}

// What a group becomes when `uid` is no longer in it, or null when nobody is left. One who owned it leaves it to
// whoever has been in it longest.
export function groupWithout(group, uid) {
    const members = (group?.member_ids ?? []).filter((id) => id !== uid);
    if (members.length === 0) return null;
    return {
        member_ids: members,
        invited_ids: (group.invited_ids ?? []).filter((id) => id !== uid),
        owner_id: group.owner_id === uid ? members[0] : group.owner_id,
    };
}

// Who has to go from a group two people share, or are asked into, when one blocks the other: the one blocked
// where the blocker owns it or they are only asked, else the blocker, who can't put out anyone else. Null when they
// don't share it.
export function whoLeavesAfterBlock(group, blockerId, blockedId) {
    const people = [...(group?.member_ids ?? []), ...(group?.invited_ids ?? [])];
    if (!people.includes(blockerId) || !people.includes(blockedId)) return null;
    const isOnlyAsked = !(group.member_ids ?? []).includes(blockedId);
    return group.owner_id === blockerId || isOnlyAsked ? blockedId : blockerId;
}

// Of `ids`, those who neither blocked anyone in `others` nor were blocked by them. `blocks` maps each person to
// whom they block.
export function withoutBlocks(ids, others, blocks) {
    const clash = (a, b) => (blocks[a] ?? []).includes(b) || (blocks[b] ?? []).includes(a);
    return ids.filter((id) => !others.some((other) => other !== id && clash(id, other)));
}

// Decides what accepting an invite does, from the docs acceptInvite read in its transaction.
// Returns { error: [httpsErrorCode, message] } to refuse, else each direction of the follow as
// "already" (nothing to write), "follow" (arrayUnion into following_ids) or "request" (a pending
// follow request, because the person to be followed is private), plus whether this counts as a use
// of the invite. A repeat acceptance that changes nothing does not use one up.
export function planInviteAcceptance({ callerId, invite, inviter, invitee }) {
    if (!invite) return { error: ["not-found", "That invite code doesn't exist."] };
    const inviterId = invite.inviter_id;
    if (!inviter) return { error: ["not-found", "That invite code doesn't exist."] };
    if (inviterId === callerId) return { error: ["failed-precondition", "That's your own invite."] };
    if ((inviter.blocked_user_ids ?? []).includes(callerId) || (invitee?.blocked_user_ids ?? []).includes(inviterId)) {
        return { error: ["permission-denied", "That invite isn't available."] };
    }

    const direction = (follower, followedId, followed) => {
        if ((follower?.following_ids ?? []).includes(followedId)) return "already";
        return followed?.is_private === true ? "request" : "follow";
    };
    const inviteeFollows = direction(invitee, inviterId, inviter);
    const inviterFollows = direction(inviter, callerId, invitee);
    const countsUse = inviteeFollows !== "already" || inviterFollows !== "already";
    if (countsUse && (invite.uses ?? 0) >= (invite.max_uses ?? INVITE_MAX_USES)) {
        return { error: ["resource-exhausted", "That invite has been used too many times."] };
    }
    return { inviterId, inviteeFollows, inviterFollows, countsUse };
}

// A direction of the plan as the app reads it: a request is "requested", anything else "following".
export function inviteOutcome(direction) {
    return direction === "request" ? "requested" : "following";
}

// users/{followedId}/notifications/follow_{followerId}, the doc the app writes itself on a follow,
// so acceptInvite's follows reach the bell and push the same way.
export function buildFollowNotification(follower, { followerId, followedId }, now = new Date()) {
    const notification = {
        type: "follow",
        actor_id: followerId,
        actor_name: userDisplayName(follower),
        session_id: "",
        session_author_id: followedId,
        date_created: now,
        is_read: false,
    };
    const image = follower?.submitted_profile_image ?? follower?.photo_url;
    if (image) notification.actor_image_url = image;
    return notification;
}

// users/{targetId}/follow_requests/{requesterId}, in FollowRequestModel's shape.
export function buildInviteFollowRequest(requester, requesterId, now = new Date()) {
    return {
        requester_id: requesterId,
        requester_name: userDisplayName(requester),
        requester_image_url: requester?.submitted_profile_image ?? requester?.photo_url ?? null,
        date_created: now,
        status: "pending",
    };
}

// MARK: - Web share page
// /s/{authorId}/{sessionId} on Hosting renders one finished session as a static page. Everything
// the page prints goes through escapeHtml; the only person on it is the author, by first name and
// avatar, as on the in-app share card.

export const APP_STORE_URL = "https://apps.apple.com/app/dialedin"; // placeholder until the listing is live

const ID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

export function escapeHtml(value) {
    return String(value ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
}

// "/s/{authorId}/{sessionId}" as ids, or null for any other path.
export function parseSessionPath(path) {
    const parts = String(path ?? "").split("/").filter(Boolean);
    if (parts.length !== 3 || parts[0] !== "s" || !ID_PATTERN.test(parts[1]) || !ID_PATTERN.test(parts[2])) return null;
    return { authorId: parts[1], sessionId: parts[2] };
}

// Whether the page may show `session` at all: a public author, and a finished session that is
// neither deleted nor hidden by moderation.
export function isSessionShareable(session, author) {
    return Boolean(session && author && author.is_private !== true && session.hidden !== true
        && !session.deleted_at && session.ended_at);
}

const workingSets = (exercise) => (exercise?.sets ?? []).filter((set) => !set.isWarmup);
const counts = (session) => session.ended_at && !session.is_rest_day && !session.deleted_at;

// The best completed working set of one exercise across `sessions` as [value, reps], or null.
// Mirrors WorkoutSessionHighlights.best: weight then reps for weighted lifts, the largest reps,
// time or distance otherwise.
function bestMark(templateId, mode, sessions) {
    const sets = sessions.filter((s) => s.ended_at).flatMap((s) => s.exercises ?? [])
        .filter((e) => e.template_id === templateId).flatMap(workingSets).filter((set) => set.completed_at);
    if (mode === "weightReps") {
        let best = null;
        for (const set of sets) {
            const mark = [set.weight_kg ?? 0, set.reps ?? 0];
            if (!best || mark[0] > best[0] || (mark[0] === best[0] && mark[1] > best[1])) best = mark;
        }
        return best && best[0] > 0 ? best : null;
    }
    const field = { repsOnly: "reps", timeOnly: "duration_sec", distanceTime: "distance_meters" }[mode];
    const values = sets.map((set) => set[field]).filter((v) => typeof v === "number");
    const top = values.length ? Math.max(...values) : 0;
    return top > 0 ? [top, 0] : null;
}

function describeMark([value, reps], mode) {
    const oneDp = (n) => String(Math.round(n * 10) / 10);
    switch (mode) {
        case "weightReps": return `${oneDp(value)} kg × ${reps}`;
        case "repsOnly": return `${Math.trunc(value)} reps`;
        case "timeOnly": return `${Math.floor(value / 60)}:${String(Math.trunc(value % 60)).padStart(2, "0")}`;
        default: return value >= 1000 ? `${oneDp(value / 1000)} km` : `${Math.trunc(value)} m`;
    }
}

// "Bench Press 100 kg × 5" for each exercise that beat every earlier finished session, at most
// `limit`. A first-ever lift is not a record. The JS twin of WorkoutSessionHighlights.personalRecords.
export function personalRecordLines(session, priorSessions, limit = 3) {
    const start = toDate(session.date_created);
    const earlier = priorSessions.filter((s) => counts(s) && s.id !== session.id && toDate(s.date_created) < start);
    const seen = new Set();
    const lines = [];
    for (const exercise of session.exercises ?? []) {
        if (seen.has(exercise.template_id) || lines.length >= limit) continue;
        seen.add(exercise.template_id);
        const now = bestMark(exercise.template_id, exercise.tracking_mode, [session]);
        const before = bestMark(exercise.template_id, exercise.tracking_mode, earlier);
        if (now && before && (now[0] > before[0] || (now[0] === before[0] && now[1] > before[1]))) {
            lines.push(`${exercise.name} ${describeMark(now, exercise.tracking_mode)}`);
        }
    }
    return lines;
}

// Everything the page prints, as plain strings, before escaping.
export function sessionPageContent(session, author, recordLines = []) {
    const start = toDate(session.date_created);
    const end = toDate(session.ended_at);
    // Paused time is left out, as it is in the app. Sessions saved before the field existed have none.
    const paused = Math.floor(session.paused_seconds ?? 0);
    const seconds = start && end ? Math.max(0, Math.floor((end - start) / 1000) - paused) : null;
    const hours = Math.floor((seconds ?? 0) / 3600);
    const minutes = Math.floor(((seconds ?? 0) % 3600) / 60);
    const volume = (session.exercises ?? []).flatMap(workingSets).reduce((sum, set) => sum + (set.weight_kg ?? 0) * (set.reps ?? 0), 0);
    const avatar = author.submitted_profile_image ?? author.photo_url;
    return {
        firstName: author.submitted_first_name || author.first_name || null,
        // Only https images: the URL lands in src and og:image.
        avatarURL: typeof avatar === "string" && avatar.startsWith("https://") ? avatar : null,
        sessionName: session.name || "Workout",
        // ponytail: UTC date; the author's zone is in private settings, read it if midnight sessions land on the wrong day.
        dateText: start ? start.toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric", timeZone: "UTC" }) : null,
        durationText: seconds === null ? null : hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`,
        volumeText: volume > 0 ? `${Math.round(volume).toLocaleString("en-US")} kg` : null,
        personalRecordLines: recordLines,
        // The weekly streak stamped at finish. Older sessions carry a day streak in streak_count,
        // which is not shown: its number meant something else.
        streakText: session.week_streak_count > 1 ? `${session.week_streak_count}-week streak` : null,
    };
}

const PAGE_STYLE = `body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;background:#f2f2f7;color:#1c1c1e}
main{max-width:480px;margin:0 auto;padding:32px 16px}.card{background:#fff;border-radius:20px;padding:24px}
.author{display:flex;align-items:center;gap:12px}.author img{width:48px;height:48px;border-radius:50%;object-fit:cover}
h1{font-size:28px;margin:16px 0 4px}.date{color:#6e6e73;margin:0}.stats{display:flex;gap:24px;margin:20px 0}
.stats b{display:block;font-size:22px}.prs{padding-left:20px}.badge{display:inline-block;margin-top:24px;padding:12px 20px;border-radius:10px;background:#000;color:#fff;text-decoration:none}
@media (prefers-color-scheme:dark){body{background:#000;color:#f2f2f7}.card{background:#1c1c1e}.date{color:#98989d}.badge{background:#fff;color:#000}}`;

function page({ title, description, url, image, body }) {
    const meta = [
        ["og:title", title], ["og:description", description], ["og:type", "website"], ["og:site_name", "DialedIn"],
        ...(url ? [["og:url", url]] : []), ...(image ? [["og:image", image]] : []),
    ].map(([p, c]) => `<meta property="${p}" content="${escapeHtml(c)}">`).join("\n");
    return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escapeHtml(title)}</title><meta name="description" content="${escapeHtml(description)}">
${meta}
<meta name="twitter:card" content="summary">
<style>${PAGE_STYLE}</style></head>
<body><main>${body}
<a class="badge" href="${escapeHtml(APP_STORE_URL)}">Download on the App Store</a></main></body></html>`;
}

// The page for a shareable session, or null when the author is private or the session hidden,
// deleted or unfinished — the caller answers 404 with notFoundPageHtml().
export function buildSessionPageHtml({ session, author, recordLines = [], url = null }) {
    if (!isSessionShareable(session, author)) return null;
    const c = sessionPageContent(session, author, recordLines);
    const who = c.firstName ?? "Someone";
    const stats = [["Duration", c.durationText], ["Volume", c.volumeText]].filter(([, v]) => v);
    const description = [c.dateText, c.durationText, c.volumeText, c.personalRecordLines.length ? `${c.personalRecordLines.length} PR${c.personalRecordLines.length > 1 ? "s" : ""}` : null, c.streakText]
        .filter(Boolean).join(" · ");
    const body = `<article class="card">
<div class="author">${c.avatarURL ? `<img src="${escapeHtml(c.avatarURL)}" alt="">` : ""}<strong>${escapeHtml(who)}</strong></div>
<h1>${escapeHtml(c.sessionName)}</h1>
${c.dateText ? `<p class="date">${escapeHtml(c.dateText)}</p>` : ""}
${stats.length ? `<div class="stats">${stats.map(([k, v]) => `<div><b>${escapeHtml(v)}</b>${k}</div>`).join("")}</div>` : ""}
${c.personalRecordLines.length ? `<h2>Personal records</h2><ul class="prs">${c.personalRecordLines.map((l) => `<li>${escapeHtml(l)}</li>`).join("")}</ul>` : ""}
${c.streakText ? `<p>🔥 ${escapeHtml(c.streakText)}</p>` : ""}
</article>`;
    return page({ title: `${who}'s ${c.sessionName} on DialedIn`, description, url, image: c.avatarURL, body });
}

// Every refusal looks the same, so the page does not reveal whether a session exists.
export function notFoundPageHtml() {
    return page({ title: "Workout not found · DialedIn", description: "This workout isn't available.", body: `<article class="card"><h1>Workout not found</h1><p>This workout is private or no longer available.</p></article>` });
}

// ---------------------------------------------------------------------------
// Open Food Facts
// ---------------------------------------------------------------------------

// Full-text search. `world.openfoodfacts.org/api/v2/search` ignores `search_terms` (it only
// filters by tags) and returned the most-scanned products for every query, which the relevance
// filter then threw away, so every search came back empty. `/cgi/search.pl` does match text but
// is rate-limited to the point of serving an HTML "temporarily unavailable" page.
export const OFF_SEARCH_URL = "https://search.openfoodfacts.org/search";
export const OFF_SEARCH_FIELDS = "code,product_name,brands,nutriments,serving_size,serving_quantity,image_front_small_url";

// Each app nutrient, the OFF nutriment names it may be stored under (first found wins), and the
// factor from OFF's unit to the app's. OFF normalises every `_100g` value to grams, so a
// milligram field is ×1000 and a microgram field ×1,000,000; iron at 0.012 g is 12 mg.
const G = 1;
const MG = 1_000;
const MCG = 1_000_000;
export const OFF_NUTRIENTS = [
    ["protein", ["proteins"], G],
    ["carbs", ["carbohydrates"], G],
    ["fatTotal", ["fat"], G],
    ["fatSaturated", ["saturated-fat"], G],
    ["fiber", ["fiber"], G],
    ["sugar", ["sugars"], G],
    ["sodiumMg", ["sodium"], MG],
    ["potassiumMg", ["potassium"], MG],
    ["calciumMg", ["calcium"], MG],
    ["ironMg", ["iron"], MG],
    ["magnesiumMg", ["magnesium"], MG],
    ["zincMg", ["zinc"], MG],
    ["phosphorusMg", ["phosphorus"], MG],
    ["manganeseMg", ["manganese"], MG],
    ["copperMg", ["copper"], MG],
    ["chlorideMg", ["chloride"], MG],
    ["cholesterolMg", ["cholesterol"], MG],
    ["caffeineMg", ["caffeine"], MG],
    ["vitaminCMg", ["vitamin-c"], MG],
    ["vitaminEMg", ["vitamin-e"], MG],
    ["vitaminB6Mg", ["vitamin-b6"], MG],
    ["thiaminMg", ["vitamin-b1", "thiamin"], MG],
    ["riboflavinMg", ["vitamin-b2", "riboflavin"], MG],
    ["niacinMg", ["vitamin-pp", "niacin"], MG],
    ["pantothenicAcidMg", ["pantothenic-acid"], MG],
    ["vitaminAMcg", ["vitamin-a"], MCG],
    ["vitaminDMcg", ["vitamin-d"], MCG],
    ["vitaminKMcg", ["vitamin-k"], MCG],
    ["vitaminB12Mcg", ["vitamin-b12"], MCG],
    ["biotinMcg", ["biotin", "vitamin-b7"], MCG],
    ["folateMcg", ["vitamin-b9", "folates"], MCG],
    ["iodineMcg", ["iodine"], MCG],
    ["seleniumMcg", ["selenium"], MCG],
];

// Brands as people read them. search-a-licious returns an array of tags, each with its language first
// ("xx:Tayto"); the product API returns a comma-separated string.
function offBrandName(brands) {
    const names = Array.isArray(brands) ? brands : (brands ?? "").split(",");
    return names.map((name) => name.trim().replace(/^[a-z]{2}:/, "")).filter(Boolean).join(", ") || null;
}

// One search hit as the app's `foodSearch` row, or null for a hit with no name. Energy falls back
// to kilojoules when a product only lists those.
export function offProductToFood(product) {
    const name = (product.product_name ?? "").trim();
    if (!name) return null;
    const nutriments = product.nutriments ?? {};
    const per100g = (key) => {
        const value = nutriments[`${key}_100g`];
        return typeof value === "number" && Number.isFinite(value) ? value : null;
    };
    const kj = per100g("energy-kj") ?? per100g("energy");
    const food = {
        // The barcode, so the app can give a product the same id however it was found.
        code: product.code ?? null,
        name,
        brandName: offBrandName(product.brands),
        imageURL: product.image_front_small_url ?? null,
        servingWeight: typeof product.serving_quantity === "number" ? product.serving_quantity : (Number(product.serving_quantity) || null),
        servingSize: product.serving_size ?? null,
        calories: per100g("energy-kcal") ?? (kj != null ? kj / 4.184 : null),
    };
    for (const [appKey, offKeys, factor] of OFF_NUTRIENTS) {
        const value = offKeys.map(per100g).find((v) => v != null);
        food[appKey] = value != null ? value * factor : null;
    }
    return food;
}

// The OFF country tag the app sent ("en:ireland"), or null for anything else. It is put into
// the search query, so only the tag's own shape gets through.
export function offCountryTag(value) {
    return typeof value === "string" && /^en:[a-z]+(?:-[a-z]+)*$/.test(value) ? value : null;
}

// What was typed, as plain words. The search reads Lucene's query language, so "oats: honey" named a field
// called oats and "crisps (salt" was no query at all: both were refused.
export function offSearchWords(query) {
    return query.replace(/[:()[\]{}"^~*?\\/+!<>=|]|&&/g, " ").replace(/(^|\s)-+/g, " ")
        .replace(/\b(?:AND|OR|NOT|TO)\b/g, (word) => word.toLowerCase()).replace(/\s+/g, " ").trim();
}

// The `langs` the search matches names in: the app's language, then English, which most
// products carry whatever their market. Anything that is not a two-letter code reads as English.
export function offSearchLangs(value) {
    const lang = typeof value === "string" && /^[a-z]{2}$/.test(value) ? value : "en";
    return lang === "en" ? "en" : `${lang},en`;
}

// One search's results: the user's country first, then the rest of the world, each product
// once, and only those with a calorie figure. Searching the world alone put French apple
// turnovers first for "apple" in Ireland, and a product with no calories logs as nothing.
export function mergeSearchHits(local, global, limit = 20) {
    const seen = new Set();
    const merged = [];
    for (const food of [...local, ...global]) {
        const key = food.code ?? food.name;
        if (food.calories == null || seen.has(key)) continue;
        seen.add(key);
        merged.push(food);
        if (merged.length === limit) break;
    }
    return merged;
}

export const STRAVA_TOKEN_URL = "https://www.strava.com/api/v3/oauth/token";

// The token form posted to Strava, or null when the request names neither a code to
// exchange nor a refresh token. The secret is added here, server side, so it never reaches the app.
export function stravaTokenForm(data, clientSecret) {
    const clientId = typeof data?.clientId === "string" ? data.clientId.trim() : "";
    if (!clientId) return null;
    const base = { client_id: clientId, client_secret: clientSecret };
    if (typeof data.code === "string" && data.code) {
        return { ...base, code: data.code, grant_type: "authorization_code" };
    }
    if (typeof data.refreshToken === "string" && data.refreshToken) {
        return { ...base, refresh_token: data.refreshToken, grant_type: "refresh_token" };
    }
    return null;
}

// Strava answers a revoked or invalid grant with 400 or 401; the app disconnects on
// permission-denied. Anything else is worth retrying later.
export function stravaTokenErrorCode(status) {
    return status === 400 || status === 401 ? "permission-denied" : "unavailable";
}

export const STRAVA_API = "https://www.strava.com/api/v3";
export const STRAVA_REVOKE_URL = "https://www.strava.com/oauth/revoke";

// Whether a token response's scope lets Compound upload. Strava has sent both comma- and
// space-delimited lists; a response with no scope at all is taken at its word.
export function grantsUpload(scope) {
    if (scope == null) return true;
    return String(scope).split(/[,\s]+/).includes("activity:write");
}

// What the app reads of an athlete: name and avatar for "Connected as".
export function stravaAthlete(athlete) {
    return { id: athlete.id, firstname: athlete.firstname ?? "", lastname: athlete.lastname ?? "", profile: athlete.profile ?? "" };
}

// The webhook body, checked and reduced to the fields Compound uses, or null when it is not a
// Strava event. Webhooks are unsigned, so nothing here is trusted beyond triggering a check.
export function parseStravaWebhook(body) {
    if (!body || typeof body !== "object") return null;
    const { object_type: objectType, aspect_type: aspectType, object_id: objectId, owner_id: ownerId } = body;
    if (!["activity", "athlete"].includes(objectType) || !["create", "update", "delete"].includes(aspectType)) return null;
    if (!Number.isFinite(objectId) || !Number.isFinite(ownerId)) return null;
    const updates = body.updates && typeof body.updates === "object" ? body.updates : {};
    return { object_type: objectType, aspect_type: aspectType, object_id: objectId, owner_id: ownerId, updates };
}

// Webhooks are unsigned, so anyone can send a deauthorization. One that names a connected athlete
// forces a token refresh; no athlete's connection is checked that way more than once an hour. A real
// one that lands inside the hour is found at the next refresh of the token.
export const STRAVA_RECHECK_MS = 60 * 60 * 1000;
export function shouldCheckStrava(connection, nowMs) {
    if (!connection) return false;
    return nowMs - (toDate(connection.revocation_checked_at)?.getTime() ?? 0) >= STRAVA_RECHECK_MS;
}

// The athlete revoked Compound on strava.com. Strava sends "false" as a string.
export function isDeauthorization(event) {
    return event.object_type === "athlete" && event.aspect_type === "update"
        && String(event.updates?.authorized) === "false";
}

export function basicAuthHeader(clientId, clientSecret) {
    return `Basic ${Buffer.from(`${clientId}:${clientSecret}`).toString("base64")}`;
}

// Strava tokens last six hours; one expiring within the minute is refreshed first.
export function stravaTokenNeedsRefresh(expiresAt, nowSeconds) {
    return !(expiresAt > nowSeconds + 60);
}

// ---------------------------------------------------------------------------
// Public profiles: public_profiles/{uid}, what other people may see of users/{uid}
// ---------------------------------------------------------------------------

// Everything else on the profile stays with its owner: email, phone number, date of birth, body
// details, block list, consents. Add a field here only if a screen shows it about someone else.
// The names and types are the profile's own, so the apps decode both with the same model.
export const PUBLIC_PROFILE_FIELDS = [
    "user_id", "display_name", "first_name", "last_name", "submitted_first_name", "submitted_last_name",
    "photo_url", "submitted_profile_image", "username", "is_private", "creation_date", "following_ids",
    "weekly_session_goal", "did_complete_onboarding",
];

export function publicProfile(user, uid) {
    const shown = Object.fromEntries(PUBLIC_PROFILE_FIELDS.filter((key) => user[key] != null).map((key) => [key, user[key]]));
    // The apps cannot decode a profile without these two.
    return { did_complete_onboarding: false, ...shown, user_id: uid };
}

// Whether a write to users/{uid} changed anything other people see.
export function publicProfileChanged(before, after) {
    if (!before || !after) return true;
    const text = (user) => JSON.stringify(PUBLIC_PROFILE_FIELDS.map((key) => {
        const value = user[key] ?? null;
        return toDate(value)?.getTime() ?? value;
    }));
    return text(before) !== text(after);
}

// Whether a profile has just gone private: the people following it then are its accepted followers.
export function wentPrivate(before, after) {
    return after?.is_private === true && before?.is_private !== true;
}

// The followers a private profile starts with: everyone following it that it has not blocked.
export function initialFollowers(uid, user, followerIds) {
    const blocked = new Set(user?.blocked_user_ids ?? []);
    return [...new Set(followerIds)].filter((id) => id !== uid && !blocked.has(id));
}

// ---------------------------------------------------------------------------
// Notifications: who they really come from
// ---------------------------------------------------------------------------

// A client writes the actor's name and picture on the notification it sends, and could write anyone's.
// Returns what to change so that both are the actor's own, or null when they already are.
export function actorCorrection(notification, actor) {
    const name = userDisplayName(actor);
    const pictures = [actor?.submitted_profile_image, actor?.photo_url].filter(Boolean);
    const change = {};
    if (notification.actor_name !== name) change.actor_name = name;
    if (notification.actor_image_url && !pictures.includes(notification.actor_image_url)) change.actor_image_url = pictures[0] ?? null;
    return Object.keys(change).length > 0 ? change : null;
}

// The same for a comment, whose own fields hold its author's name and picture.
export function commentAuthorCorrection(comment, author) {
    const change = actorCorrection({ actor_name: comment.author_name, actor_image_url: comment.author_image_url }, author);
    // No name is stored as none: each app has its own word for that.
    if (change?.actor_name === NO_NAME) change.actor_name = null;
    if (!change || (change.actor_name === null && comment.author_name == null && !("actor_image_url" in change))) return null;
    return Object.fromEntries(Object.entries(change).map(([key, value]) => [key.replace("actor_", "author_"), value]));
}

// What a notification sent by a client is about: where to read it, and what it is called in push_claims.
// Null for the kinds the functions write, whose words are theirs. A `path` of null is one that can't be
// real. The apps name a comment's notification after the comment (commentNotificationPaths).
export function notificationSource(notification, notificationId, recipientId) {
    const { type, actor_id: actorId } = notification;
    const at = (subject, path) => ({ subject, path: [actorId, recipientId, subject].every(isPlainId) ? path : null });
    switch (type) {
    case "like": return at(notification.session_id, `users/${recipientId}/workout_sessions/${notification.session_id}`);
    case "follow": return at(recipientId, `users/${actorId}`);
    case "share": return at(notification.share_id, `shares/${notification.share_id}`);
    case "comment":
    case "mention": {
        const commentId = notificationId.startsWith(`${type}_`) ? notificationId.slice(type.length + 1) : "";
        return at(commentId, `workout_session_comments/${commentId}`);
    }
    default: return null;
    }
}

// Whether it happened and may be told to them, going by the document it is about, and the words that document
// gives it. A share is for somebody who follows the sender. A comment is told to the workout's author and to
// whoever wrote `parent`, the comment on the same workout that it answers. A mention is told to them, to a
// follower, and to somebody who `hasCommented` on that workout.
export function notificationFacts(notification, source, recipientId, { recipient, parent, hasCommented } = {}) {
    const actorId = notification.actor_id;
    const isFollower = (recipient?.following_ids ?? []).includes(actorId);
    const isComment = () => source.author_id === actorId && source.session_id === notification.session_id && !source.deleted_at;
    const isReal = {
        like: () => (source.liked_by_user_ids ?? []).includes(actorId),
        follow: () => (source.following_ids ?? []).includes(recipientId),
        share: () => source.from_user_id === actorId && source.to_user_id === recipientId && isFollower,
        comment: () => isComment() && (source.session_author_id === recipientId
            || (parent?.author_id === recipientId && isSameWorkout(parent, source))),
        mention: () => isComment() && (source.mentioned_user_ids ?? []).includes(recipientId)
            && (isFollower || source.session_author_id === recipientId || !!hasCommented),
    }[notification.type];
    if (!source || !isReal()) return { isReal: false, text: null };
    const text = notification.type === "share" ? source.payload?.name : source.text;
    return { isReal: true, text: typeof text === "string" && text ? text : null };
}

// Whether two comments are on the same workout. Both names count: a workout's id is only its author's.
export const isSameWorkout = (one, other) => one.session_id === other.session_id && one.session_author_id === other.session_author_id;

// Whether a comment was deleted by its author and still holds what it said.
export const keepsDeletedWords = (comment) => !!comment?.deleted_at && (!!comment.text || (comment.mentioned_user_ids ?? []).length > 0);

// The notifications that quote a comment, which the apps name after it: to the workout's author, the author
// of the comment it answers and everyone mentioned. A client writes these ids, so anything that could not
// be one is left out.
export function commentNotificationPaths(id, comment, parentAuthorId) {
    const people = [comment.session_author_id, parentAuthorId, ...[comment.mentioned_user_ids ?? []].flat()];
    return [...new Set(people)].filter(isPlainId)
        .flatMap((uid) => ["comment", "mention"].map((type) => `users/${uid}/notifications/${type}_${id}`));
}

export const isPlainId = (id) => typeof id === "string" && /^(?!__)[\w-]{1,128}$/.test(id);

// ---------------------------------------------------------------------------
// AI limits: ai_usage/{uid} = { day, counts: { [function]: n }, recent: [epoch ms], estimates: { day, count } }
// ---------------------------------------------------------------------------

// Calls each person may make in a UTC day: far more than a day of logging needs, and a ceiling on
// what one account can cost.
export const AI_DAILY_LIMITS = { foodAnalyze: 60, mealDescribe: 100, nutritionLabelAnalyze: 60, imageGenerate: 10 };
// Meal estimates, from words or a photo together, that someone who doesn't subscribe gets in a day of their own
// (owner, 2 Jan 2027: "3 per day for now"). Reading a label isn't one.
export const FREE_DAILY_ESTIMATES = 3;
export const AI_BURST_LIMIT = 10;
const AI_BURST_WINDOW_MS = 60_000;

// The longest input each takes: characters of text, or of base64 for the photo (about 7.5 MB).
export const AI_INPUT_LIMITS = { imageBase64: 10_000_000, description: 2_000, note: 500, labelText: 10_000, prompt: 1_000 };

// `estimate` is given for a meal estimate alone: { today, subscriber }, `today` being the user's date. That
// comes from a time zone they can set, so it only moves forward: going back a day keeps the later day's count.
export function planAiUsage(usage, name, nowMs, estimate) {
    const day = new Date(nowMs).toISOString().slice(0, 10);
    const counts = usage?.day === day ? (usage.counts ?? {}) : {};
    const recent = (usage?.recent ?? []).filter((ms) => nowMs - ms < AI_BURST_WINDOW_MS);
    const used = counts[name] ?? 0;
    if (used >= AI_DAILY_LIMITS[name]) return { allowed: false, reason: "quota", limit: AI_DAILY_LIMITS[name] };
    if (recent.length >= AI_BURST_LIMIT) return { allowed: false, reason: "burst", limit: AI_BURST_LIMIT };
    const next = { day, counts: { ...counts, [name]: used + 1 }, recent: [...recent, nowMs] };
    const before = usage?.estimates;
    if (!estimate) return { allowed: true, next: before ? { ...next, estimates: before } : next };
    const estimateDay = before?.day > estimate.today ? before.day : estimate.today;
    const estimates = before?.day === estimateDay ? before.count : 0;
    if (!estimate.subscriber && estimates >= FREE_DAILY_ESTIMATES) return { allowed: false, reason: "free", limit: FREE_DAILY_ESTIMATES };
    return { allowed: true, next: { ...next, estimates: { day: estimateDay, count: estimates + 1 } } };
}

// The text a callable was sent under `key`, refused when it is missing, blank or too long.
export function aiInput(data, key) {
    const value = data?.[key];
    if (typeof value !== "string" || value.trim().length === 0) throw new HttpsError("invalid-argument", `${key} is required`);
    if (value.length > AI_INPUT_LIMITS[key]) throw new HttpsError("invalid-argument", `${key} is too long`);
    return value;
}

// As `aiInput`, for text that may be left out: undefined when it is missing or blank.
export function optionalAiInput(data, key) {
    const value = data?.[key];
    return value == null || (typeof value === "string" && !value.trim()) ? undefined : aiInput(data, key).trim();
}

// The English name of a language code such as "es", for a prompt. Anything that isn't one is left out.
export function languageName(code) {
    if (typeof code !== "string" || !/^[a-z]{2,3}$/.test(code)) return undefined;
    return new Intl.DisplayNames(["en"], { type: "language", fallback: "none" }).of(code);
}

// Guest accounts: who has not been back for a year
// ---------------------------------------------------------------------------

// The app tells guests this length of time (AuthView), and so must the Privacy Policy.
export const GUEST_UNUSED_DAYS = 365;

// Whether this is a guest account that nobody has used for a year, so that it can be deleted for good.
// `account` is the Admin SDK's UserRecord. A guest has no way to sign in: linking Apple or Google adds a
// provider. The app can't reach the server at all without refreshing its ID token each hour, so one moment
// online moves lastRefreshTime, whatever was done offline before it. It is null for a guest who never came
// back after the first hour, which the other two dates cover. Anything unclear is kept.
export function isUnusedGuest(account, nowMs) {
    if (!account?.metadata || !Array.isArray(account.providerData)) return false;
    if (account.providerData.length > 0 || account.email || account.phoneNumber) return false;
    const { creationTime, lastSignInTime, lastRefreshTime } = account.metadata;
    if (!creationTime) return false;
    const times = [creationTime, lastSignInTime, lastRefreshTime].filter(Boolean).map((time) => Date.parse(time));
    // A date that can't be read makes this NaN, and the comparison false.
    return nowMs - Math.max(...times) >= GUEST_UNUSED_DAYS * DAY_MS;
}
