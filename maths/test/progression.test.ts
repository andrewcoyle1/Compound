import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  type AmrapProgression, DEFAULT_WORKOUT_SETTINGS, type EquipmentRef, type ProgressionSuggestion, type SuggestedSet, type WeightStep, type WorkoutSession,
  type WorkoutSet, adjustRemaining, amrapProgression, assistedWeightStep, deloadSession, deloadSetCount, deloadSets, exactRirChoice, fallbackWeightStep,
  fillingFromPrevious, fillingFromSuggestion, generateWarmUps, loadForOneRepMax, prefillSuggestion, prefillWorkingSets, progressionHistory,
  progressionSuggestions, rirChoice, rirText, roundHalfAway, roundedDeloadWeight, rpeFromRir, suggestProgression, suggestionAt, suggestionFor,
  warmUpFractions, warmUpReps, weightRounding, weightStep, workoutExercise, workoutSet,
} from '../src/index.ts';
import { type Case, assertClose, assertMatches, fixture } from './fixture.ts';

const cases = fixture('progression');

const sets = (list: Case[] = []): WorkoutSet[] =>
  list.map((s, i) =>
    workoutSet({
      id: s['id'] ?? `set-${i + 1}`, index: i + 1, reps: s['reps'] ?? null, weightKg: s['kg'] ?? null, durationSec: s['dur'] ?? null,
      distanceMeters: s['dist'] ?? null, rpe: s['rpe'] ?? null, side: s['side'] ?? null, parentSetId: s['parent'] ?? null,
      targetReps: s['target'] ?? null, machineBaseKg: s['base'] ?? null, isWarmup: s['warmup'] ?? false, completedAt: s['open'] ? null : 1,
    }),
  );
const target = (t: Case) => ({ minReps: t['min'], maxReps: t['max'], rirTarget: t['rir'], setType: t['type'], amrapTargetReps: t['amrap'] });

function step(rule: Case): WeightStep {
  const { kind, sleeves, bar, plates, ...rest } = rule['step'];
  if (kind === 'increment' || kind === 'list') return weightStep({ type: kind, ...rest });
  if (kind === 'fallback') return fallbackWeightStep(rule['unit'] ?? 'kilograms');
  return weightStep({ type: 'increment', step: plates[0].weight * sleeves, min: bar }, { baseWeight: bar, plates, sleeves });
}
const rounding = (rule: Case) =>
  weightRounding({
    step: rule['assisted'] ? assistedWeightStep(step(rule), rule['bodyweightOnly']) : step(rule),
    unit: rule['unit'],
    preferredUnit: rule['preferredUnit'],
  });

const suggestedJson = (s: SuggestedSet) =>
  Object.fromEntries(
    Object.entries({ kg: s.weightKg, reps: s.reps, dur: s.durationSec, dist: s.distanceMeters, target: s.targetReps }).filter(([, value]) => value != null),
  );

const suggest = (input: Case) => {
  const { rationale, sets: suggested } = suggestProgression({
    trackingMode: input['mode'], setTargets: input['targets'].map(target), history: input['history'].map(sets), adjustmentMode: input['adjustment'],
    rounding: rounding(input['rule']), amrap: input['amrap'] ? { ceiling: input['amrapCeiling'] ?? null } : null, exerciseType: input['type'],
  });
  return { rationale, sets: suggested.map(suggestedJson) };
};

const runners: Record<string, (input: Case) => unknown> = {
  suggest,
  suggestMissing: suggest,
  adjustRemaining: (input) => {
    const adjusted = adjustRemaining({
      completed: sets([input['completed']])[0]!, target: input['target'] && target(input['target']), mode: input['mode'],
      rounding: rounding(input['rule']), exerciseType: input['type'],
    });
    return input['remaining'].map(() => adjusted && suggestedJson(adjusted));
  },
  rounding: (input) => {
    const { round, minimumIncrementKg } = rounding(input['rule']);
    return { minimumIncrementKg, round: input['weights'].map(round), deload: input['weights'].map((kg: number) => roundedDeloadWeight(kg, round)) };
  },
  keptSets: (input) => deloadSets(sets(input['sets'])).map(({ id, index }) => ({ id, index })),
};

