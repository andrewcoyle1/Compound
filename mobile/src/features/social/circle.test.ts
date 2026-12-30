import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

import { circleMembers, feed, followState, hasTrainedEnoughToInvite, keepNudges, lastWeek, nudgedToday, standings } from './circle';

const person = (userId: string, more: Partial<User> = {}): User => ({ userId, didCompleteOnboarding: true, submittedFirstName: userId, ...more });

let next = 0;
/** Finished an hour after `date`, with `reps` at 100 kg. */
const workout = (authorId: string, date: Date, more: Partial<WorkoutSession> & { reps?: number } = {}): WorkoutSession => {
  const { reps = 5, ...fields } = more;
  const set = { id: 's', index: 1, reps, weightKg: 100, isWarmup: false, completedAt: date };
  return {
    id: `${next++}`, authorId, name: 'Push', dateCreated: date, dateModified: date, endedAt: new Date(date.getTime() + 3_600_000), isRestDay: false, likedByUserIds: [],
    exercises: [{ id: 'e', templateId: 'bench', name: 'Bench', trackingMode: 'weightReps', sets: [set] }], ...fields,
  } as unknown as WorkoutSession;
};

const me = person('me', { followingIds: ['ann', 'bob', 'cat'], blockedUserIds: ['cat'], weeklySessionGoal: 3 });
const [ann, bob, cat] = [person('ann'), person('bob', { displayName: 'Aaron' }), person('cat')];
const following = [ann, bob, cat];
const day = (number: number, hour = 9) => new Date(2026, 11, number, hour);
// Weeks start on Monday, so this one is December 21st to 27th.
const saturday = { today: '2026-12-26', firstWeekday: 1 };

it('says what the follow button offers', () => {
  expect(['ann', 'dee', 'eve'].map((id) => followState(me, ['ann', 'dee'], id))).toEqual(['following', 'requested', 'follow']);
});

describe('the circle', () => {
  const sessions = [
    workout('bob', day(26)), workout('ann', day(22)), workout('ann', day(23)), workout('me', day(21)),
    workout('ann', day(20)), workout('ann', day(24), { isRestDay: true }), workout('ann', day(25), { deletedAt: day(25) }), workout('ann', day(26), { endedAt: undefined }),
  ];

  it('puts those who trained today first, then goes by name, and nudges only the others', () => {
    const members = circleMembers(me, following, sessions, [], saturday);
    expect(members.map(({ user, sessions: count, trainedToday, canNudge }) => [user.userId, count, trainedToday, canNudge])).toEqual([
      ['bob', 1, true, false], ['ann', 2, false, true], ['me', 1, false, false],
    ]);
    expect(circleMembers(me, following, sessions, ['ann'], saturday).some(({ canNudge }) => canNudge)).toBe(false);
    expect(circleMembers(me, [cat], sessions, [], saturday)).toEqual([]);
  });

  it('says how far the user is from their goal only on the last day', () => {
    const toGo = (today: string) => circleMembers(me, following, sessions, [], { ...saturday, today }).find(({ isMe }) => isMe)?.toGo;
    expect([toGo('2026-12-26'), toGo('2026-12-27')]).toEqual([undefined, 2]);
  });

  it('ranks by workouts, then volume, then name, and shares a place', () => {
    const table = (extra: WorkoutSession[]) => standings([me, ann, bob], [...sessions, ...extra], saturday).map(({ user, sessions: count, place }) => [user.userId, count, place]);
    expect(table([])).toEqual([['ann', 2, 1], ['bob', 1, 2], ['me', 1, 2]]);
    expect(table([workout('me', day(24), { reps: 50 })])).toEqual([['me', 2, 1], ['ann', 2, 1], ['bob', 1, 3]]);
    expect(standings([me, ann], [], saturday).map(({ place }) => place)).toEqual([undefined, undefined]);
  });

  it('looks back on last week on the first day only', () => {
    expect(lastWeek(me, following, sessions, saturday)).toBeUndefined();
    expect(lastWeek(me, following, [...sessions, workout('cat', day(25))], { today: '2026-12-28', firstWeekday: 1 })).toEqual({ own: 1, goal: 3, circle: 4 });
  });

  it('feeds finished workouts by known people, newest first, and hides moderated ones from others', () => {
    const shown = feed(me, following, [workout('ann', day(22)), workout('bob', day(23)), workout('cat', day(24)), workout('eve', day(24)), workout('ann', day(25), { hidden: true }), workout('me', day(25), { hidden: true })]);
    expect(shown.map(({ author }) => author.userId)).toEqual(['me', 'bob', 'ann']);
  });
});

it('keeps the day’s nudges, and forgets them the next', () => {
  const kept = keepNudges('2026-12-26', ['bob', 'ann']);
  expect(nudgedToday(kept, '2026-12-26')).toEqual(['ann', 'bob']);
  expect([nudgedToday(kept, '2026-12-27'), nudgedToday(undefined, '2026-12-26'), nudgedToday('nonsense', '2026-12-26')]).toEqual([[], [], []]);
});

it('offers an invite from the fifth workout', () => {
  const own = [1, 2, 3, 4].map((number) => workout('me', day(number)));
  expect(hasTrainedEnoughToInvite([...own, workout('me', day(5), { isRestDay: true })])).toBe(false);
  expect(hasTrainedEnoughToInvite([...own, workout('me', day(5))])).toBe(true);
});
