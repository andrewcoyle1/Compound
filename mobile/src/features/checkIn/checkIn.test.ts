import type { TargetProposal } from '@maths';

import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import { addDays, startOfDay } from '@/day';
import { strategy } from '@/features/settings/documents';
import { type DietPlan, loggingBreak, nutritionDayAnnotation } from '@/models/nutrition';
import type { BodyMeasurement, WeightGoal } from '@/models/user';
import { sampleLogs } from '@/sample/logs';

import { breakEnded, breakStarted, checkInFlow, markChanges, markedDays, weekRecorded } from './checkIn';
import { acceptedPlan, targetOf } from './target';
import { trendText } from './text';

/** Saturday. */
const now = new Date(2026, 11, 26, 18, 30);
const { logs } = sampleLogs(now);
const on = (day: number, hour = 8) => new Date(2026, 11, day, hour);
const weighed = (date: Date, fields: Partial<BodyMeasurement> = {}): BodyMeasurement => ({ id: `${date.getTime()}`, authorId: 'me', date, dateCreated: date, source: 'manual', weightKg: 82, ...fields });
/** The same meal logged on each of the days, at `kcal`. */
const meals = (kcal: Record<string, number>) =>
  Object.entries(kcal).map(([dayKey, calories]) => {
    const meal = logs.meals[0]!;
    const [item] = meal.items;
    return { ...meal, mealId: dayKey, dayKey, date: startOfDay(dayKey), items: [{ ...item!, nutrients: { ...item!.nutrients, calories } }] };
  });

describe('checkInFlow', () => {
  /** Due on Saturday, which is today. */
  const settings = { ...strategy.defaults, checkInWeekday: 7 };
  const flowOf = (fields: Partial<Parameters<typeof checkInFlow>[0]> = {}) =>
    checkInFlow({ week: on(21, 0), settings, expenditureKcal: 2600, meals: meals({ '2026-12-19': 2000, '2026-12-25': 900, '2026-12-26': 500 }), measurements: [], isPaused: false, ...fields }, now);

  it('reviews the seven days ending yesterday', () => {
    const flow = flowOf({ measurements: [weighed(on(18)), weighed(on(19, 0)), weighed(on(25)), weighed(on(26)), weighed(on(24), { deletedAt: now }), weighed(on(24), { weightKg: undefined })] });
    expect(flow.partialDays.map(({ dayKey }) => dayKey)).toEqual(Array.from({ length: 7 }, (_, index) => addDays('2026-12-19', index)));
    expect(flow.loggedDays).toBe(2);
    expect(flow.weighIns).toBe(2);
    expect(flow.fastingDays).toHaveLength(5);
  });

  it('reviews the seven days before it was due when it is late, and those before today when it is early', () => {
    const daysDue = (checkInWeekday: number) => flowOf({ settings: { ...settings, checkInWeekday } });
    expect(daysDue(2).partialDays.map(({ dayKey }) => dayKey)).toEqual(Array.from({ length: 7 }, (_, index) => addDays('2026-12-14', index)));
    expect(daysDue(2)).toMatchObject({ loggedDays: 1, isLate: true });
    expect(daysDue(1)).toMatchObject({ loggedDays: 2, isLate: false });
  });

  it('asks only what is switched on and has something to ask', () => {
    expect(flowOf().steps).toEqual(['introduction', 'partialLogging', 'weighIn', 'fasting', 'programUpdate']);
    expect(flowOf({ isPaused: true }).steps.at(-2)).toBe('loggingBreak');
    expect(flowOf({ meals: [] }).steps).not.toContain('partialLogging');
    expect(flowOf({ measurements: [weighed(on(23, 0))] }).steps).not.toContain('weighIn');
    expect(flowOf({ measurements: [weighed(on(22, 23))] }).steps).toContain('weighIn');
    const off = { ...settings, partialLoggingEnabled: false, weighInEnabled: false, fastingEnabled: false, loggingBreakEnabled: false };
    expect(flowOf({ settings: off, isPaused: true }).steps).toEqual(['introduction', 'programUpdate']);
  });

  it('in a fast check-in, asks only about days under half the estimate', () => {
    const fast = { ...settings, fastCheckIn: true };
    const flow = flowOf({ settings: fast });
    expect(flow.steps[0]).toBe('partialLogging');
    expect(flow.partialDays).toEqual([{ dayKey: '2026-12-25', intakeKcal: 900 }]);
    expect(flowOf({ settings: fast, expenditureKcal: 1800 }).steps).not.toContain('partialLogging');
  });
});

