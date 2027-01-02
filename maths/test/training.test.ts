import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  type LoggedExercise, type LoggedSession, type VolumeInputs, addDays, bodyRatio, bodyRatioBand, dailyMuscleSets, isConcern, recommendVolume, rpeDrift,
  trendPercentPerWeek, volumeInputs, volumeTier, waistToHipCutOff, weekStartOf, weeklyMuscleSets, weeklySessionGoal, weeklyStreak,
} from '../src/index.ts';
import { assertClose, fixture } from './fixture.ts';

test('volume tiers', () => {
  assert.deepEqual([0, 3.5, 4, 9.5, 10, 20, 20.5].map(volumeTier), [
    'belowMaintenance', 'belowMaintenance', 'maintaining', 'maintaining', 'productive', 'productive', 'high',
  ]);
});

const templates = { bench: { chest: 'primary', triceps: 'secondary' }, fly: { chest: 'secondary' } } as const;
const set = { completed: true };
const exercise = (templateId: string, sets: LoggedExercise['sets']): LoggedExercise => ({ templateId, name: templateId, sets });
const on = (day: string, ...exercises: LoggedExercise[]): LoggedSession => ({ day, at: 0, exercises });
const bench = exercise('bench', [set, { ...set, rpe: 4 }, { ...set, isWarmup: true }, {}]);

test('daily and weekly sets skip unknown templates, easy work and days outside the window', () => {
  const easy = exercise('bench', [{ ...set, rpe: 5 }]);
  assert.deepEqual(dailyMuscleSets([on('2026-03-01', bench, easy, exercise('other', [set])), on('2026-03-01', bench), on('2026-03-02', bench)], templates), {
    chest: { '2026-03-01': 2, '2026-03-02': 1 },
    triceps: { '2026-03-01': 1, '2026-03-02': 0.5 },
  });
  const sessions = [on('2026-03-29', bench), on('2026-03-14', bench), on('2026-03-28', bench), { day: '2026-03-22', at: 0 }];
  assert.deepEqual(weeklyMuscleSets(sessions, templates, '2026-03-28', 2, ['quads']), { quads: [0, 0], chest: [0, 1], triceps: [0, 0.5] });
});

const recommend = (extra: Partial<VolumeInputs> = {}) =>
  recommendVolume({ weeklySets: [12, 12, 12, 12], trendPercentPerWeek: 0, adherence: 1, rpeDrift: 0, age: 30, ...extra });
const outcome = (extra: Partial<VolumeInputs>) => {
  const { action, suggestedSets } = recommend(extra);
  return [action, suggestedSets?.low, suggestedSets?.high];
};

test('volume suggestions', () => {
  // 12 × 1.1 = 13.2 → 13; 12 × 1.2 = 14.4 → 14.
  assert.deepEqual(outcome({ trendPercentPerWeek: 0.2 }), ['add', 13, 14]);
  assert.deepEqual(outcome({ weeklySets: [5, 5, 5, 5] }), ['add', 6, 6]);
  assert.deepEqual(outcome({ trendPercentPerWeek: 1.5 }), ['keep', 12, 12]);
  assert.deepEqual(outcome({ trendPercentPerWeek: -1 }), ['reduce', 8, 10]);
  assert.deepEqual(outcome({ trendPercentPerWeek: -3, adherence: 0.7 }), ['beConsistent', 12, 12]);
  assert.deepEqual([0.5, -0.5, 0.51, -0.51].map((trendPercentPerWeek) => outcome({ trendPercentPerWeek })[0]), ['add', 'add', 'keep', 'reduce']);
  assert.deepEqual([1, 0.5].map((drift) => outcome({ trendPercentPerWeek: 2, rpeDrift: drift })[0]), ['reduce', 'keep']);
  assert.equal(outcome({ adherence: 0.8 })[0], 'add');
  for (const extra of [{ weeklySets: [0, 0, 0, 6] }, { weeklySets: [] }, { trendPercentPerWeek: null }]) assert.deepEqual(outcome(extra), ['needsMoreData', undefined, undefined]);
  assert.deepEqual(outcome({ weeklySets: [0, 0, 3, 3], trendPercentPerWeek: 2 }), ['keep', 10, 10], 'a new user starts from the productive band');
  assert.equal(outcome({ weeklySets: [5, 5, 5, 5], trendPercentPerWeek: -2 })[1], 4, 'never under the floor');
  assert.deepEqual(outcome({ weeklySets: [5, 5, 5, 5], trendPercentPerWeek: -2, age: 65 }), ['reduce', 6, 6]);
  assert.equal(recommend({ weeklySets: [30, 30, 12, 12, 12, 12] }).baselineSets, 12, 'only the last four weeks are read');
  assert.deepEqual([[22, 24, 22, 24], [12, 12, 12, 12]].map((weeklySets) => recommend({ weeklySets }).isHighVolume), [true, false]);
  assert.equal(recommendVolume({ weeklySets: [12, 12] }).action, 'needsMoreData');
});