test('the fixture has every section and nothing else', () => {
  assert.deepEqual(Object.keys(cases).sort(), Object.keys(runners).sort());
});
for (const [section, run] of Object.entries(runners)) {
  test(`${section} matches the recorded cases`, () => {
    assert.ok(cases[section]!.length > 0);
    cases[section]!.forEach((c, i) => assertMatches(run(c['input']), c['expected'], `${section}[${i}]`));
  });
}

const halfKilo = (kg: number) => roundHalfAway(kg * 2) / 2;
const HALF_KILO = { round: halfKilo, minimumIncrementKg: 2.5 };
const RANGE = { minReps: 8, maxReps: 12 };
const one = (fields: Partial<WorkoutSet>) => workoutSet({ id: 's', completedAt: 1, ...fields });

test('live adjustment', () => {
  const adjust = (fields: Partial<WorkoutSet>, extra: Partial<Parameters<typeof adjustRemaining>[0]> = {}) =>
    adjustRemaining({ completed: one({ weightKg: 60, ...fields }), target: RANGE, mode: 'weightReps', rounding: HALF_KILO, ...extra });
  assert.deepEqual(adjust({ reps: 6 }), { weightKg: 57, reps: 8 });
  assert.deepEqual(adjust({ reps: 7 }), { weightKg: 60, reps: 8 });
  assert.deepEqual(adjust({ reps: 14 }), { weightKg: 62.5, reps: 8 });
  assert.deepEqual(adjust({ reps: 14, rpe: 7 }), { weightKg: 62.5, reps: 8 });
  for (const fields of [{ reps: 14, rpe: 9 }, { reps: 10 }, { reps: 6, weightKg: null }, {}]) assert.equal(adjust(fields), null);
  assert.equal(adjust({ reps: 6 }, { mode: 'repsOnly' }), null);
  assert.equal(adjust({ reps: 3 }, { target: undefined }), null);
  const twos = { round: (kg: number) => roundHalfAway(kg / 2) * 2, minimumIncrementKg: 2 };
  assert.equal(adjust({ weightKg: 12, reps: 14, rpe: 7 }, { rounding: twos, exerciseType: 'isolationUpper' }), null, 'a step too big waits');
  assert.equal(adjust({ weightKg: 30, reps: 14, rpe: 7 }, { rounding: { round: (kg) => Math.min(kg, 30), minimumIncrementKg: 2.5 } }), null);
  assert.ok(adjust({ weightKg: -30, reps: 4 })!.weightKg! < -30);
  const fives = { round: (kg: number) => roundHalfAway(kg / 5) * 5, minimumIncrementKg: 5 };
  assert.equal(adjust({ weightKg: 10, reps: 4 }, { rounding: fives })!.weightKg, 5);
});