describe('markChanges', () => {
  const annotation = (dayKey: string, isPartiallyLogged: boolean, isFastingDay: boolean) => ({ dayKey, authorId: 'me', isPartiallyLogged, isFastingDay, dateModified: on(1) });
  const annotations = [annotation('2026-12-20', true, false), annotation('2026-12-21', true, true), annotation('2026-12-22', false, true)];
  const days = ['2026-12-20', '2026-12-21', '2026-12-22', '2026-12-23', '2026-12-24'].map((dayKey) => ({ dayKey }));

  it('keeps the other mark, deletes a day left with none, and writes only what changed', async () => {
    expect([...markedDays(annotations, 'isPartiallyLogged')]).toEqual(['2026-12-20', '2026-12-21']);
    const changes = markChanges('me', 'isPartiallyLogged', days, new Set(['2026-12-22', '2026-12-23']), annotations, now);
    const path = (day: string) => `users/me/nutrition_day_annotations/${day}`;
    expect(changes).toEqual([
      { path: path('2026-12-20') },
      { path: path('2026-12-21'), stored: nutritionDayAnnotation.encode({ ...annotation('2026-12-21', false, true), dateModified: now }) },
      { path: path('2026-12-22'), stored: nutritionDayAnnotation.encode({ ...annotation('2026-12-22', true, true), dateModified: now }) },
      { path: path('2026-12-23'), stored: nutritionDayAnnotation.encode({ ...annotation('2026-12-23', true, false), dateModified: now }) },
    ]);
  });
});

test('a second logging break starts open, and ending it keeps its start', async () => {
  const path = 'users/me/logging_break/logging_break';
  const store = memoryStore({ [path]: loggingBreak.encode({ id: 'logging_break', authorId: 'me', startDate: on(1), endDate: on(3) }) });
  let stored: unknown;
  store.watch(path, (next) => (stored = next && loggingBreak.decode(next)), (error) => { throw error; });
  expect(breakStarted('me', now).stored?.[loggingBreak.keys.endDate]).toBe(removed);
  await applyChanges(store, [breakStarted('me', on(10))]);
  expect(stored).toEqual({ id: 'logging_break', authorId: 'me', startDate: on(10), endDate: undefined });
  await applyChanges(store, [breakEnded('me', now)]);
  expect(stored).toEqual({ id: 'logging_break', authorId: 'me', startDate: on(10), endDate: now });
});

test('recording a week leaves the other one alone', () => {
  const { path, stored } = weekRecorded('me', 'lastCompletedWeekStart', on(21, 0));
  expect(path).toBe('users/me/check_in_record/check_in_record');
  expect(Object.values(stored!)).toEqual(['check_in_record', 'me', on(21, 0)]);
});

describe('targetOf', () => {
  const plan = { ...logs.dietPlan!, createdAt: on(1) };
  const planned = (calories: number): DietPlan => ({ ...plan, days: plan.days.map((day) => ({ ...day, calories })) });
  const all = { ...logs, annotations: [], strategy: undefined };

  it('suggests a target away from the current one, a step at a time, until it is dismissed', () => {
    const { proposal } = targetOf({ ...all, dietPlan: planned(1700) }, now);
    expect(proposal).toMatchObject({ currentTargetKcal: 1700, proposedTargetKcal: 1850 });
    expect(targetOf({ ...all, dietPlan: planned(1700) }, now, 1850).proposal).toBeUndefined();
    expect(targetOf({ ...all, dietPlan: { ...planned(1700), createdAt: on(22) } }, now).proposal).toBeUndefined();
  });
  it('says nothing without a plan or during a break', () => {
    expect(targetOf({ ...all, dietPlan: undefined }, now).proposal).toBeUndefined();
    expect(targetOf({ ...all, dietPlan: planned(1700), pause: { startDate: on(24) } }, now)).toMatchObject({ isPaused: true, proposal: undefined });
  });
});

describe('acceptedPlan', () => {
  const proposal: TargetProposal = { kind: 'proposal', expenditureKcal: 2600.4, currentTargetKcal: 2450, proposedTargetKcal: 2300, weeklyTrendChangeKg: null, goalWeeklyChangeKg: null };
  const plan: DietPlan = { ...logs.dietPlan!, preferredDiet: 'lowCarb', proteinIntake: 'high', calorieDistribution: 'even', calorieFloor: 'standard' };

  it('keeps the diet and moves the calories', () => {
    const next = acceptedPlan({ plan, profile: logs.profile, proposal }, now);
    expect(next).toMatchObject({ planId: logs.uid, createdAt: now, tdeeEstimate: 2600, preferredDiet: 'lowCarb', proteinIntake: 'high', trainingType: 'moderate' });
    expect(next.days).toHaveLength(7);
    expect(next.days.every(({ calories }) => calories === 2300)).toBe(true);
    expect(next.days[0]!.proteinGrams).toBeCloseTo(84 * 2.2, 0);
  });
  it('works protein out on the goal weight at a high BMI', () => {
    const profile = { ...logs.profile, submittedWeightKilograms: 130 };
    const goal = { ...logs.goal!, status: 'active', targetWeightKg: 110 } as WeightGoal;
    expect(acceptedPlan({ plan, profile, proposal, goal }, now).days[0]!.proteinGrams).toBeCloseTo(110 * 2.2, 0);
  });
});

test('trendText is in the user’s unit', () => {
  const plain = (text: string) => text.replaceAll('\u00A0', ' ');
  expect(plain(trendText(-0.4, 'kilograms'))).toBe('down 0.4 kg');
  expect(plain(trendText(0.4, 'pounds'))).toBe('up 0.9 lb');
  expect(trendText(0.04, 'kilograms')).toBe('holding steady');
  expect(trendText(null, 'kilograms')).toBe('Not enough data yet');
});