const DAY_MS = 86_400_000;
const at = (day: number) => 1_700_000_000_000 + day * DAY_MS;

test('the strength trend is a percentage of the mean a week, from three sessions over a week', () => {
  assertClose(trendPercentPerWeek([[0, 99], [7, 100], [14, 101], [3, 0]].map(([day, value]) => ({ at: at(day!), value: value! }))), 1);
  assert.equal(trendPercentPerWeek([{ at: at(0), value: 100 }, { at: at(7), value: 101 }]), null);
  assert.equal(trendPercentPerWeek([0, 2, 4].map((day) => ({ at: at(day), value: 100 }))), null);
});

test('RPE drift compares the most used load, then takes the larger change', () => {
  const sets = [[1, 80, 7], [20, 80, 7.5], [2, 90, 7], [21, 90, 9], [3, 60, 6], [4, 60, 6], [22, 60, 6], [23, 110, 9.5]].map(([day, weightKg, rpe]) => ({
    at: at(day!), weightKg: weightKg!, rpe: rpe!,
  }));
  assert.equal(rpeDrift(sets, at(14)), 0);
  assert.equal(rpeDrift(sets.slice(0, 4), at(14)), 2);
  assert.equal(rpeDrift(sets.slice(0, 1), at(14)), null);
});

test('volume inputs read adherence, trend and drift from the exercises that train the muscle directly', () => {
  const dayOf = (day: number) => addDays('2023-11-14', day);
  const session = (day: number, id: string, doneSets: number, extra: Partial<LoggedSession> = {}): LoggedSession => ({
    day: dayOf(day), at: at(day), ...extra,
    exercises: [{ templateId: id, name: id, plannedSets: 4, sets: Array.from({ length: 4 }, (_, i) => ({ reps: 8, weightKg: 100, completed: i < doneSets })) }],
  });
  const adherence = volumeInputs('chest', {
    sessions: [session(10, 'bench', 3), session(20, 'bench', 4), session(21, 'fly', 0), session(22, 'bench', 1, { isDeload: true }), session(-10, 'bench', 0)],
    templates, windowStart: at(-1), end: at(27), endDay: dayOf(27),
  });
  assert.equal(adherence.adherence, 7 / 8);
  assert.equal(adherence.weeklySets.length, 4);

  const lift = (day: number, rpe: number): LoggedSession => ({
    day: dayOf(day), at: at(day),
    exercises: [exercise('bench', [{ ...set, reps: 5, weightKg: 100, rpe }, { ...set, reps: 5, weightKg: 100, rpe, isWarmup: true }, { ...set, reps: 5, rpe }])],
  });
  const lifted = volumeInputs('chest', {
    sessions: [lift(2, 7), lift(9, 7), lift(16, 8), { day: dayOf(17), at: at(17) }, { day: dayOf(17), at: at(17), exercises: [{ templateId: 'bench', name: 'b' }] }],
    templates, windowStart: at(-8), end: at(20), endDay: dayOf(20), age: 40,
  });
  assert.notEqual(lifted.trendPercentPerWeek, null);
  assert.deepEqual([lifted.rpeDrift, lifted.adherence, lifted.age, lifted.weeklySets], [0.5, null, 40, [0, 2, 2, 2]]);
});

// "Today" is Saturday 14 March 2026: the current week is 9–15 March, with Saturday and Sunday left.
const march = (day: number) => addDays('2026-03-01', day - 1);
const week = (of: number, count: number) => Array.from({ length: count }, (_, i) => addDays(weekStartOf(march(of), 1), i));
const streak = (sessionDays: string[], goal = 3) => weeklyStreak({ sessionDays, today: '2026-03-14', goal, firstWeekday: 1 });