test('an AMRAP target rises once beaten twice at one weight, and adds weight at the ceiling', () => {
  const amrap = (reps: number | null, fields: Partial<WorkoutSet> = {}) => one({ reps, weightKg: 100, kind: 'amrap', targetReps: 8, ...fields });
  const next = (last: WorkoutSet, previous?: WorkoutSet, rule: AmrapProgression | null = { ceiling: 12 }, setType: 'amrap' | 'failure' = 'amrap') =>
    suggestProgression({
      trackingMode: 'weightReps', setTargets: [{ ...RANGE, setType, amrapTargetReps: 8 }], history: [[last], ...(previous ? [[previous]] : [])],
      adjustmentMode: 'weightFirst', rounding: HALF_KILO, amrap: rule,
    }).sets[0]!;
  assert.deepEqual(next(amrap(10), amrap(9)), { weightKg: 100, reps: 9, targetReps: 9 });
  assert.equal(next(amrap(10), amrap(9), { ceiling: 12 }, 'failure').targetReps, 9);
  for (const [last, previous] of [[amrap(10), amrap(8)], [amrap(8), amrap(11)], [amrap(10), undefined], [amrap(null), amrap(11)]] as const) {
    assert.deepEqual(next(last, previous), { weightKg: 100, reps: 8, targetReps: 8 });
  }
  assert.equal(next(amrap(10, { targetReps: 10 }), amrap(11, { targetReps: 9 })).targetReps, 10);
  assert.equal(next(amrap(11, { targetReps: 10 }), amrap(11, { targetReps: 9 })).targetReps, 11);
  assert.equal(next(amrap(9, { targetReps: null }), amrap(9, { targetReps: null })).targetReps, 9);
  assert.equal(next(amrap(9, { weightKg: 102.5 }), amrap(13)).targetReps, 8);
  const atCeiling = [amrap(14, { targetReps: 12 }), amrap(13, { targetReps: 12 })] as const;
  assert.deepEqual(next(...atCeiling), { weightKg: 102.5, reps: 8, targetReps: 8 });
  assert.equal(next(...atCeiling, { ceiling: null }).targetReps, 13);
  assert.deepEqual(next(amrap(14, { weightKg: null, targetReps: 12 }), amrap(13, { weightKg: null, targetReps: 12 })), { weightKg: null, reps: 13, targetReps: 13 });
  assert.equal(next(amrap(10), amrap(9), null).targetReps, undefined, 'without the rule it progresses as any other');
});

test('the AMRAP rule runs only with the set plan and raising on', () => {
  const rule = (settings: Partial<typeof DEFAULT_WORKOUT_SETTINGS>) => amrapProgression({ ...DEFAULT_WORKOUT_SETTINGS, ...settings });
  assert.equal(rule({}), null);
  assert.equal(rule({ setPlanning: true, amrapRaisesTarget: false }), null);
  assert.deepEqual(rule({ setPlanning: true }), { ceiling: 12 });
  assert.deepEqual(rule({ setPlanning: true, amrapAddsWeightAtTarget: 15 }), { ceiling: 15 });
  assert.deepEqual(rule({ setPlanning: true, amrapAddsWeight: false }), { ceiling: null });
  const legacyNever = Number('9223372036854775807');
  assert.deepEqual(rule({ setPlanning: true, amrapAddsWeightAtTarget: legacyNever }), { ceiling: null });
  assert.deepEqual(rule({ setPlanning: true, amrapAddsWeightAtTarget: legacyNever, amrapAddsWeight: true }), { ceiling: 12 });
});

test('effort: RIR and RPE read one scale from opposite ends', () => {
  assert.deepEqual([0, 1, 2, 5, 6, 7, -1].map(rpeFromRir), [10, 9, 8, 5, 4, 4, 10]);
  assert.deepEqual([8.4, 11, 2].map(rirChoice), [2, 0, 6]);
  assert.deepEqual([2, 6].map(rirText), ['2', '6+']);
  assert.deepEqual([10, 8, 4, 3, 8.5, null, 11].map(exactRirChoice), [0, 2, 6, 6, null, null, null]);
  assert.deepEqual([loadForOneRepMax(100, 1, 0), loadForOneRepMax(100, 0, -1)], [100, 100]);
  assertClose(loadForOneRepMax(130, 8, 1), 100);
});

