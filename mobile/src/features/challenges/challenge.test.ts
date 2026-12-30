import { memoryStore } from '@/data/memoryStore';
import { mutuals } from '@/features/social/circle';
import { applyChanges } from '@/data/changes';
import { type Challenge, challenge as model } from '@/models/social';

import { canCreate, challengeStandings, creating, daysLeft, leaving, newChallengeForm, runningChallenges } from './challenge';

const person = (userId: string, more = {}) => ({ userId, displayName: userId, didCompleteOnboarding: true, ...more });
const now = new Date(2026, 11, 27, 18);
const challenge = (more: Partial<Challenge> = {}): Challenge => ({
  id: 'c', ownerId: 'me', title: 'December', targetSessions: 4, startsAt: new Date(2026, 11, 20, 9), endsAt: new Date(2027, 0, 3, 9), memberIds: ['me', 'ann', 'bob', 'gone'], dateCreated: now, ...more,
});

it('orders the members by workouts, then name, and shares a place on a tie', () => {
  const progress = [['me', 2], ['bob', 4], ['ann', 2]].map(([memberId, sessions]) => ({ challengeId: 'c', memberId: memberId as string, sessions: sessions as number }));
  const rows = challengeStandings(challenge(), [...progress, { challengeId: 'other', memberId: 'gone', sessions: 9 }], [person('me'), person('ann'), person('bob')]);
  expect(rows.map(({ userId, sessions, place, isComplete }) => [userId, sessions, place, isComplete])).toEqual([
    ['bob', 4, 1, true], ['ann', 2, 2, false], ['me', 2, 2, false], ['gone', 0, undefined, false],
  ]);
});

it('counts the days left with today, and none once it is over', () => {
  expect(daysLeft(challenge(), now)).toBe(7);
  expect(daysLeft(challenge({ endsAt: new Date(2026, 11, 27, 20) }), now)).toBe(1);
  expect(daysLeft(challenge({ endsAt: now }), now)).toBe(0);
  expect(runningChallenges([challenge(), challenge({ id: 'soon', endsAt: new Date(2026, 11, 28) }), challenge({ endsAt: now })], now).map(({ id }) => id)).toEqual(['soon', 'c']);
});

it('invites only people who follow each other, and picks the only one', () => {
  const me = person('me', { blockedUserIds: ['troll'] });
  const found = mutuals(me, [person('ann', { followingIds: ['me'] }), person('bob', { followingIds: ['ann'] }), person('troll', { followingIds: ['me'] })]);
  expect(found.map(({ userId }) => userId)).toEqual(['ann']);
  expect(newChallengeForm(found).memberIds).toEqual(['ann']);
  expect(newChallengeForm([...found, person('cat')]).memberIds).toEqual([]);
});

it('can be made with a name of up to 60 characters and someone in it', () => {
  const form = { ...newChallengeForm([person('ann')]), title: ' December ' };
  expect([canCreate(form), canCreate({ ...form, title: ' ' }), canCreate({ ...form, title: 'a'.repeat(61) }), canCreate({ ...form, memberIds: [] })]).toEqual([true, false, false, false]);
});

it('runs whole days from now with its owner in it, and a member can leave', async () => {
  const store = memoryStore({});
  const made = creating({ title: ' December ', targetSessions: 8, days: 14, memberIds: ['ann'] }, { uid: 'me', id: 'c', now });
  await applyChanges(store, [made]);
  const stored = model.decode((await store.readFromServer('challenges/c'))!);
  expect(stored).toMatchObject({ title: 'December', memberIds: ['me', 'ann'], endsAt: new Date(2027, 0, 10, 18) });
  await applyChanges(store, [leaving(stored, 'ann')]);
  expect((await store.readFromServer('challenges/c'))!.member_ids).toEqual(['me']);
});
