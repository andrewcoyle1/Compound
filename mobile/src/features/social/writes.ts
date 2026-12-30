/** What following, liking, commenting and the rest save (`social_repository.dart`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { adding, taking } from '@/data/store';
import { dayKeyOf } from '@/day';
import { type ActivityNotification, type Report, type SessionComment, activityNotification, followRequest, report, sessionComment } from '@/models/social';
import { workoutSession } from '@/models/training';
import { type User, user } from '@/models/user';

import { fullName, profilePicture } from './profile';

/** Stands in the notification for someone who has given no name. The app that shows it reads it as any name, so it isn't translated. */
const nameless = 'Someone';

const notify = (recipientId: string, id: string, notification: ActivityNotification): Change => ({
  path: `${paths.notifications(recipientId)}/${id}`,
  stored: activityNotification.encode(notification),
});

const fromMe = (type: ActivityNotification['type'], me: User, recipientId: string, now: Date, sessionId = ''): ActivityNotification => ({
  type, sessionId, actorId: me.userId, actorName: fullName(me) ?? nameless, actorImageUrl: profilePicture(me), sessionAuthorId: recipientId, dateCreated: now, isRead: false, isReply: false,
});

const followNotice = (me: User, targetId: string) => `${paths.notifications(targetId)}/follow_${me.userId}`;
const { followingIds, blockedUserIds } = user.keys;

/** Follows someone, or asks to when their profile is private. */
export function follow(me: User, target: User, now: Date): Change[] {
  if (target.isPrivate) {
    const request = { requesterId: me.userId, requesterName: fullName(me) ?? nameless, requesterImageUrl: profilePicture(me), dateCreated: now, status: 'pending' } as const;
    return [{ path: paths.followRequest(target.userId, me.userId), stored: followRequest.encode(request) }];
  }
  return [
    { path: `users/${me.userId}`, stored: { [followingIds]: adding(target.userId) } },
    notify(target.userId, `follow_${me.userId}`, fromMe('follow', me, target.userId, now)),
  ];
}

export const unfollow = (me: User, targetId: string): Change[] => [
  { path: `users/${me.userId}`, stored: { [followingIds]: taking(targetId) } },
  { path: followNotice(me, targetId) },
];

export const cancelRequest = (me: User, targetId: string): Change[] => [{ path: paths.followRequest(targetId, me.userId) }];

/** Blocking someone also stops following them, or asking to. */
export const block = (me: User, targetId: string, isRequested: boolean): Change[] => [
  { path: `users/${me.userId}`, stored: { [blockedUserIds]: adding(targetId), [followingIds]: taking(targetId) } },
  ...(me.followingIds?.includes(targetId) ? [{ path: followNotice(me, targetId) }] : []),
  ...(isRequested ? cancelRequest(me, targetId) : []),
];

export const unblock = (me: User, targetId: string): Change[] => [{ path: `users/${me.userId}`, stored: { [blockedUserIds]: taking(targetId) } }];

export const nudge = (me: User, targetId: string, now: Date): Change[] => [
  notify(targetId, `nudge_${me.userId}_${dayKeyOf(now)}`, fromMe('nudge', me, targetId, now)),
];

/** Likes a workout, or takes the like back. Nobody is told of their own. */
export function likeSession(me: User, { id, authorId }: { id: string; authorId: string }, isLiked: boolean, now: Date): Change[] {
  const like: Change = { path: `${paths.sessions(authorId)}/${id}`, stored: { [workoutSession.keys.likedByUserIds]: isLiked ? adding(me.userId) : taking(me.userId) }, isUpdate: true };
  if (authorId === me.userId) return [like];
  const noticeId = `like_${id}_${me.userId}`;
  return [like, isLiked ? notify(authorId, noticeId, fromMe('like', me, authorId, now, id)) : { path: `${paths.notifications(authorId)}/${noticeId}` }];
}

/**
 * Posts a comment, and tells the workout's author and whoever it replies to, then those it mentions. Each
 * is told once, and never of their own.
 */
export function addComment(comment: SessionComment, parentAuthorId: string | undefined): Change[] {
  const { id, authorId, sessionId, sessionAuthorId, authorImageUrl, dateCreated } = comment;
  const commented = new Set([sessionAuthorId, ...(parentAuthorId ? [parentAuthorId] : [])]);
  const mentioned = new Set(comment.mentionedUserIds.filter((userId) => !commented.has(userId)));
  const tell = (type: 'comment' | 'mention') => (recipientId: string): Change[] =>
    recipientId === authorId
      ? []
      : [
          notify(recipientId, `${type}_${id}`, {
            type, sessionId, sessionAuthorId, dateCreated, actorId: authorId, actorName: comment.authorName ?? nameless, actorImageUrl: authorImageUrl ?? undefined, commentText: comment.text, isRead: false,
            isReply: type === 'comment' && !!comment.parentId && recipientId !== sessionAuthorId,
          }),
        ];
  return [{ path: `${paths.comments}/${id}`, stored: sessionComment.encode(comment) }, ...[...commented].flatMap(tell('comment')), ...[...mentioned].flatMap(tell('mention'))];
}

export const deleteComment = (id: string, now: Date): Change => ({ path: `${paths.comments}/${id}`, stored: { [sessionComment.keys.deletedAt]: now }, isUpdate: true });

export const likeComment = (me: User, id: string, isLiked: boolean): Change => ({
  path: `${paths.comments}/${id}`,
  stored: { [sessionComment.keys.likedByUserIds]: isLiked ? adding(me.userId) : taking(me.userId) },
  isUpdate: true,
});

export const fileReport = (filed: Report): Change => ({ path: `${paths.reports}/${filed.id}`, stored: report.encode(filed) });
