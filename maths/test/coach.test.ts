import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  type DailySample, type ExpenditureSettings, type LoggedSession, type LoggedSet, addDays, completedWorkingSets, energyDensityKcalPerKg, estimateTDEE, estimated1RM,
  exerciseOneRM, expenditureFilterIntake, expenditureFilterStart, expenditureFilterWeighIn, expenditureHistory, expenditureSamples, hardSets,
  median, pairedSetCount, repsToFailure, resolvedBMREquation, setEstimated1RM, weeklyMuscleSets, weightTrend,
} from '../src/index.ts';
import { type Case, assertClose, assertMatches, fixture } from './fixture.ts';

const cases = fixture('coach');
const shape = (sessions: Case[]): LoggedSession[] =>
  sessions.map((s) => ({ ...(s as LoggedSession), at: Date.parse(`${s['day']}T12:00:00Z`) + s['order'] * 1000 }));

const runners: Record<string, (c: Case) => unknown> = {
  expenditureEngine: (c) => expenditureHistory(c as Parameters<typeof expenditureHistory>[0]),
  expenditureSamples: (c) => expenditureSamples(c as Parameters<typeof expenditureSamples>[0]),
  tdee: (c) => estimateTDEE(c['profile'], { equation: c['equation'], bodyFatPercentage: c['bodyFatPercentage'] }),
  weightTrend: (c) => weightTrend(c['values'], c['days'] ?? null),
  oneRepMax: (c) => exerciseOneRM(shape(c['sessions'])),
  weeklyMuscleSets: (c) => weeklyMuscleSets(shape(c['sessions']), c['templates'], c['endDay'], c['weeks'], Object.keys(c['expected'])),
  pairedSetCount: (c) => pairedSetCount(c['sides'].map((side: LoggedSet['side']) => ({ side }))),
};

for (const [section, run] of Object.entries(runners)) {
  test(`${section} matches the recorded cases`, () => {
    assert.ok(cases[section]!.length > 0);
    for (const c of cases[section]!) assertMatches(run(c), c['expected'], `${section}/${c['name']}`);
  });
}

const DAY0 = '2026-03-01';
const dayAt = (i: number) => addDays(DAY0, i);
const samplesFor = (n: number, intake: (i: number) => number | null, weight: (i: number) => number | null): DailySample[] =>
  Array.from({ length: n }, (_, i) => ({ day: dayAt(i), intakeKcal: intake(i), weightKg: weight(i) }));
const historyFor = (samples: DailySample[], { prior = 2500, settings = {} }: { prior?: number; settings?: ExpenditureSettings } = {}) =>
  expenditureHistory({ samples, priorKcal: prior, today: dayAt(samples.length), settings });
const done = (set: LoggedSet = {}): LoggedSet => ({ completed: true, ...set });

test('estimated 1RM: a single is the weight, reps in reserve count, nothing past ten to failure', () => {
  assert.equal(estimated1RM(100, 1), 100);
  assert.equal(estimated1RM(100, 1, 10), 100);
  assertClose(estimated1RM(100, 6), 120);
  assertClose(estimated1RM(100, 8, 8), 100 * (1 + 10 / 30));
  for (const [weight, reps, rpe] of [[100, 11], [100, 9, 8], [0, 5], [100, 0]] as const) assert.equal(estimated1RM(weight, reps, rpe), null);
  assert.equal(repsToFailure(5, 11), 5, 'an RPE above 10 earns no negative reserve');
  assert.equal(setEstimated1RM({ reps: 5 }), null);
  assert.equal(setEstimated1RM({ weightKg: 100 }), null);
  assertClose(setEstimated1RM({ weightKg: 100, reps: 6 }), 120);
});

