import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { type User, user } from '@/models/user';

import { rankPeople, searchPeople, searchPrefixes, suggestPeople } from './people';
import * as writes from './writes';

const now = new Date(2026, 11, 26, 9);
const person = (userId: string, more: Partial<User> = {}): User => ({ userId, didCompleteOnboarding: true, ...more });
const me = person('me', { submittedFirstName: 'Me', submittedLastName: 'Too', followingIds: ['ann'] });

const storeOf = (...people: User[]) => memoryStore(Object.fromEntries(people.map((one) => [`users/${one.userId}`, user.encode(one)])));
const publicStoreOf = (...people: User[]) => memoryStore(Object.fromEntries(people.map((one) => [`public_profiles/${one.userId}`, user.encode(one)])));

it('follows and unfollows whatever else the list holds, and tells the other person', async () => {
  // Followed on another device since this one last read the profile.
  const store = storeOf({ ...me, followingIds: ['ann', 'cat'] });
  await applyChanges(store, writes.follow(me, person('bob'), now));
  expect(store.documents.get('users/me')).toMatchObject({ following_ids: ['ann', 'cat', 'bob'] });
  expect(store.documents.get('users/bob/notifications/follow_me')).toEqual({
    type: 'follow', actor_id: 'me', actor_name: 'Me Too', session_id: '', session_author_id: 'bob', date_created: now, is_read: false,
  });
  await applyChanges(store, writes.unfollow(me, 'bob'));
  expect(store.documents.get('users/me')).toMatchObject({ following_ids: ['ann', 'cat'] });
  expect(store.documents.has('users/bob/notifications/follow_me')).toBe(false);
});

it('asks to follow a private profile, and takes it back', async () => {
  const store = storeOf(me);
  await applyChanges(store, writes.follow(me, person('bob', { isPrivate: true }), now));
  expect(store.documents.get('users/me')).toMatchObject({ following_ids: ['ann'] });
  expect(store.documents.get('users/bob/follow_requests/me')).toEqual({ requester_id: 'me', requester_name: 'Me Too', date_created: now, status: 'pending' });
  await applyChanges(store, writes.cancelRequest(me, 'bob'));
  expect(store.documents.has('users/bob/follow_requests/me')).toBe(false);
});

it('stops following whom it blocks', async () => {
  const store = storeOf(me);
  await applyChanges(store, writes.follow(me, person('ann'), now));
  await applyChanges(store, writes.block(me, 'ann', false));
  expect(store.documents.get('users/me')).toMatchObject({ following_ids: [], blocked_user_ids: ['ann'] });
  expect(store.documents.has('users/ann/notifications/follow_me')).toBe(false);
  await applyChanges(store, writes.unblock(me, 'ann'));
  expect(store.documents.get('users/me')).toMatchObject({ following_ids: [], blocked_user_ids: [] });
});

it('likes a workout once, and tells its author unless it is their own', () => {
  const like = writes.likeSession(me, { id: 's', authorId: 'ann' }, true, now);
  expect(like.map(({ path }) => path)).toEqual(['users/ann/workout_sessions/s', 'users/ann/notifications/like_s_me']);
  expect(writes.likeSession(me, { id: 's', authorId: 'ann' }, false, now)[1]).toEqual({ path: 'users/ann/notifications/like_s_me' });
  expect(writes.likeSession(me, { id: 's', authorId: 'me' }, true, now)).toHaveLength(1);
});

it('tells each person of a comment once, and never its author', () => {
  const base = {
    id: 'c', sessionId: 's', sessionAuthorId: 'ann', authorId: 'me', authorName: 'Me Too', authorImageUrl: null, text: 'Hi', dateCreated: now, parentId: 'p', mentionedUserIds: ['ann', 'cat', 'me'],
    likedByUserIds: [],
  };
  const [comment, ...told] = writes.addComment(base, 'bob');
  expect(Object.keys(comment!.stored!).sort()).toEqual([
    'author_id', 'author_image_url', 'author_name', 'date_created', 'id', 'mentioned_user_ids', 'parent_id', 'session_author_id', 'session_id', 'text',
  ]);
  expect(told.map(({ path, stored }) => [path, stored!.is_reply])).toEqual([
    ['users/ann/notifications/comment_c', undefined], ['users/bob/notifications/comment_c', true], ['users/cat/notifications/mention_c', undefined],
  ]);
});

describe('finding people', () => {
  const store = publicStoreOf(
    me, person('ann', { submittedFirstName: 'Ann', creationDate: new Date(2026, 1, 1) }), person('anna', { submittedFirstName: 'Anna', submittedLastName: 'Fox', creationDate: new Date(2026, 2, 1) }),
    person('troll', { submittedFirstName: 'Andy', creationDate: new Date(2026, 3, 1) }), person('zed', { username: 'annz', isPrivate: true, creationDate: new Date(2026, 4, 1) }),
  );
  const reader = { ...me, blockedUserIds: ['troll'] };

  it('looks for usernames and first names', () => {
    expect([searchPrefixes(' sam fox '), searchPrefixes('@Sam'), searchPrefixes('Zoë')]).toEqual([{ name: 'Sam' }, { username: 'sam' }, { name: 'Zoë' }]);
  });

  it('finds each person once, without anyone blocked', async () => {
    const found = await searchPeople(store, 'an', reader);
    expect(found.map(({ userId }) => userId).sort()).toEqual(['ann', 'anna', 'zed']);
    expect(rankPeople([person('ann', { submittedFirstName: 'Ann' })], await searchPeople(store, 'anna fox', reader), 'anna fox').map(({ userId }) => userId)).toEqual(['anna']);
  });

  it('suggests the newest public accounts not followed yet', async () => {
    expect((await suggestPeople(store, reader)).map(({ userId }) => userId)).toEqual(['anna']);
  });
});