test('a deload session: half the sets, rounded up, at 90% of the weight', () => {
  const session: WorkoutSession = {
    exercises: [workoutExercise({ id: 'e', sets: [40, 100, 100, 100].map((weightKg, i) => workoutSet({ id: `s${i}`, reps: 8, weightKg, isWarmup: i === 0 })) })],
  };
  const deload = deloadSession(session, () => halfKilo);
  assert.equal(deload.isDeload, true);
  assert.deepEqual(deload.exercises[0]!.sets.map(({ index, weightKg, reps }) => [index, weightKg, reps]), [[1, 36, 8], [2, 90, 8], [3, 90, 8]]);
  const unweighted = { exercises: [workoutExercise({ id: 'e', sets: [workoutSet({ id: 'a' })] }), workoutExercise({ id: 'f', sets: [workoutSet({ id: 'b', weightKg: 0 })] })] };
  assert.deepEqual(deloadSession(unweighted, () => halfKilo).exercises.map(({ sets: kept }) => kept[0]!.weightKg), [null, 0]);
  assert.deepEqual([0, 1, 5].map(deloadSetCount), [0, 1, 3]);
  const fives = (kg: number) => roundHalfAway(kg / 5) * 5;
  assert.equal(roundedDeloadWeight(15, fives), 10);
  assert.equal(roundedDeloadWeight(5, (kg) => Math.max(fives(kg), 5)), 5, 'nothing lighter exists');
});

const logged = (id: string, index: number, weightKg: number, fields: Partial<WorkoutSet> = {}, equipment: EquipmentRef[] | null = null) =>
  workoutExercise({ id, templateId: 'bench', index, resistanceEquipment: equipment, sets: [one({ id: `${id}-1`, weightKg, reps: 8, rpe: 8, ...fields })] });

test("history is read by appearance, three deep, past deloads, other loads and sessions with nothing", () => {
  const twice = { exercises: [logged('backoff', 2, 60), logged('heavy', 1, 100)] };
  const weightsOf = (sessions: WorkoutSession[], extra = {}) =>
    progressionHistory({ templateId: 'bench', ...extra }, sessions).map((session) => session.map((set) => set.weightKg));
  assert.deepEqual(weightsOf([twice]), [[100]]);
  assert.deepEqual(weightsOf([twice], { occurrence: 1 }), [[60]]);
  assert.equal(weightsOf(Array(5).fill(twice)).length, 3);
  const unlogged = { exercises: [workoutExercise({ id: 'x', templateId: 'bench', sets: [workoutSet({ id: 'open' }), one({ isWarmup: true })] })] };
  assert.deepEqual(weightsOf([unlogged, { exercises: [] }]), []);
  const bar: EquipmentRef[] = [{ kind: 'loadableBar', id: 'barbell' }];
  const dumbbells: EquipmentRef[] = [{ kind: 'freeWeight', id: 'dumbbells' }];
  const sessions = [
    { isDeload: true, exercises: [logged('a', 1, 90, {}, bar)] }, { exercises: [logged('b', 1, 30, {}, dumbbells)] }, { exercises: [logged('c', 1, 100, {}, bar)] },
  ];
  assert.deepEqual(weightsOf(sessions, { resistanceEquipment: bar }), [[100]]);
  const pair = { exercises: [workoutExercise({ id: 'x', templateId: 'bench', sets: [one({ side: 'left', weightKg: 20 }), one({ side: 'right', weightKg: 22 }), one({ parentSetId: 's' })] })] };
  assert.deepEqual(weightsOf([pair]), [[20]]);

  const context = { templateId: 'bench', trackingMode: 'weightReps', rounding: HALF_KILO } as const;
  const suggestions = progressionSuggestions({
    contexts: [{ ...context, setTargets: [{ minReps: 6, maxReps: 8 }] }, { ...context, setTargets: [{ minReps: 20, maxReps: 20 }], occurrence: 1 }],
    history: [twice], adjustmentMode: 'weightFirst',
  });
  assert.deepEqual(Object.keys(suggestions).sort(), ['bench#0', 'bench#1']);
  assert.equal(suggestions['bench#0']!.rationale, 'progressWeight');
  assert.deepEqual([suggestions['bench#1']!.rationale, suggestions['bench#1']!.sets[0]!.weightKg], ['hold', 60]);
});

