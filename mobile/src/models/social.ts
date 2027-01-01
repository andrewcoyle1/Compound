import { type Codec, type Model, type Value, boolean, date, int, lenient, lenientNull, list, map, model, named, oneOf, omitEmpty, optional, string } from './codec';
import { mesocycle, workoutTemplate } from './training';

/** Friends, circles and the coach's chats (`social.dart`, `circle.dart` and `coach_chat.dart` in `compound_models`). */

export const followRequestStatus = oneOf(['pending', 'accepted', 'declined']);
export const activityType = oneOf(['like', 'comment', 'follow', 'nudge', 'mention', 'followAccepted', 'share', 'challenge_complete', 'challenge_added']);
export const reportContentType = oneOf(['comment', 'session', 'user']);
export const reportReason = oneOf(['spam', 'harassment', 'inappropriate', 'other']);
export const shareStatus = oneOf(['pending', 'accepted', 'dismissed']);
export const coachMessageRole = oneOf(['user', 'assistant']);

/** What someone tells the people who may see their workouts: `users/{uid}/shared/status`. */
export const friendStatus = model({ awayUntil: optional(date) });

export const followRequest = model({
  requesterId: string,
  requesterName: string,
  requesterImageUrl: optional(string),
  dateCreated: date,
  status: followRequestStatus,
});

/** Written only when true. */
const trueOrOmitted: Codec<boolean> = { ...lenient(boolean, false), encode: (value) => (value ? true : undefined) };

/** Its id is the document's, which is not stored inside it. */
export const activityNotification = model({
  type: activityType,
  actorId: string,
  actorName: string,
  actorImageUrl: lenient(string),
  sessionId: string,
  sessionAuthorId: string,
  commentText: lenient(string),
  dateCreated: date,
  isRead: lenient(boolean, false),
  shareId: lenient(string),
  isReply: trueOrOmitted,
  challengeId: lenient(string),
  groupId: lenient(string),
});

export const sessionComment = model({
  id: string,
  sessionId: string,
  sessionAuthorId: string,
  authorId: string,
  authorName: lenientNull(string),
  authorImageUrl: lenientNull(string),
  text: string,
  dateCreated: date,
  deletedAt: lenient(date),
  parentId: lenientNull(string),
  mentionedUserIds: lenient(list(string), []),
  likedByUserIds: omitEmpty(lenient(list(string), [])),
  hidden: lenient(boolean),
});

export const report = model({
  id: string,
  reporterId: string,
  targetType: reportContentType,
  targetId: string,
  targetAuthorId: lenientNull(string),
  reason: reportReason,
  note: lenientNull(string),
  /** The app only ever files a report as open; moderators change it. */
  status: { decode: () => 'open' as const, encode: () => 'open' },
  dateCreated: date,
});

export const challenge = model({
  id: string,
  ownerId: string,
  title: string,
  targetSessions: int,
  startsAt: date,
  endsAt: date,
  memberIds: list(string),
  dateCreated: date,
  /** `together` is one target for everyone. Only the SwiftUI app shows it; here it reads as a race. */
  kind: optional(string),
  /** Who was asked and isn't in it. */
  invitedIds: optional(list(string)),
});

export const challengeProgress = model({ sessions: int, updatedAt: optional(date) });

/** Groups are only in the SwiftUI app: `groups/{id}` and `groups/{id}/weeks/{uid}`. */
export const group = model({ id: string, ownerId: string, name: string, memberIds: list(string), invitedIds: list(string), dateCreated: date });
export const groupWeek = model({ trainedAt: list(date), goal: int });

export const invite = model({ code: string, inviterId: string, dateCreated: date, uses: int, maxUses: int });

const shareFields = model({ id: string, fromUserId: string, toUserId: string, kind: string, payload: map, dateCreated: date, status: shareStatus });

type SharePayload =
  | { kind: 'template'; payload: Value<typeof workoutTemplate> }
  | { kind: 'mesocycle'; payload: Value<typeof mesocycle> };
export type Share = Omit<Value<typeof shareFields>, 'kind' | 'payload'> & SharePayload;

/** A workout or a mesocycle sent to a friend. Older documents call a mesocycle a `program`. */
export const share: Pick<Model<(typeof shareFields)['fields'], Share>, 'keys' | 'decode' | 'encode'> = {
  keys: shareFields.keys,
  decode(value) {
    const { kind, payload, ...rest } = shareFields.decode(value);
    return kind === 'mesocycle' || kind === 'program'
      ? { ...rest, kind: 'mesocycle', payload: mesocycle.decode(payload) }
      : { ...rest, kind: 'template', payload: workoutTemplate.decode(payload) };
  },
  encode: (value) =>
    shareFields.encode({ ...value, payload: value.kind === 'mesocycle' ? mesocycle.encode(value.payload) : workoutTemplate.encode(value.payload) }),
};

/** A drawing the coach added to an answer; `messages` describe it to the renderer. */
export const coachBlock = model({ surfaceId: string, kind: string, asOf: named('as_of', string), fallback: string, messages: list(map) }, { naming: 'camel' });
export const coachMessage = model({ id: string, role: coachMessageRole, text: string, createdAt: date, blocks: optional(list(coachBlock)) });

/** Written by the backend; the app only reads it. */
export const coachChat = model({
  id: string,
  title: string,
  createdAt: date,
  updatedAt: date,
  contextKind: optional(string),
  messages: list(coachMessage),
  day: optional(string),
});

export type FollowRequest = Value<typeof followRequest>;
export type ActivityNotification = Value<typeof activityNotification>;
export type SessionComment = Value<typeof sessionComment>;
export type Report = Value<typeof report>;
export type Challenge = Value<typeof challenge>;
export type Invite = Value<typeof invite>;
export type CoachBlock = Value<typeof coachBlock>;
export type CoachMessage = Value<typeof coachMessage>;
export type CoachChat = Value<typeof coachChat>;
