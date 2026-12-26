import type { WorkoutSession } from '@/models/training';
import { sampleLogs } from '@/sample/logs';

import { type WeeklyReview, takeaway, weeklyReview } from './weeklyReview';

/** Saturday; its week starts on Monday, 21 December. */
const now = new Date(2026, 11, 26, 18, 30);
const { logs } = sampleLogs(now);
const input = { ...logs, exercises: [] };
const review = (week: string, change: Partial<typeof input> = {}) => weeklyReview({ ...input, ...change }, week, now);

it('adds up the week and compares it with the one before', () => {
  const week = review('2026-12-21');
  expect(week).toMatchObject({ lastDay: '2026-12-27', goal: 4, volumeUnit: 'kilograms' });
  expect(week.sessionCount).toBe(logs.sessions.filter(({ dateCreated }) => dateCreated >= new Date(2026, 11, 21)).length);
  expect(week.volumeKg * (1 / (1 + week.volumeChange!))).toBeCloseTo(review('2026-12-14').volumeKg);
  expect(week.averageRpe).toBeGreaterThan(8);
  expect(week.setsPerMuscle.map(({ sets }) => sets)).toEqual([...week.setsPerMuscle.map(({ sets }) => sets)].sort((a, b) => b - a));
  expect(week.setsPerMuscle.length).toBeGreaterThan(3);
});

it('counts days on target out of the days logged, by the day each meal was logged for', () => {
  const { nutrition } = review('2026-12-21');
  expect(nutrition!.daysLogged).toBeLessThanOrEqual(6);
  expect(nutrition!.daysOnTarget).toBeLessThanOrEqual(nutrition!.daysLogged);
  expect(review('2026-12-21', { dietPlan: undefined }).nutrition).toBeUndefined();
  const day = logs.meals.filter(({ dayKey }) => dayKey === '2026-12-21').map((meal) => ({ ...meal, date: new Date(2026, 11, 20, 23, 59) }));
  expect(review('2026-12-21', { meals: day }).nutrition).toMatchObject({ daysLogged: 1 });
});

it('does not change a past week with later weigh-ins', () => {
  const past = review('2026-11-30');
  const then = review('2026-11-30', { measurements: logs.measurements.filter(({ date }) => date < new Date(2026, 11, 7)) });
  expect([past.trendKg, past.trendChangeKg]).toEqual([then.trendKg, then.trendChangeKg]);
  expect(past.trendChangeKg).toBeLessThan(0);
  expect(review('2026-11-30', { measurements: [] }).trendKg).toBeUndefined();
});

it('leaves out deleted workouts and rest days', () => {
  const [one] = logs.sessions.filter(({ dateCreated }) => dateCreated >= new Date(2026, 11, 21)) as [WorkoutSession];
  expect(review('2026-12-21', { sessions: [one] }).sessionCount).toBe(1);
  expect(review('2026-12-21', { sessions: [{ ...one, deletedAt: now }, { ...one, isRestDay: true }] }).sessionCount).toBe(0);
});

it('sums the week up in one line, and says what is left while it is not over', () => {
  const record = { exerciseName: 'Squat' } as WeeklyReview['personalRecords'][number];
  const week = (sessionCount: number, volumeChange?: number, count = 0) =>
    ({ sessionCount, goal: 3, volumeChange, personalRecords: Array(count).fill(record) }) as unknown as WeeklyReview;
  expect(takeaway(week(3, 0, 2), true)).toBe('Goal hit and 2 PRs set. Great week.');
  expect(takeaway(week(3), true)).toBe('Goal hit: 3 of 3 sessions.');
  expect(takeaway(week(0), true)).toBe('No sessions logged this week.');
  expect(takeaway(week(2, 0.12), true)).toBe('Volume up 12% on last week.');
  expect(takeaway(week(1, 0.05), true)).toBe('2 more sessions would have hit your goal.');
  expect(takeaway(week(1, 0.05), false)).toBe('2 more sessions to hit your goal.');
});