test('a suggestion is read by set number, a pair sharing one', () => {
  const suggestion: ProgressionSuggestion = { rationale: 'hold', sets: [{ weightKg: 60 }, { weightKg: 62.5 }, {}] };
  const exercise = workoutExercise({
    id: 'e', sets: [workoutSet({ id: 'w', isWarmup: true }), ...(['left', 'right', 'left', 'right', null, null] as const).map((side, i) => workoutSet({ id: `${i}`, side }))],
  });
  assert.deepEqual(exercise.sets.map((set) => suggestionFor(suggestion, set, exercise)?.weightKg), [undefined, 60, 60, 62.5, 62.5, undefined, undefined]);
  assert.equal(suggestionAt(suggestion, -1), null);
});

test('prefill: suggestions win field by field, then last time, then the set as built', () => {
  const suggestion: ProgressionSuggestion = { rationale: 'progressWeight', sets: [{ weightKg: 101.2, reps: 6 }, { reps: 7, targetReps: 9 }] };
  const previousSets = [
    one({ isWarmup: true, weightKg: 40 }), one({ id: 'p1', weightKg: 95, reps: 8, durationSec: 40, distanceMeters: 300, bands: ['Red'] }),
    one({ parentSetId: 'p1', weightKg: 70 }), one({ side: 'left', weightKg: 90, reps: 9 }), one({ side: 'right', weightKg: 85, reps: 9 }),
  ];
  const built = [
    workoutSet({ id: 's1', weightKg: 1, reps: 1, isWarmup: true }), workoutSet({ id: 's1d', parentSetId: 's1', weightKg: 50 }),
    workoutSet({ id: 's2', targetReps: 3 }), workoutSet({ id: 's3', weightKg: 20, reps: 5 }),
  ];
  const fill = (prefill: Parameters<typeof prefillWorkingSets>[1]['prefill'], previous: WorkoutSet[] | null = previousSets) =>
    prefillWorkingSets(built, { prefill, templateId: 't', previousSets: previous, round: halfKilo });
  assert.deepEqual(fill('empty'), built);
  const last = fill('previousValues');
  assert.deepEqual(last[0], { ...built[0], weightKg: 95, reps: 8, durationSec: 40, distanceMeters: 300, bands: ['Red'], isWarmup: false });
  assert.deepEqual([last[1], last[3]], [built[1], built[3]]);
  assert.deepEqual([last[2]!.weightKg, last[2]!.targetReps], [90, 3]);

  const suggested = fill({ suggestions: { 't#0': suggestion } });
  assert.deepEqual([suggested[0]!.weightKg, suggested[0]!.reps], [101, 6]);
  assert.deepEqual([suggested[2]!.weightKg, suggested[2]!.reps, suggested[2]!.targetReps], [90, 7, 9]);
  assert.equal(fill({ suggestions: { 't#0': suggestion } }, null)[2]!.weightKg, null);
  const missing: Record<string, ProgressionSuggestion>[] = [{}, { 't#0': { rationale: 'noHistory', sets: [{}] } }];
  for (const suggestions of missing) assert.equal(fill({ suggestions })[0]!.weightKg, 95);
  assert.equal(prefillSuggestion('empty', 't'), null);
});

test('filling one row, from last time by tracking mode or from a suggestion', () => {
  const row = workoutSet({ id: 'r', weightKg: 50, reps: 1, durationSec: 3 });
  const previous = one({ reps: 10, weightKg: 60, durationSec: 45, distanceMeters: 400, bands: ['Red'] });
  assert.deepEqual(fillingFromPrevious(row, previous, 'weightReps'), { ...row, weightKg: 60, reps: 10, bands: ['Red'] });
  assert.equal(fillingFromPrevious(row, { ...previous, weightKg: null }, 'weightReps').weightKg, 50);
  assert.deepEqual(fillingFromPrevious(row, previous, 'repsOnly'), { ...row, reps: 10 });
  assert.deepEqual(fillingFromPrevious(row, previous, 'timeOnly'), { ...row, durationSec: 45 });
  assert.deepEqual(fillingFromPrevious(row, previous, 'distanceTime'), { ...row, durationSec: 45, distanceMeters: 400 });
  assert.deepEqual(fillingFromSuggestion(row, { weightKg: 52.5, distanceMeters: 100 }), { ...row, weightKg: 52.5, distanceMeters: 100 });
  assert.deepEqual(fillingFromSuggestion(row, { reps: 9, durationSec: 30 }), { ...row, reps: 9, durationSec: 30 });
});

