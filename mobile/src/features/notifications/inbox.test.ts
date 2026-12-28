import type { ReceivedNotification } from '@/data/sources';

import { arrivedSince, actorsOf, bellBadge, groupNotifications, groupTitle, markRead, tabBadge, visibleNotifications } from './inbox';

const at = (hoursAgo: number) => new Date(2026, 11, 27, 12 - hoursAgo);
const notice = (id: string, type: ReceivedNotification['type'], actorId: string, hoursAgo: number, more: Partial<ReceivedNotification> = {}): ReceivedNotification => ({
  id, type, actorId, actorName: actorId, sessionId: type === 'follow' || type === 'nudge' ? '' : 'w', sessionAuthorId: 'me', dateCreated: at(hoursAgo), isRead: false, isReply: false, ...more,
});
const me = { userId: 'me', didCompleteOnboarding: true, blockedUserIds: ['Troll'] };

it('puts what is alike about one workout in a row, for a day from its newest', () => {
  const groups = groupNotifications([
    notice('old', 'like', 'Dan', 30), notice('a', 'like', 'Ann', 1), notice('b', 'like', 'Bob', 3), notice('c', 'comment', 'Bob', 2), notice('other', 'like', 'Bob', 4, { sessionId: 'x' }),
  ]);
  expect(groups.map(({ members }) => members.map(({ id }) => id))).toEqual([['a', 'b'], ['c'], ['other'], ['old']]);
});

it('gives each follow and nudge its own row', () => {
  expect(groupNotifications([notice('a', 'follow', 'Ann', 1), notice('b', 'follow', 'Bob', 1), notice('c', 'nudge', 'Bob', 1)])).toHaveLength(3);
});

it('names whoever is in a row once', () => {
  const [two] = groupNotifications([notice('a', 'like', 'Ann', 1), notice('b', 'like', 'Bob', 2)]);
  const [many] = groupNotifications([notice('a', 'comment', 'Ann', 1), notice('b', 'comment', 'Ann', 2), notice('c', 'comment', 'Bob', 3), notice('d', 'comment', 'Cy', 4)]);
  expect(groupTitle(two!)).toBe('Ann and Bob liked your workout');
  expect(actorsOf(many!).map(({ actorId }) => actorId)).toEqual(['Ann', 'Bob', 'Cy']);
  expect(groupTitle(many!)).toBe('Ann and 2 others commented on your workout');
});

it('quotes the start of a comment', () => {
  const [group] = groupNotifications([notice('a', 'comment', 'Ann', 1, { commentText: '👍'.repeat(70) })]);
  expect(groupTitle(group!)).toBe(`Ann commented: "${'👍'.repeat(60)}"`);
});

it('counts unread rows and requests, and only what needs an answer on the tab', () => {
  const visible = visibleNotifications(
    [notice('a', 'like', 'Ann', 1), notice('b', 'like', 'Bob', 2), notice('c', 'comment', 'Bob', 2), notice('d', 'follow', 'Troll', 1), notice('e', 'mention', 'Ann', 1, { isRead: true })],
    me,
  );
  expect(bellBadge(visible, 1)).toBe(3);
  expect(tabBadge(visible, 1)).toBe(2);
});

it('marks as read only what is there', () => {
  expect(markRead('me', ['a'])).toEqual([{ path: 'users/me/notifications/a', stored: { is_read: true }, isUpdate: true }]);
});

describe('arrivedSince', () => {
  it('is what came unread after the app opened, the newest first', () => {
    const opened = new Date(2026, 11, 27, 9);
    const at = (id: string, minute: number, isRead = false) => ({ id, dateCreated: new Date(2026, 11, 27, 9, minute), isRead }) as Parameters<typeof arrivedSince>[0][number];
    expect(arrivedSince([at('old', -1), at('first', 1), at('read', 2, true), at('last', 3)], opened).map(({ id }) => id)).toEqual(['last', 'first']);
  });
});
