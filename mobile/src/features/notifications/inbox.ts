/** The rows of the notifications list, their titles and the badges (`notification_grouping.dart`, `notification_titles.dart`, `inbox_state.dart`). */
import type { Change } from '@/data/changes';
import { type ReceivedNotification, paths } from '@/data/sources';
import { t } from '@/l10n';
import { activityNotification, followRequest } from '@/models/social';
import type { User } from '@/models/user';

import { hasBlocked } from '@/features/social/circle';

/** One notification, or several of a type about one workout. Newest first, and never empty. */
export type NotificationGroup = { newest: ReceivedNotification; members: ReceivedNotification[] };

/** Each joins a group only within this long of its newest. */
const groupWindow = 24 * 60 * 60 * 1000;

/** Only what is about a workout is grouped: the rest is about a person or a thing, and each has its own row. */
const canGroup = ({ type, sessionId }: ReceivedNotification) => sessionId !== '' && (type === 'like' || type === 'comment' || type === 'mention');

export function groupNotifications(notifications: readonly ReceivedNotification[]): NotificationGroup[] {
  const groups: NotificationGroup[] = [];
  const open = new Map<string, NotificationGroup>();
  for (const notification of [...notifications].sort((a, b) => b.dateCreated.getTime() - a.dateCreated.getTime())) {
    const key = `${notification.type}|${notification.sessionId}`;
    const group = canGroup(notification) ? open.get(key) : undefined;
    if (group && group.newest.dateCreated.getTime() - notification.dateCreated.getTime() <= groupWindow) {
      group.members.push(notification);
      continue;
    }
    const started = { newest: notification, members: [notification] };
    groups.push(started);
    open.set(key, started);
  }
  return groups;
}

/** Each person in it once, the latest first. */
export function actorsOf({ members }: NotificationGroup): ReceivedNotification[] {
  const seen = new Set<string>();
  return members.filter(({ actorId }) => !seen.has(actorId) && seen.add(actorId));
}

/** Nothing someone blocked did reaches the user: not the list, not the badges. */
export const visibleNotifications = (notifications: readonly ReceivedNotification[], me: User) => notifications.filter(({ actorId }) => !hasBlocked(me, actorId));

const unreadRows = (notifications: readonly ReceivedNotification[]) => groupNotifications(notifications).filter(({ members }) => members.some(({ isRead }) => !isRead)).length;

/** The bell counts unread rows and requests to follow. The tab leaves out likes and follows, which can wait. */
export const bellBadge = (visible: readonly ReceivedNotification[], requests: number) => unreadRows(visible) + requests;
export const tabBadge = (visible: readonly ReceivedNotification[], requests: number) => unreadRows(visible.filter(({ type }) => type === 'comment' || type === 'mention')) + requests;

/** What came after `opened`, the newest first: the rest is for the inbox. */
export const arrivedSince = (visible: readonly ReceivedNotification[], opened: Date) =>
  visible.filter(({ dateCreated, isRead }) => !isRead && dateCreated > opened).sort((a, b) => b.dateCreated.getTime() - a.dateCreated.getTime());

/** How much of a comment a title shows. */
const previewLength = 60;

function titleOf({ type, actorName: name, commentText }: ReceivedNotification): string {
  const text = commentText === undefined ? undefined : [...commentText].slice(0, previewLength).join('');
  switch (type) {
    case 'like':
      return t('inboxLiked', { name });
    case 'comment':
      return text === undefined ? t('inboxCommented', { name }) : t('inboxCommentedText', { name, text });
    case 'mention':
      return text === undefined ? t('inboxMentioned', { name }) : t('inboxMentionedText', { name, text });
    case 'follow':
      return t('inboxFollowed', { name });
    case 'nudge':
      return t('inboxNudged', { name });
    case 'followAccepted':
      return t('inboxFollowAccepted', { name });
    case 'share':
      return commentText === undefined ? t('inboxSharedWorkout', { name }) : t('inboxShared', { name, item: commentText });
    case 'challenge_complete':
      return commentText === undefined ? t('inboxChallengeDone') : t('inboxChallengeDoneNamed', { name: commentText });
    case 'challenge_added':
      return commentText === undefined ? t('inboxChallengeAdded', { name }) : t('inboxChallengeAddedNamed', { name, challenge: commentText });
  }
}

/** "Alice liked your workout", or "Alice and 3 others liked your workout". */
export function groupTitle(group: NotificationGroup): string {
  if (group.members.length === 1) return titleOf(group.newest);
  const [first, second, ...rest] = actorsOf(group).map(({ actorName }) => actorName);
  const actors = !second ? first! : rest.length === 0 ? t('inboxActorsTwo', { first: first!, second }) : t('inboxActorsMany', { first: first!, count: `${rest.length + 1}` });
  return t(group.newest.type === 'comment' ? 'inboxGroupCommented' : group.newest.type === 'mention' ? 'inboxGroupMentioned' : 'inboxGroupLiked', { actors });
}

const pathOf = (uid: string, id: string) => `${paths.notifications(uid)}/${id}`;

export const markRead = (uid: string, ids: readonly string[]): Change[] => ids.map((id) => ({ path: pathOf(uid, id), stored: { [activityNotification.keys.isRead]: true }, isUpdate: true }));
export const deleteNotifications = (uid: string, { members }: NotificationGroup): Change[] => members.map(({ id }) => ({ path: pathOf(uid, id) }));

/** Accepting is finished by a function, which alone can write the follow to the other person's profile. */
export const answerRequest = (uid: string, requesterId: string, accept: boolean): Change => ({
  path: paths.followRequest(uid, requesterId),
  stored: { [followRequest.keys.status]: accept ? 'accepted' : 'declined' },
  isUpdate: true,
});