test('warm-ups', () => {
  type WarmUps = Parameters<typeof generateWarmUps>[0];
  const warmUps = (workingWeightKg: number | null, workingReps: number | null = 8, extra: Partial<WarmUps> = {}) => {
    let next = 0;
    return generateWarmUps({ trackingMode: 'weightReps', workingWeightKg, workingReps, setTargets: [], newId: () => `w${next++}`, ...extra });
  };
  const weights = (sets: WorkoutSet[]) => sets.map((set) => set.weightKg);
  const reps = (sets: WorkoutSet[]) => sets.map((set) => set.reps);
  assert.deepEqual([5, 6, 7, 12, 15, null, 0].map((count) => warmUps(100, count).length), [3, 3, 2, 2, 1, 2, 2]);
  assert.deepEqual((['isolationUpper', 'isolationLower', 'core', 'compoundLower'] as const).map((exerciseType) => warmUps(30, 5, { exerciseType }).length), [1, 1, 1, 3]);
  assert.equal(warmUps(100, null, { setTargets: [{ maxReps: 5 }] }).length, 3);
  assert.deepEqual([weights(warmUps(100, 5)), weights(warmUps(60)), weights(warmUps(40, 15))], [[45, 65, 82], [30, 45], [24]]);
  assert.deepEqual(weights(warmUps(null)), [null, null]);
  assert.deepEqual([reps(warmUps(100, 5)), reps(warmUps(100, 10))], [[8, 5, 3], [8, 3]]);
  assert.deepEqual(warmUps(100, 5).map(({ id, index, isWarmup, completedAt }) => [id, index, isWarmup, completedAt]), [['w0', 1, true, null], ['w1', 2, true, null], ['w2', 3, true, null]]);
  assert.deepEqual([0, 1, 2, 3, 4, 5].map((count) => warmUpFractions(count).length), [0, 1, 2, 3, 4, 5]);
  assert.equal(warmUpReps(0.9), 2);

  assert.deepEqual(reps(warmUps(null, 10, { trackingMode: 'repsOnly', count: 2 })), [10, 10]);
  assert.deepEqual(reps(warmUps(null, null, { trackingMode: 'repsOnly', count: 1, setTargets: [{ minReps: 6 }] })), [6]);
  assert.deepEqual(reps(warmUps(null, null, { trackingMode: 'repsOnly', count: 1 })), [null]);
  assert.equal(warmUps(20, 15, { count: 3 }).length, 3, 'a planned count is kept whole');
  for (const trackingMode of ['timeOnly', 'distanceTime', 'repsOnly'] as const) assert.deepEqual(warmUps(100, 8, { trackingMode }), []);
  assert.deepEqual([warmUps(0), warmUps(-30)], [[], []]);
  assert.deepEqual(weights(warmUps(-30, 8, { count: 1 })), [-42], 'assistance warms up with more of it');

  // An empty 20 kg bar: every ramp below 40 kg rounds to the bar.
  const round = (kg: number) => (kg < 20 ? 20 : roundHalfAway(kg / 5) * 5);
  assert.deepEqual([30, 22.5, 20].map((kg) => weights(warmUps(kg, 5, { round }))), [[20, 25], [20], []]);
  assert.deepEqual(warmUps(10, 5, { round: () => 0 }), []);
});