test('sets: a pair is one, sub-sets add nothing, easy sets are not hard, extras add half up to two', () => {
  assert.equal(completedWorkingSets({ sets: [done({ isWarmup: true }), done({ side: 'left' }), done({ side: 'right' }), done({ id: 'p' }), done({ parentSetId: 'p' }), {}] }), 2);
  assert.equal(completedWorkingSets({}), 0);
  const hard = (...sets: LoggedSet[]) => hardSets({ sets });
  assert.equal(hardSets({}), 0);
  assert.equal(hard(done({ rpe: 8 }), done({ rpe: 5.5 }), done(), done({ isWarmup: true }), {}), 2);
  assert.equal(hard(done({ id: 'a', kind: 'drop' }), done({ kind: 'drop', parentSetId: 'a' })), 1.5);
  assert.equal(hard(done({ id: 'm', kind: 'myo' }), ...[1, 2, 3, 4].map(() => done({ parentSetId: 'm' }))), 2);
  assert.equal(hard(done({ id: 'r', kind: 'restPause' }), done({ parentSetId: 'r' })), 1.5);
  assert.equal(hard(done({ id: 'k', kind: 'cluster' }), done({ parentSetId: 'k' })), 1);
  assert.equal(hard(done({ side: 'left', rpe: 4 }), done({ side: 'right', rpe: 7 })), 1);
});

test('formula expenditure: Cunningham with body fat, defaults for what is missing or unknown', () => {
  const man = { gender: 'male', weightKg: 80, heightCm: 180, ageYears: 36 };
  assertClose(estimateTDEE({ ...man, activity: 'light' }), 1750 * 1.55);
  assertClose(estimateTDEE(man, { equation: 'katchMcArdle', bodyFatPercentage: 20 }), 1908 * 1.7);
  assertClose(estimateTDEE({ ...man, gender: null }), (1750 - 83) * 1.7);
  assert.equal(estimateTDEE({ weightKg: NaN, heightCm: Infinity, activity: 'toString' }), estimateTDEE({}));
  const settings = { bmr_equation: 'harrisBenedict', estimation_method: 'bodyFatAware' };
  assert.equal(resolvedBMREquation({ ...settings, estimation_method: 'standard' }, 20), 'harrisBenedict');
  assert.equal(resolvedBMREquation(settings, null), 'harrisBenedict');
  assert.equal(resolvedBMREquation(settings, 100), 'harrisBenedict');
  assert.equal(resolvedBMREquation(settings, 20), 'katchMcArdle');
  assert.equal(resolvedBMREquation(null), 'mifflinStJeor');
});

test('energy density: Forbes-partitioned with body fat, 7,700 without', () => {
  for (const [weight, fat] of [[80, null], [null, 20], [NaN, 20], [80, 100], [-80, 20]] as const) assert.equal(energyDensityKcalPerKg(weight, fat), 7700);
  const share = 25 / (25 + 10.4);
  assertClose(energyDensityKcalPerKg(100, 25), share * 9440 + (1 - share) * 1816);
});

test('weight trend: flat stays flat, an outlier is ignored, a shift is confirmed, the first of a day counts', () => {
  assert.deepEqual(weightTrend([]), []);
  assert.deepEqual(weightTrend([72.4]), [72.4]);
  for (const value of weightTrend([72, 72, 72, 90, 72, 72])) assertClose(value, 72);
  const spiked = weightTrend([80, 80, 80, 80, 82.5, 80, 80, 80])[4]! - 80;
  assert.ok(spiked > 0 && spiked < 0.5);
  assert.ok(weightTrend([80, 80, 80, 84, 84.1, 84])[5]! > 83.5);
  assertClose(weightTrend([80, 85, 80, 80], [DAY0, DAY0, dayAt(1), dayAt(2)])[3], 80);
  assert.equal(median([4, 1]), 2.5);
  assert.equal(median([]), null);
});

test('expenditure filter: a gross weigh-in waits for a second the same way', () => {
  const start = expenditureFilterStart({ levelKg: 80, priorKcal: 2500 });
  const held = expenditureFilterWeighIn(start, 90);
  assert.deepEqual([held.used, held.state.held], [false, 10]);
  const confirmed = expenditureFilterWeighIn(held.state, 90);
  assert.ok(confirmed.used && confirmed.state.held === null && confirmed.state.x[0] > 85);
  const other = expenditureFilterWeighIn(held.state, 70);
  assert.deepEqual([other.used, other.state.held], [false, -10]);
  assert.equal(expenditureFilterIntake(start, 1800, Infinity).x[1], 2500, 'an observation with no finite variance is ignored');
});

