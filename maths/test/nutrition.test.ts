import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  type DietPlanInput, type ExpenditureEstimate, type Macros, type TargetInput, ZERO_MACROS, calorieFloor, checkInState, checkInWeekStart, averageBalance, comparedAverages, dailyCalories,
  dailyMacros, dayOffsetInWeek, dietPlanDays, evaluateTarget, expenditureConfidence, expenditureOn, goalTargetKcal, highDayIndices, likelyRange, loggedAverage,
  macroProgress, macroRemaining, macroShare, planDayTarget, proposeTarget, proteinGrams, referenceWeightKg, signedWeeklyChangeKg, sumMacros,
} from '../src/index.ts';
import { type Case, assertClose, assertMatches, fixture } from './fixture.ts';

const cases = fixture('nutrition');
const activeGoal = (goal: Case | null) =>
  goal?.['status'] === 'active'
    ? { goalWeeklyChangeKg: signedWeeklyChangeKg(goal as Parameters<typeof signedWeeklyChangeKg>[0]), goalWeightKg: goal['targetWeightKg'] as number }
    : { goalWeeklyChangeKg: null, goalWeightKg: null };

const runners: Record<string, (c: Case) => unknown> = {
  calorieFloor: (c) => calorieFloor(c['gender']),
  signedWeeklyChange: (c) => signedWeeklyChangeKg(c as Parameters<typeof signedWeeklyChangeKg>[0]),
  goalTarget: (c) => goalTargetKcal(c['expenditureKcal'], activeGoal(c['goal']).goalWeeklyChangeKg),
  referenceWeight: (c) => referenceWeightKg(c as Parameters<typeof referenceWeightKg>[0]),
  proteinGrams: (c) => proteinGrams(c['intake'], c['referenceWeightKg'], c['ageYears']),
  macros: (c) => dailyMacros({ calories: c['calories'], proteinGrams: c['proteinGrams'], diet: c['diet'], referenceKg: c['referenceWeightKg'] }),
  highDayIndices: (c) => highDayIndices(c['count']),
  dailyCalories: (c) => dailyCalories(c as Parameters<typeof dailyCalories>[0]),
  dietPlan: (c) => dietPlanDays({ ...(c as DietPlanInput), ...activeGoal(c['goal']) }),
  targetProposal: (c) => {
    const input = { ...(c as TargetInput), goalWeeklyChangeKg: activeGoal(c['goal']).goalWeeklyChangeKg };
    return {
      outcome: evaluateTarget(input),
      shownProposedTargetKcal: proposeTarget({ ...input, dismissedKcal: c['dismissedKcal'] })?.proposedTargetKcal ?? null,
    };
  },
  checkIn: (c) => {
    const state = checkInState(c as Parameters<typeof checkInState>[0]);
    const weekStart = checkInWeekStart(c['today']);
    return { state, weekStart, dueWeekStart: state === 'due' ? weekStart : null };
  },
  macroRemaining: (c) => macroRemaining(c as Parameters<typeof macroRemaining>[0]),
};

test('the fixture has every section and nothing else', () => {
  assert.deepEqual(Object.keys(cases).sort(), Object.keys(runners).sort());
});
for (const [section, run] of Object.entries(runners)) {
  test(`${section} matches the recorded cases`, () => {
    assert.ok(cases[section]!.length > 0);
    cases[section]!.forEach((c, i) => assertMatches(run(c), c['expected'], `${section}[${i}]`));
  });
}

test('unusable heights, goals and weights are ignored', () => {
  for (const heightCm of [NaN, Infinity, -Infinity]) assert.equal(referenceWeightKg({ weightKg: 130, heightCm }), 130);
  assertClose(referenceWeightKg({ weightKg: 130, heightCm: 175, goalWeightKg: NaN }), 91.875);
  const plan = dietPlanDays({ expenditureKcal: 2500, weightKg: NaN, diet: 'balanced', distribution: 'even', protein: 'low' });
  assert.equal(plan[0]!.proteinGrams, 112);
});

test('a varied week totals seven times the target', () => {
  const week = dailyCalories({ target: 2000, floor: 1200, distribution: 'varied', trainingDaysPerWeek: 3 });
  assertClose(week.reduce((a, b) => a + b), 14000);
});

test('the days picked are the high ones, and the week still adds up', () => {
  const week = dailyCalories({ target: 2000, floor: 1200, distribution: 'varied', trainingDaysPerWeek: 3, highDays: [1, 5, 5, 9] });
  assert.deepEqual(week.map(Math.round), [1920, 2200, 1920, 1920, 1920, 2200, 1920]);
  assertClose(week.reduce((a, b) => a + b), 14000);
  assert.deepEqual(dailyCalories({ target: 2000, floor: 1200, distribution: 'varied', trainingDaysPerWeek: 3, highDays: [] }), Array(7).fill(2000));
});