test('the weekly streak', () => {
  const facts = ({ weeks, best, state }: ReturnType<typeof streak>) => [weeks, best, state];
  assert.deepEqual(facts(streak([...week(14, 3), ...week(7, 3), ...week(0, 4)])), [3, 3, 'met']);
  assert.deepEqual(facts(streak([march(14), ...week(7, 3), ...week(0, 3)])), [2, 2, 'onTrack'], 'a week under way does not break it');
  assert.deepEqual(facts(streak([...week(7, 2), ...week(0, 3)])), [0, 1, 'none'], 'a missed week ends it');
  assert.deepEqual(facts(streak([...week(7, 3), ...[-27, -20, -13, -6].flatMap((of) => week(of, 3))])), [5, 5, 'onTrack'], 'empty weeks neither count nor end it');
  assert.deepEqual(facts(streak([march(10), ...week(0, 3), ...week(-13, 3)])), [2, 2, 'atRisk']);
  const away = weeklyStreak({ sessionDays: [march(10), ...week(0, 3), ...week(-13, 3)], today: '2026-03-14', goal: 3, firstWeekday: 1, breaks: [{ from: '2026-03-14', until: '2026-03-20' }] });
  assert.equal(away.state, 'onTrack', 'a break keeps the week safe');
  assert.deepEqual(facts(streak([])), [0, 0, 'none']);
  const owing = streak([march(10), ...week(7, 3)]);
  assert.deepEqual([owing.daysRemaining, owing.sessionsRemaining, owing.state], [2, 2, 'atRisk']);
  assert.equal(streak([march(14), ...week(7, 4)], 4).state, 'onTrack', 'training today is not at risk');
  assert.equal(streak([march(10)]).state, 'onTrack', 'nothing is at risk without a streak');
  assert.equal(streak(week(14, 5)).sessionsRemaining, 0);
  const sundayFirst = weeklyStreak({ sessionDays: [8, 9, 13].map(march), today: '2026-03-14', goal: 3, firstWeekday: 7 });
  assert.deepEqual([sundayFirst.sessionsThisWeek, sundayFirst.daysRemaining, sundayFirst.weeks], [3, 1, 1]);
});

test('spare weeks match the fixture the Swift app reads too', () => {
  // Each case's weeks are oldest first and end with this one; a week's sessions are on its first days.
  for (const { name, goal, sessionsByWeek, breaks = [], expected } of fixture('weekly-streak').cases!) {
    const weekAgo = (ago: number) => addDays(weekStartOf('2026-03-15', 1), -7 * ago);
    const sessionDays = sessionsByWeek.flatMap((count: number, i: number) =>
      Array.from({ length: count }, (_, day) => addDays(weekAgo(sessionsByWeek.length - 1 - i), day)));
    const { weeks, best, spares, filledWeeks, earnedSpare, weeksToNextSpare, endedLastWeek } = weeklyStreak({
      sessionDays, today: '2026-03-15', goal, firstWeekday: 1,
      // In days from the first of this week.
      breaks: breaks.map(({ fromDay, untilDay }: { fromDay: number; untilDay: number }) => ({ from: addDays(weekAgo(0), fromDay), until: addDays(weekAgo(0), untilDay) })),
    });
    const { filledWeeksAgo, ...rest } = expected;
    assert.deepEqual({ weeks, best, spares, filledWeeks, earnedSpare, weeksToNextSpare, endedLastWeek }, { ...rest, filledWeeks: filledWeeksAgo.map(weekAgo) }, name);
  }
});

test('weeks start on the first weekday, across New Year, and goals are held to 1–7', () => {
  assert.deepEqual(['2026-03-08', '2026-03-02', '2026-03-09', '2025-12-31', '2026-01-04'].map((day) => weekStartOf(day, 1)), [
    '2026-03-02', '2026-03-02', '2026-03-09', '2025-12-29', '2025-12-29',
  ]);
  assert.deepEqual(['2026-03-14', '2026-03-08'].map((day) => weekStartOf(day, 7)), ['2026-03-08', '2026-03-08']);
  assert.deepEqual([null, 5, 0, 12].map(weeklySessionGoal), [3, 5, 1, 7]);
});

test('body ratios and their screening bands', () => {
  assertClose(bodyRatio('waistToHeight', { waistCm: 80, heightCm: 180 }), 0.444, 0.001);
  assert.equal(bodyRatio('waistToHip', { waistCm: 80, hipCm: 100 }), 0.8);
  for (const lengths of [{ waistCm: 80 }, { waistCm: 80, heightCm: 0 }, { waistCm: 0, heightCm: 180 }, { heightCm: 180 }]) assert.equal(bodyRatio('waistToHeight', lengths), null);
  assert.deepEqual([0.45, 0.5, 0.6].map((ratio) => bodyRatioBand('waistToHeight', ratio, null)), ['underHalfHeight', 'increasedRisk', 'highRisk']);
  assert.equal(bodyRatioBand('waistToHip', 0.88, 'male'), 'belowCutOff');
  assert.equal(bodyRatioBand('waistToHip', 0.88, 'female'), 'substantiallyIncreasedRisk');
  assert.equal(bodyRatioBand('waistToHip', 0.95, 'prefer_not_to_say'), null);
  assert.equal(waistToHipCutOff(null), null);
  assert.deepEqual((['underHalfHeight', 'increasedRisk', 'highRisk', 'belowCutOff', 'substantiallyIncreasedRisk'] as const).map(isConcern), [false, true, true, false, true]);
});