test('expenditure samples: the earliest weigh-in of a day, the larger step count, nothing deleted or unusable', () => {
  const samples = expenditureSamples({
    today: '2026-04-03',
    measurements: [
      { day: '2026-04-01', weightKg: 81, at: 9 }, { day: '2026-04-01', weightKg: 80, at: 7 }, { day: '2026-04-01', weightKg: 79, at: 8 },
      { day: '2026-04-02', weightKg: 70, deleted: true }, { day: '2026-04-02', weightKg: NaN }, { day: '2026-04-02' }, { day: '2026-04-02', weightKg: 0 },
    ],
    steps: [{ day: '2026-04-02', number: 900 }, { day: '2026-04-02', number: 400 }],
  });
  assert.deepEqual(samples.map((s) => s.weightKg), [80, null]);
  assert.deepEqual(samples.map((s) => s.steps), [null, 900]);
  assert.deepEqual(expenditureSamples({ today: '2026-04-01', meals: [{ dayKey: '2026-04-01', calories: 500 }] }), []);
});

test('expenditure: calibrating until 21 days and 14 weigh-ins, and never from weigh-ins or food alone', () => {
  const history = historyFor(samplesFor(40, () => 2400, () => 80));
  assert.ok(history.slice(0, 21).every((e) => e.isProvisional && e.source === 'prior' && e.kcal === 2500));
  assert.equal(history[21]!.source, 'adaptive');
  assertClose(history.at(-1)!.kcal, 2400, 15);
  const weightsOnly = historyFor(samplesFor(60, () => null, (i) => 80 - 0.05 * i));
  assert.ok(weightsOnly.every((e) => e.isProvisional) && weightsOnly.at(-1)!.weeklyTrendChangeKg! < -0.2);
  const foodOnly = historyFor(samplesFor(30, () => 2400, () => null));
  assert.ok(foodOnly.every((e) => e.source === 'prior' && e.trendWeightKg === null && e.sdKcal === null));
  assert.equal(foodOnly.at(-1)!.loggedDays, 28);
});

test('expenditure: an unlogged week widens the uncertainty, and a partial day is skipped unless a fast', () => {
  const silent = historyFor(samplesFor(40, (i) => (i >= 33 ? null : 2400), (i) => (i >= 33 ? null : 80)));
  for (let i = 35; i <= 40; i++) assert.ok(silent[i]!.sdKcal! > silent[i - 1]!.sdKcal!);
  const base = samplesFor(40, () => 2400, () => 80);
  const withDay35 = (extra: Partial<DailySample>) => historyFor(base.map((s, i) => (i === 35 ? { ...s, intakeKcal: 300, ...extra } : s))).at(-1)!.kcal;
  const kcal = historyFor(base).at(-1)!.kcal;
  assert.equal(withDay35({}), kcal);
  assert.ok(withDay35({ isFastingDay: true }) < kcal);
});

test('expenditure: fixed mode holds the prior, and an unusable prior or density falls back', () => {
  const samples = samplesFor(40, () => 2400, () => 80);
  const fixed = historyFor(samples, { settings: { calculationMode: 'fixed' } });
  assert.ok(fixed.every((e) => e.kcal === 2500 && e.source === 'fixed' && !e.isProvisional && e.sdKcal === null));
  assertClose(fixed.at(-1)!.trendWeightKg, 80, 0.05);
  const empty = expenditureHistory({ samples: [], priorKcal: 2400.5, today: DAY0, settings: { calculationMode: 'fixed' } });
  assert.deepEqual(empty.map((e) => [e.kcal, e.source]), [[2401, 'fixed']]);
  assert.ok(historyFor(samples, { prior: 0 }).at(-1)!.kcal > 1000, 'with no prior the filter is shown unbounded');
  assert.equal(expenditureHistory({ samples, priorKcal: NaN, today: dayAt(40), kcalPerKg: Infinity })[0]!.kcal, 0);
});

test('expenditure: the step nowcast moves the figure by recent steps, when enough days have them', () => {
  const settings = { stepInformedUpdates: true };
  const samples = samplesFor(40, () => 2400, () => 80).map((s, i) => ({ ...s, steps: i >= 33 ? 12000 : 6000 }));
  assertClose(historyFor(samples, { settings }).at(-1)!.stepAdjustmentKcal, 4500 * 0.0004 * 80, 1);
  const sparse = samples.map((s, i) => ({ ...s, steps: i % 2 === 0 && i < 20 ? 6000 : null }));
  assert.equal(historyFor(sparse, { settings }).at(-1)!.stepAdjustmentKcal, 0);
});