test('a figure that is not finite moves no target', () => {
  const estimate = { day: '2026-06-15', kcal: Infinity, source: 'adaptive', isProvisional: false, sdKcal: 100, recentIntakeKcal: null, weeklyTrendChangeKg: null } as const;
  assert.equal(proposeTarget({ estimate, plan: { dayCalories: [2000], createdDay: '2026-05-01' } })?.proposedTargetKcal, 2000);
});

test('macros: sums, bars, shares and the plan by weekday', () => {
  const meal: Macros = { calories: 500, proteinGrams: 30, carbGrams: 60, fatGrams: 15 };
  assert.deepEqual(sumMacros([]), ZERO_MACROS);
  assert.deepEqual(sumMacros([meal, meal]), { calories: 1000, proteinGrams: 60, carbGrams: 120, fatGrams: 30 });
  assert.deepEqual([macroProgress(50, 200), macroProgress(300, 200), macroProgress(-5, 200), macroProgress(50, 0)], [0.25, 1, 0, 0]);
  assert.deepEqual([macroShare(2400, 2000), macroShare(2400, null), macroShare(2400, 0)], [1.2, 0, 0]);
  const week = Array.from({ length: 7 }, (_, i) => ({ ...ZERO_MACROS, calories: 2000 + i }));
  assert.equal(planDayTarget(week, '2026-09-21')?.calories, 2000);
  assert.equal(planDayTarget(week, '2026-09-27')?.calories, 2006);
  assert.equal(planDayTarget(week.slice(0, 3), '2026-09-27'), undefined);
});

test('the check-in week starts on Monday, and the stored weekday on Sunday', () => {
  assert.equal(checkInWeekStart('2026-09-27'), '2026-09-21');
  assert.deepEqual([dayOffsetInWeek(1), dayOffsetInWeek(2)], [6, 0]);
});

const estimate = (extra: Partial<ExpenditureEstimate> = {}) => ({ day: '2026-03-01', kcal: 2450, source: 'adaptive' as const, sdKcal: 110, ...extra });

test('the likely range is ± 1.28 SD, and only for a finite adaptive estimate', () => {
  assert.deepEqual(likelyRange(estimate()), { low: 2309, high: 2591 });
  for (const extra of [{ source: 'prior' }, { source: 'fixed' }, { sdKcal: null }, { sdKcal: NaN }, { kcal: Infinity }] as const) {
    assert.equal(likelyRange(estimate(extra)), null);
  }
});

test('confidence: high below 120, medium to 250, low above, calibrating until adaptive', () => {
  const confidence = (sdKcal: number | null) => expenditureConfidence(estimate({ sdKcal }));
  assert.deepEqual([119.9, 120, 250, 250.1, null].map(confidence), ['high', 'medium', 'medium', 'low', 'calibrating']);
  assert.equal(expenditureConfidence(estimate({ source: 'prior' })), 'calibrating');
});

test("expenditure on a day: its estimate, the last after it, the formula before", () => {
  const on = expenditureOn([{ day: '2026-03-02', kcal: 2400 }, { day: '2026-03-03', kcal: 2500 }], 2200);
  assert.deepEqual(['2026-03-01', '2026-03-02', '2026-03-03', '2026-03-09'].map(on), [2200, 2400, 2500, 2500]);
  assert.equal(expenditureOn([], 2200)('2026-03-09'), 2200);
});

test('a balance is the average of full days, and today is never one', () => {
  const burned = 2500;
  const days = [
    { day: '2026-12-24', intake: 2100, burned },
    { day: '2026-12-25', intake: 3100, burned },
    // Under half of what was burned is a day half logged.
    { day: '2026-12-26', intake: 1200, burned },
    // Unless they said that was everything.
    { day: '2026-12-27', intake: 0, burned, isFast: true },
    { day: '2026-12-28', intake: 0, burned },
    { day: '2026-12-29', intake: 2600, burned, isLeftOut: true },
    { day: '2026-12-30', intake: 2600, burned },
  ];
  const balance = averageBalance(days, '2026-12-30');
  assert.equal(balance?.days, 3);
  assertClose(balance?.eaten, 5200 / 3);
  assertClose(balance?.gap, 5200 / 3 - burned);
  assert.equal(averageBalance(days.slice(6), '2026-12-30'), null);
});

test('averages skip the days nothing was logged', () => {
  assert.deepEqual(loggedAverage([2000, 0, 2400, 0]), { meanKcal: 2200, days: 2 });
  assert.equal(loggedAverage([0, 0]), null);
  assert.deepEqual(
    comparedAverages([{ intake: 2000, comparison: 2500 }, { intake: 0, comparison: 3000 }, { intake: 2400, comparison: 2700 }]),
    { intake: 2200, comparison: 2600 },
  );
  assert.equal(comparedAverages([{ intake: 2000, comparison: 2200 }, { intake: 2400, comparison: null }])?.comparison, 2200);
  assert.equal(comparedAverages([{ intake: 0, comparison: 3000 }]), null);
  assert.equal(comparedAverages([{ intake: 2000 }]), null);
});
