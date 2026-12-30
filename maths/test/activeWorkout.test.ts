import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  DEFAULT_WORKOUT_SETTINGS, type ExerciseType, type ProgressionSuggestion, type SetKind, type SetTypeChoice, type WorkoutExercise, type WorkoutSet, type WorkoutSettings,
  acceptsTap, addingSubSet, baseRestSeconds, changingSetType, correctionTarget, currentSet, defaultRestSeconds, dropWeightKg, entryEdge,
  fallbackWeightStep, focusAfterLogging, focusWhenRestEnds, fullyCompletedSetCount, heldSeconds, historyKey, holdElapsed, holdRemaining,
  idsRemovedByDeleting, isInRestGrace, isSameLoad, joiningSides, kindOfTarget, lastSet, latestCompletedSet, loadKind, logSet, matchingSet, movingBlock,
  nextBlockExercise, nextPiece, nextSetInBlock, nextSupersetSetId, offersDrop, offersMiniSet, offersSetTypes, pairedSetIds, plannedDropWeightKg,
  primaryAction, progressionReason, propagatingEdit, restAfterCompleting, restAnchor, restToRestore, restWithinExercise, setNumberLabel, setProblem,
  setRowState, setTypeOptions, setsLoggedSince, sharesColumns, sidesPerSet, slotAction, splittingSides, stripItems, subSetKind, subSetOrdinal,
  subSetsRemovedByDeleting, supersetLetters, supersetMembers, supersetRowState, supersetRows, weightRounding, weightStep, weightToKg, workoutBlocks,
  workoutExercise, workoutSet, workingSetNumber,
} from '../src/index.ts';
import { assertClose } from './fixture.ts';

const START = 1_000_000_000;
const settingsWith = (changes: Partial<WorkoutSettings> = {}): WorkoutSettings => ({ ...DEFAULT_WORKOUT_SETTINGS, ...changes });
const settings = settingsWith();
const set = (id: string, fields: Partial<WorkoutSet> = {}) => workoutSet({ id, reps: 8, weightKg: 100, ...fields });
const done = (id: string, fields: Partial<WorkoutSet> = {}) => set(id, { completedAt: START, ...fields });
const of = (id: string, ...sets: WorkoutSet[]) => workoutExercise({ id, sets });
const ids = (rows: readonly { id: string }[]) => rows.map(({ id }) => id);

/** Warm-ups `<id>-w1…`, open, then `<id>-1…`, the first `logged` done. */
function exercise(id: string, { logged = 0, open = 1, warmups = 0, group = null }: { logged?: number; open?: number; warmups?: number; group?: string | null } = {}) {
  return workoutExercise({
    id, templateId: `t-${id}`, name: id.toUpperCase(), supersetGroupId: group,
    sets: [
      ...Array.from({ length: warmups }, (_, i) => set(`${id}-w${i + 1}`, { isWarmup: true })),
      ...Array.from({ length: logged + open }, (_, i) => set(`${id}-${i + 1}`, { completedAt: i < logged ? START : null })),
    ],
  });
}

test('the first set not logged is current, warm-ups and skipped sets included', () => {
  const states = (...sets: WorkoutSet[]) => sets.map((row) => setRowState(row, of('e', ...sets)));
  assert.deepEqual(states(done('w1', { isWarmup: true }), set('w2', { isWarmup: true }), set('s1')), ['done', 'current', 'upcoming']);
  assert.deepEqual(states(set('s1'), done('s2'), set('s3')), ['current', 'done', 'upcoming']);
  assert.equal(currentSet(exercise('b', { logged: 1, open: 0 })), undefined);
  const curls = of('e', set('l', { side: 'left' }), set('r', { side: 'right' }), set('b', { side: 'both' }), set('p'));
  assert.deepEqual(curls.sets.map((row) => setNumberLabel(row, curls)), ['1L', '1R', '2', '3']);
  assert.equal(workingSetNumber(set('elsewhere'), curls), 3);
});

test("why today's numbers differ from last time", () => {
  const last = of('e0', done('a', { reps: 5 }), done('b', { reps: 6 }), done('r', { reps: 1, side: 'right' }), done('w', { reps: 1, isWarmup: true }));
  const heavier: ProgressionSuggestion = { rationale: 'progressWeight', sets: [{}, { weightKg: 102.5, reps: 5 }] };
  const reason = (rationale: ProgressionSuggestion['rationale'], first: ProgressionSuggestion['sets'][number]) =>
    progressionReason({ suggestion: { rationale, sets: [first] }, last });
  assert.deepEqual(progressionReason({ suggestion: heavier, last }), { rationale: 'progressWeight', changeKg: 2.5, lastMinReps: 5 });
  assert.deepEqual(progressionReason({ suggestion: heavier, last: of('e0', done('a', { reps: null })) }), { rationale: 'progressWeight', changeKg: 2.5, lastMinReps: null });
  assert.deepEqual(reason('addReps', { weightKg: 100, reps: 6 }), { rationale: 'addReps', addedReps: 1 });
  assert.deepEqual(reason('deload', { weightKg: 90, reps: 8 }), { rationale: 'deload', changeKg: -10 });
  assert.equal(reason('hold', { weightKg: 100, reps: 5 }), null);
  assert.equal(reason('progressWeight', { weightKg: 100, reps: 5 }), null, 'rounded to nothing');
  assert.equal(reason('progressWeight', { reps: 5 }), null);
  assert.equal(reason('addReps', { weightKg: 100, reps: 5 }), null);
  assert.equal(reason('addReps', { weightKg: 100 }), null);
  assert.equal(reason('noHistory', {}), null);
  assert.equal(progressionReason({ suggestion: heavier, last: null }), null);
  assert.equal(progressionReason({ suggestion: null, last }), null);
  assert.equal(progressionReason({ suggestion: heavier, last: of('e0', set('a')) }), null);

  const planned = (...sets: WorkoutSet[]) => progressionReason({ suggestion: { rationale: 'progressWeight', sets: [{ weightKg: 102.5, reps: 5 }] }, last, planned: of('e1', ...sets) });
  assert.notEqual(planned(set('w', { weightKg: 60, isWarmup: true }), set('a', { weightKg: 102.5, reps: 5 })), null);
  assert.notEqual(planned(), null);
  for (const edited of [{ reps: 5 }, { weightKg: null, reps: 5 }, { weightKg: 102.5, reps: 6 }]) assert.equal(planned(set('a', edited)), null);
});

test('a superset is one block, placed where its first member is', () => {
  const exercises = [exercise('a'), exercise('b', { group: 'g' }), exercise('c'), exercise('d', { group: 'g' }), exercise('e', { group: 'h' })];
  assert.deepEqual(workoutBlocks(exercises), [['a'], ['b', 'd'], ['c'], ['e']]);
  assert.deepEqual(supersetMembers('d', exercises)?.map(({ id }) => id), ['b', 'd']);
  for (const id of ['a', 'e', null]) assert.equal(supersetMembers(id, exercises), null);
  assert.equal(nextSetInBlock(['x'], exercises), null);
  assert.equal(nextBlockExercise(-1, [], []), null);
});

test('the log button walks a superset in rounds, then moves on, then finishes', () => {
  const action = (current: string | null, ...exercises: WorkoutExercise[]) => {
    const result = primaryAction(exercises, current);
    return result && (result.type === 'log' ? result.setId : result.type === 'next' ? `> ${result.exerciseId}` : 'finish');
  };
  const a = (logged: number, open: number, warmups = 0) => exercise('a', { logged, open, warmups, group: 'g' });
  const b = (logged: number, open: number) => exercise('b', { logged, open, group: 'g' });
  assert.equal(action('a', a(0, 2), b(0, 2)), 'a-1');
  assert.equal(action('b', a(1, 1), b(0, 2)), 'b-1');
  assert.equal(action('a', a(1, 1), b(0, 2)), '> b');
  assert.equal(action('a', a(1, 1), b(1, 1)), 'a-2');
  assert.equal(action('b', a(1, 1), b(1, 1)), 'b-2', 'the member showing goes first in a round');
  assert.equal(action('a', a(2, 0), b(2, 1)), '> b');
  assert.equal(action('b', a(0, 2, 1), b(0, 2)), '> a', 'warm-ups come before the first round');
  assert.equal(action('a', a(0, 2, 1), b(0, 2)), 'a-w1');
  const finished = (id: string) => exercise(id, { logged: 1, open: 0 });
  assert.equal(action('b', exercise('a'), finished('b'), finished('c')), '> a');
  assert.equal(action(null, exercise('a'), finished('b')), '> a');
  assert.equal(action('a', finished('a')), 'finish');
  assert.equal(action('a', exercise('a', { open: 0 })), null);
  assert.equal(action(null), null);
});

test('where the card goes once a set is logged', () => {
  const focus = (setId: string, exercises: WorkoutExercise[], restFollows = false, changes = {}) =>
    focusAfterLogging(setId, exercises, { settings: settingsWith(changes), restFollows });
  const round = [exercise('a', { logged: 1, group: 'g' }), exercise('b', { open: 2, group: 'g' })];
  assert.deepEqual([focus('a-1', round), focus('a-1', round, true)], ['b', 'b']);
  assert.equal(focus('a-1', round, false, { supersetAutoScroll: false }), null);
  assert.equal(focus('missing', round), null);
  assert.equal(focus('b-1', [exercise('a', { logged: 1, group: 'g' }), exercise('b', { logged: 1, group: 'g' })], true), 'a');
  assert.equal(focus('b-1', [exercise('a', { logged: 1, open: 0, group: 'g' }), exercise('b', { logged: 1, open: 2, group: 'g' })]), null);
  const circuit = [exercise('a', { logged: 1, group: 'g' }), exercise('b', { logged: 1, open: 0, group: 'g' }), exercise('c', { open: 2, group: 'g' })];
  assert.equal(focus('a-1', circuit), 'c');
  assert.equal(focus('a-1', [exercise('a', { logged: 1 }), exercise('b')]), null);
  const finished = [exercise('a', { logged: 1, open: 0 }), exercise('b', { logged: 1, open: 0 }), exercise('c', { group: 'g' }), exercise('d', { group: 'g' })];
  assert.deepEqual([focus('a-1', finished, true), focus('a-1', finished), focus('a-1', finished, false, { exerciseAutoNext: false })], [null, 'c', null]);

  // A set's pieces come before the partner's round.
  const withDrop = (completedAt: number | null) => [
    { ...round[0]!, sets: round[0]!.sets.toSpliced(1, 0, set('a-1-d', { kind: 'drop', parentSetId: 'a-1', completedAt })) }, round[1]!,
  ];
  assert.equal(nextSetInBlock(['a', 'b'], withDrop(null), 1)?.setId, 'a-1-d');
  assert.deepEqual([focus('a-1', withDrop(null)), focus('a-1-d', withDrop(START))], [null, 'b']);

  const atRestEnd = (current: string, exercises = finished, changes = {}) => focusWhenRestEnds(current, exercises, settingsWith(changes));
  assert.deepEqual([atRestEnd('a'), atRestEnd('c'), atRestEnd('missing')], ['c', null, null]);
  assert.deepEqual([atRestEnd('a', finished, { exerciseAutoNext: false }), atRestEnd('b', finished.slice(0, 2))], [null, null]);
});

test('blocks move whole, and cards come in from the side they lie on', () => {
  const plain = ['a', 'b', 'c', 'd'].map((id) => exercise(id));
  const move = (id: string, index: number, exercises = plain) => ids(movingBlock(id, index, exercises)).join('');
  assert.deepEqual([move('a', 2), move('d', 1), move('a', 9), move('c', -3), move('b', 1), move('zz', 0)], ['bcad', 'adbc', 'bcda', 'cabd', 'abcd', 'abcd']);
  const superset = [exercise('a'), exercise('b', { group: 'g' }), exercise('c', { group: 'g' }), exercise('d')];
  assert.deepEqual([move('b', 2, superset), move('d', 0, superset)], ['adbc', 'dabc']);
  const order = [['a'], ['b', 'd'], ['c']];
  const edges = ([['a', 'c'], ['a', 'd'], ['d', 'b'], [null, 'a'], ['c', 'new'], ['c', 'a'], ['c', 'b']] as const).map(([from, to]) => entryEdge(from, to, order));
  assert.deepEqual(edges, [...Array(5).fill('trailing'), 'leading', 'leading']);
});

test('logging stamps the set, and answers the rest and the next focus', () => {
  const now = START + 500_000;
  const log = (setId: string, exercises: WorkoutExercise[], extra = {}) => logSet(setId, { exercises }, { settings, context: {}, now, ...extra });
  const bench = workoutExercise({ id: 'a', weightUnit: 'pounds', loadsPerSet: 2, sets: [set('a-1'), set('a-2')] });
  const outcome = log('a-1', [bench])!;
  const [first, second] = outcome.session.exercises[0]!.sets;
  assert.deepEqual([first!.completedAt, first!.weightUnit, first!.loadCount, second!.completedAt], [now, 'pounds', 2, null]);
  assert.deepEqual([outcome.problem, outcome.restSeconds, outcome.focusExerciseId], [null, 90, null]);
  assert.equal(bench.sets[0]!.completedAt, null, 'the session passed in is untouched');

  const invalid = [of('a', set('a-1', { reps: null }))];
  assert.deepEqual(log('a-1', invalid), { session: { exercises: invalid }, problem: 'noReps', restSeconds: null, focusExerciseId: null });
  assert.deepEqual([log('a-1', [exercise('a', { logged: 1 })]), log('missing', [bench])], [null, null]);
  assert.equal(log('b-2', [exercise('a', { logged: 2, open: 0 }), exercise('b', { logged: 1 })], { customRestSeconds: 120 })!.restSeconds, null);
  assert.equal(log('a-1', [exercise('a', { open: 2 })], { customRestSeconds: 45 })!.restSeconds, 45);
  const walk = log('a-1', [exercise('a', { open: 2, group: 'g' }), exercise('b', { open: 2, group: 'g' })])!;
  assert.deepEqual([walk.focusExerciseId, walk.restSeconds], ['b', null]);
  assert.equal(log('a-1', [of('a', set('a-1', { weightKg: -30 }))], { isAssisted: true })!.problem, null);
});

test('the latest set, the receipt and the correction row', () => {
  const at = (id: string, seconds: number, fields = {}) => set(id, { completedAt: START + seconds * 1000, ...fields });
  const bench = of('e1', at('w1', 10, { isWarmup: true }), at('s1', 100), at('s2', 300), set('s3'));
  const squat = of('e2', at('q1', 200), at('q2', 300));
  assert.equal(latestCompletedSet([bench, squat])?.id, 's2', 'the first of two at once');
  assert.equal(latestCompletedSet([of('e', set('s'))]), null);
  assert.deepEqual(ids(setsLoggedSince([bench, squat], START + 150_000)), ['q1', 's2', 'q2']);
  assert.deepEqual([setsLoggedSince([bench], null), setsLoggedSince([bench], START + 300_000)], [[], []]);
  assert.equal(correctionTarget(bench, bench.sets[2]!), 's2');
  for (const latest of [bench.sets[0]!, bench.sets[3]!, squat.sets[0]!, null]) assert.equal(correctionTarget(bench, latest), null);
});

test('an edit carries onto the open sets, on its side, that held what it held', () => {
  const edit = (index: number, change: Partial<WorkoutSet>, before: WorkoutSet[], original = before[index]!) => {
    const edited = { ...before[index]!, ...change };
    return propagatingEdit({ edit: edited, original, sets: before.with(index, edited) });
  };
  const weights = (rows: WorkoutSet[]) => rows.map((row) => row.weightKg);
  const sets = [set('s1'), set('s2'), set('s3', { weightKg: 80 })];
  assert.deepEqual(weights(edit(0, { weightKg: 82.5 }, sets)), [82.5, 82.5, 80]);
  assert.deepEqual(weights(edit(0, { weightKg: 82.5 }, sets, { ...sets[0]!, weightKg: 80 })), [82.5, 100, 82.5]);
  const sides = (['left', 'right', 'left', 'right'] as const).map((side, i) => set(`${i}`, { side }));
  assert.deepEqual(weights(edit(0, { weightKg: 90 }, sides)), [90, 100, 90, 100]);
  assert.deepEqual(weights(edit(1, { weightKg: 110 }, [done('s1'), set('s2'), done('s3'), set('s4')])), [100, 110, 100, 110]);
  assert.deepEqual(weights(edit(0, { weightKg: 110 }, [done('s1'), set('s2')])), [110, 100], 'correcting a logged set carries nowhere');
  assert.deepEqual(edit(0, { reps: 6 }, [set('s1'), set('s2'), set('s3', { reps: 12 })]).map((row) => row.reps), [6, 6, 12]);
  assert.deepEqual(edit(0, {}, sets), sets);
});

test('the rest timer sits under the set it follows', () => {
  const squat = of('e1', done('w', { isWarmup: true }), done('s1'), set('s2'));
  assert.deepEqual(restAnchor(squat, squat.sets[1]!, START + 1), { belowSetId: 's1' });
  assert.deepEqual(restAnchor(squat, squat.sets[1]!, null), { belowSetId: 's1' });
  for (const rested of [squat.sets[0]!, squat.sets[2]!, done('elsewhere'), null]) assert.equal(restAnchor(squat, rested, START), 'top');
  assert.equal(restAnchor(squat, squat.sets[1]!, START - 1), null, 'a set was logged since');
  assert.deepEqual([START + 1, START, null].map((end) => restToRestore(end, START)), ['running', 'ended', 'none']);
});

test('what the button does, and when it takes a tap', () => {
  const primary = { type: 'log', exerciseId: 'e1', setId: 's1' } as const;
  const slot = (restEnd: number | null, isPaused = false) => slotAction({ primary, restEnd, isPaused, now: START });
  assert.deepEqual([slot(null), slot(START), slot(START + 1), slot(START + 1, true)], [primary, primary, { type: 'skipRest' }, { type: 'resume' }]);
  assert.equal(slotAction({ primary: null, restEnd: null, isPaused: false, now: START }), null);
  assert.deepEqual([-100, 0, 990, 1000].map((ms) => isInRestGrace(START, START + ms)), [false, true, true, false]);
  assert.deepEqual([0, 390, 400].map((ms) => acceptsTap(START, START + ms)), [false, false, true]);
  assert.ok(acceptsTap(null, START));
});

test('a timed hold', () => {
  assert.deepEqual([42_400, -5000].map((ms) => holdElapsed(START, START + ms)), [42, 0]);
  assert.equal(holdElapsed(null, START), 0);
  assert.deepEqual([42_600, 300].map((ms) => heldSeconds(START, START + ms)), [43, null]);
  assert.deepEqual([30_000, 50_000].map((ms) => holdRemaining(START, 45, START + ms)), [15, 0]);
  assert.deepEqual([holdRemaining(null, 45, START), holdRemaining(START, null, START)], [null, null]);
});

const member = (id: string, working: number, { warmups = 0, loggedWarmups = 0, split = false, mode = 'weightReps' as const } = {}) =>
  workoutExercise({
    id, supersetGroupId: 'g', trackingMode: mode,
    sets: [
      ...Array.from({ length: warmups }, (_, i) => set(`${id}-w${i + 1}`, { isWarmup: true, completedAt: i < loggedWarmups ? START : null })),
      ...Array.from({ length: working }, (_, i) =>
        (split ? (['left', 'right'] as const) : [null]).map((side) => set(`${id}-${i + 1}${side?.[0] ?? ''}`, { side })),
      ).flat(),
    ],
  });
const layout = (...members: WorkoutExercise[]) => supersetRows(members, 'A').map((row) => `${row.badge ?? 'warm-ups'} ${row.setId ?? row.exerciseId}${row.endsRound ? '.' : ''}`);

test("a superset's table runs in rounds, under its warm-ups", () => {
  assert.deepEqual(layout(member('a', 3), member('b', 1), member('c', 2)), ['A1·1 a-1', 'A2·1 b-1', 'A3·1 c-1.', 'A1·2 a-2', 'A3·2 c-2.', 'A1·3 a-3.']);
  assert.deepEqual(layout(member('a', 1, { warmups: 2, loggedWarmups: 1 }), member('b', 1, { warmups: 1 })), [
    'warm-ups a', 'A1W a-w2', 'A2W b-w1.', 'A1·1 a-1', 'A2·1 b-1.',
  ]);
  assert.deepEqual(layout(member('a', 1, { split: true }), member('b', 1)), ['A1·1L a-1l', 'A1·1R a-1r', 'A2·1 b-1.']);
  assert.deepEqual(layout(member('a', 0)), []);
  const a = member('a', 2);
  const dropped = { ...a, sets: addingSubSet('drop', 'a-1', a.sets, { id: 'a-1d', weightKg: 64 }) };
  assert.deepEqual(layout(dropped, member('b', 1)), ['A1·1 a-1', 'A1·1 a-1d', 'A2·1 b-1.', 'A1·2 a-2.']);
});

test("only the round's next set is current on a superset's card", () => {
  const [a, b] = [member('a', 2), member('b', 2)];
  assert.deepEqual(['a', 'zz', 'b'].map((current) => nextSupersetSetId([a, b], current)), ['a-1', 'a-1', 'b-1']);
  assert.equal(nextSupersetSetId([member('a', 0)], 'a'), null);
  assert.deepEqual([supersetRowState(a.sets[0]!, a, true), supersetRowState(b.sets[0]!, b, false)], ['current', 'upcoming']);
});

test('one row of headings only for one mode in one unit', () => {
  const units = (exercise: WorkoutExercise) => (exercise.id === 'b' ? { weight: 'lb', distance: 'mi' } : { weight: 'kg', distance: 'm' });
  const mode = (id: string, trackingMode: WorkoutExercise['trackingMode']) => ({ ...member(id, 1), trackingMode });
  assert.ok(sharesColumns([mode('a', 'weightReps'), mode('c', 'weightReps')], units));
  assert.ok(sharesColumns([mode('a', 'repsOnly'), mode('b', 'repsOnly')], units));
  assert.ok(!sharesColumns([mode('a', 'weightReps'), mode('c', 'repsOnly')], units));
  assert.ok(!sharesColumns([mode('a', 'weightReps'), mode('b', 'weightReps')], units));
  assert.ok(!sharesColumns([mode('a', 'distanceTime'), mode('b', 'distanceTime')], units));
});

test('the strip has one item a block, counting working sets', () => {
  const items = stripItems(
    [
      exercise('a', { logged: 1, open: 1, warmups: 2, group: 'g' }), exercise('b', { logged: 1, open: 0 }), exercise('c', { group: 'g' }),
      exercise('d', { group: 'h' }), exercise('e', { open: 0, group: 'h' }), exercise('f', { open: 0 }),
    ],
    'c',
  );
  assert.deepEqual(items.map((item) => [item.id, item.names.join(), item.supersetLetter, item.doneSets, item.totalSets, item.isComplete, item.isCurrent]), [
    ['a', 'A,C', 'A', 1, 3, false, true], ['b', 'B', null, 1, 1, true, false], ['d', 'D,E', 'B', 0, 1, false, false], ['f', 'F', null, 0, 0, false, false],
  ]);
  const halfPair = stripItems([of('a', done('l', { side: 'left' }), set('r', { side: 'right' }))], null)[0]!;
  assert.deepEqual([halfPair.doneSets, halfPair.totalSets, halfPair.isCurrent], [0, 1, false]);
  const many = Array.from({ length: 27 }, (_, i) => [exercise(`x${i}`, { group: `g${i}` }), exercise(`y${i}`, { group: `g${i}` })]).flat();
  assert.deepEqual([supersetLetters(many).size, supersetLetters(many).get('g25')], [26, 'Z']);
});

test('sides split into a left and a right, and join again', () => {
  let next = 0;
  const split = splittingSides([set('1'), done('2', { side: 'both', reps: 6, machineBaseKg: 10 })], () => `new-${next++}`);
  assert.deepEqual(split.map(({ id, side, index, reps, completedAt }) => [id, side, index, reps, completedAt]), [
    ['1', null, 1, 8, null], ['2', 'left', 2, 6, START], ['new-0', 'right', 3, 6, START],
  ]);
  const joined = joiningSides([
    done('1', { side: 'left', weightKg: 20 }), set('2', { side: 'right', weightKg: 22.5 }), done('3', { side: 'left' }), done('4', { side: 'right' }),
    set('5', { side: 'right' }), set('w', { isWarmup: true }),
  ]);
  assert.deepEqual(joined.map(({ id, side, index, completedAt }) => [id, side, index, completedAt]), [['1', 'both', 1, null], ['3', 'both', 2, START], ['5', 'both', 3, null], ['w', null, 4, null]]);
  assert.equal(joined[0]!.weightKg, 20);
  assert.deepEqual([sidesPerSet(of('e', ...split)), sidesPerSet(of('e', ...joined)), sidesPerSet(of('e', set('1')))], [['left', 'right'], ['both'], [null]]);
  assert.deepEqual(pairedSetIds(split, 'missing'), []);
  assert.deepEqual(pairedSetIds(split, 'new-0'), ['2', 'new-0']);
  assert.equal(fullyCompletedSetCount([done('l', { side: 'left' }), set('r', { side: 'right' })]), 0);
});

test('last time is matched by number and side, a warm-up by its place', () => {
  const last = of('p', set('w1', { isWarmup: true }), set('w2', { isWarmup: true }), set('l1', { side: 'left' }), set('r1', { side: 'right' }), set('l2', { side: 'left' }));
  const today = of('c', ...['a', 'b', 'c'].map((id) => set(id, { isWarmup: true })), set('L', { side: 'left' }), set('R', { side: 'right' }), set('L2', { side: 'left' }), set('R2', { side: 'right' }));
  const match = (rows: WorkoutExercise, previous: WorkoutExercise) => rows.sets.map((row) => matchingSet(row, rows, previous)?.id ?? null);
  assert.deepEqual(match(today, last), ['w1', 'w2', null, 'l1', 'r1', 'l2', null]);
  assert.equal(matchingSet(set('stray', { isWarmup: true }), today, last), null);
  assert.deepEqual(match(of('c', set('1', { side: 'both' }), set('2')), last), ['l1', 'l2'], 'a row for both takes the left');
  assert.deepEqual(match(of('c', set('L', { side: 'left' }), set('R', { side: 'right' })), of('p', set('both'))), ['both', 'both']);
  const twice = { exercises: [{ ...exercise('x'), index: 2, templateId: 't' }, { ...exercise('y'), index: 1, templateId: 't' }] };
  assert.deepEqual(twice.exercises.map((e) => historyKey(e, twice)), ['t#1', 't#0']);
  assert.equal(historyKey(of('z'), twice), 'z#0');
});

test('the kind of load a variation lifts', () => {
  const kind = (...refs: [Parameters<typeof loadKind>[0][number]['kind'], string][]) => loadKind(refs.map(([k, id]) => ({ kind: k, id })));
  assert.equal(kind(['freeWeight', 'weight_plates'], ['loadableBar', 'barbell']), 'barAndPlates');
  assert.equal(kind(['freeWeight', 'weight_plates'], ['freeWeight', 'dumbbells']), 'freeWeight:dumbbells');
  assert.equal(kind(['freeWeight', 'weight_plates']), 'freeWeight:weight_plates');
  assert.deepEqual(
    (['plateLoadedMachine', 'cableMachine', 'pinLoadedMachine', 'fixedWeightBar', 'bodyWeight', 'bands', 'supportEquipment'] as const).map((k) => kind([k, 'x'])),
    ['plateMachine', 'stack', 'stack', 'fixedBar', 'bodyweight', 'bands', null],
  );
  const bar = [{ kind: 'loadableBar', id: 'barbell' }] as const;
  assert.ok(isSameLoad(null, bar) && isSameLoad(bar, undefined) && isSameLoad(bar, bar));
  assert.ok(!isSameLoad(bar, [{ kind: 'bands', id: 'b' }]));
});

const dropOf = (parentSetId: string, id: string, fields: Partial<WorkoutSet> = {}) => set(id, { kind: 'drop', parentSetId, ...fields });
const miniOf = (parentSetId: string, id: string, fields: Partial<WorkoutSet> = {}) => set(id, { parentSetId, ...fields });

test("the set-number menu offers five types, a plan's other kind kept, and the rows each takes", () => {
  const five: SetTypeChoice[] = ['standard', 'warmup', 'drop', 'myo', 'amrap'];
  assert.deepEqual(setTypeOptions(set('s')), five);
  assert.deepEqual(setTypeOptions(set('w', { isWarmup: true })), five);
  assert.deepEqual(setTypeOptions(set('s', { kind: 'restPause' })), [...five, 'restPause']);
  assert.deepEqual([offersSetTypes(set('s')), offersSetTypes(dropOf('s', 'd'))], [true, false]);
  assert.deepEqual([set('s', { kind: 'drop' }), set('s'), dropOf('s', 'd'), set('w', { kind: 'drop', isWarmup: true })].map(offersDrop), [true, false, false, false]);
  const takesMinis = (['myo', 'restPause', 'cluster', 'standard', 'amrap', 'partials', 'stretch', 'hold'] as SetKind[]).map((kind) => offersMiniSet(set('s', { kind })));
  assert.deepEqual(takesMinis, [true, true, true, false, false, false, false, false]);
  assert.deepEqual([miniOf('s', 'm', { kind: 'myo' }), set('w', { kind: 'myo', isWarmup: true })].map(offersMiniSet), [false, false]);
  assert.deepEqual([kindOfTarget('failure'), kindOfTarget('myo')], ['amrap', 'myo']);
});

test('changing the type keeps the rows it has a use for, and gives a drop or myo set its first', () => {
  const change = (choice: SetTypeChoice, setId: string, ...sets: WorkoutSet[]) => changingSetType(choice, setId, sets, { firstSubSetId: 'new', dropWeightKg: 80 });
  const rows = (sets: WorkoutSet[]) => sets.map((row) => `${row.id}:${subSetKind(row) ?? (row.isWarmup ? 'warmup' : row.kind)}:${row.weightKg}`);
  assert.deepEqual(rows(change('drop', 's1', set('s1'), set('s2'))), ['s1:drop:100', 'new:drop:80', 's2:standard:100']);
  assert.deepEqual(rows(change('myo', 's1', set('s1', { kind: 'drop' }), dropOf('s1', 'd1'))), ['s1:myo:100', 'new:mini:100']);
  assert.deepEqual(rows(change('drop', 's1', set('s1', { kind: 'myo' }), miniOf('s1', 'm1'))), ['s1:drop:100', 'new:drop:80']);
  assert.deepEqual(rows(change('cluster', 's1', set('s1', { kind: 'myo' }), miniOf('s1', 'm1'))), ['s1:cluster:100', 'm1:mini:100']);
  assert.deepEqual(rows(change('warmup', 's1', set('s1', { kind: 'drop' }), dropOf('s1', 'd1'), set('s2'))), ['s1:warmup:100', 's2:standard:100']);
  assert.deepEqual(rows(change('amrap', 'l', set('l', { side: 'left' }), set('r', { side: 'right' }))), ['l:amrap:100', 'r:amrap:100']);
  const before = [set('s1', { kind: 'drop' }), dropOf('s1', 'd1')];
  assert.deepEqual([change('drop', 's1', ...before), change('warmup', 'zz', ...before)], [before, before]);
});

test('a new sub-row goes after those its set and pair have', () => {
  const sets = [set('s1'), set('s2', { authorId: 'me', index: 4 }), dropOf('s2', 'd1'), set('s3')];
  const added = addingSubSet('drop', 's2', sets, { id: 'd2', weightKg: 60 });
  assert.deepEqual(ids(added), ['s1', 's2', 'd1', 'd2', 's3']);
  assert.deepEqual(added[3], workoutSet({ id: 'd2', authorId: 'me', index: 5, weightKg: 60, kind: 'drop', parentSetId: 's2' }));
  assert.deepEqual(ids(addingSubSet('mini', 'l', [set('l', { side: 'left' }), set('r', { side: 'right' })], { id: 'm', weightKg: 1 })), ['l', 'r', 'm']);
  assert.deepEqual(addingSubSet('drop', 'zz', sets, { id: 'd', weightKg: 1 }), sets);
});

test('a drop is lighter than the piece before', () => {
  const kilograms = fallbackWeightStep('kilograms');
  assert.deepEqual([100, 57.5, -30, null].map((kg) => dropWeightKg(kg, kilograms, 'kilograms')), [80, 45, -30, null]);
  const rack = weightStep({ type: 'list', weights: [10, 20] });
  assert.deepEqual([20, 10].map((kg) => dropWeightKg(kg, rack, 'kilograms')), [10, 10]);
  assert.equal(dropWeightKg(20, weightStep({ type: 'bands' }), 'kilograms'), 16);
  assertClose(dropWeightKg(weightToKg(100, 'pounds'), fallbackWeightStep('pounds'), 'pounds'), weightToKg(80, 'pounds'));
  const rounding = weightRounding({ step: kilograms, preferredUnit: 'kilograms' });
  assert.deepEqual([100, null, -20].map((kg) => plannedDropWeightKg(kg, 20, rounding)), [80, null, -20]);
  assert.equal(plannedDropWeightKg(101, 20, null), 81);
  assert.equal(plannedDropWeightKg(20, 1, rounding), 17.5, 'one increment lighter where it rounds back');
});

test('deleting a set takes its pair and their rows', () => {
  const sets = [set('s1'), dropOf('s1', 'd1'), dropOf('s1', 'd2'), miniOf('s1', 'm1'), set('s2')];
  assert.deepEqual([idsRemovedByDeleting('s1', sets), idsRemovedByDeleting('d2', sets)], [['s1', 'd1', 'd2', 'm1'], ['d2']]);
  assert.deepEqual([subSetsRemovedByDeleting('s1', sets), subSetsRemovedByDeleting('s2', sets)], [{ drops: 2, minis: 1 }, { drops: 0, minis: 0 }]);
  const pair = [set('l', { side: 'left' }), set('r', { side: 'right' }), dropOf('l', 'dl', { side: 'left' }), dropOf('r', 'dr', { side: 'right' })];
  assert.deepEqual([idsRemovedByDeleting('r', pair), subSetsRemovedByDeleting('l', pair)], [['l', 'r', 'dl', 'dr'], { drops: 1, minis: 0 }]);
});

test("a drop's or mini-set's last is last time's of its kind and place", () => {
  const last = of('e', set('p1'), dropOf('p1', 'pd1'), miniOf('p1', 'pm1'), dropOf('p1', 'pd2'), set('p2'));
  const today = of('e', set('s1'), dropOf('s1', 'd1'), dropOf('s1', 'd2'), dropOf('s1', 'd3'), miniOf('s1', 'm1'), set('s2'), dropOf('s2', 'd4'), set('s3'), dropOf('s3', 'd5'));
  const lastIds = (rows: WorkoutExercise, previous: WorkoutExercise | null) => rows.sets.map((row) => lastSet(row, rows, previous)?.id ?? null);
  assert.deepEqual(lastIds(today, last), ['p1', 'pd1', 'pd2', null, 'pm1', 'p2', null, null, null]);
  assert.equal(lastSet(today.sets[0]!, today, null), null);
  assert.deepEqual([today.sets[2]!, today.sets[0]!].map((row) => subSetOrdinal(row, today.sets)), [2, 0]);
  const split = of('e', set('l', { side: 'left' }), set('r', { side: 'right' }), dropOf('l', 'dl', { side: 'left' }));
  assert.equal(lastSet(split.sets[2]!, split, last)?.id, 'pd1', 'a limb takes a row for both');
  assert.deepEqual(lastIds(of('e', dropOf('gone', 'd'), set('s1'), dropOf('s1', 'd1'), dropOf('d1', 'd2')), last), [null, 'p1', 'pd1', null]);
});

test('the next piece, and the breath before it', () => {
  const bench = of('e', done('s1'), set('s2', { kind: 'drop' }), dropOf('s2', 'd1'), dropOf('s2', 'd2'), set('s3'));
  const next = (id: string, exercise = bench) => {
    const hint = nextPiece(id, exercise, settings);
    return hint && [hint.piece.id, hint.ordinal, hint.restSeconds];
  };
  assert.deepEqual([next('s2'), next('d1')], [['d1', 1, 0], ['d2', 2, 0]]);
  for (const id of ['s1', 'd2', 's3', 'missing']) assert.equal(next(id), null);
  assert.deepEqual(next('s', of('e', set('s', { kind: 'restPause' }), miniOf('s', 'm'))), ['m', 1, 20]);
  assert.deepEqual(next('s', of('e', set('s'), miniOf('gone', 'm'))), ['m', 1, 0]);
  for (const kind of ['partials', 'stretch', 'hold'] as const) assert.deepEqual(next('s', of('e', set('s'), miniOf('s', 'p', { kind }))), ['p', 1, null]);
});

const REST = settingsWith({ defaultRestDurationSeconds: 100, warmUpRestScaling: 0.5, sideSetRestScaling: 0.25, betweenExercisesRestScaling: 2, restBetweenSideSets: true });

test('the rest within an exercise follows where the set sits', () => {
  const rest = (id: string, sets: WorkoutSet[], changes: Partial<WorkoutSettings> = {}, custom?: number) =>
    restWithinExercise(sets.find((row) => row.id === id) ?? set(id), of('e', ...sets), { ...REST, ...changes }, {}, custom);
  const warm = (id: string) => set(id, { isWarmup: true });
  const plain = [warm('w1'), warm('w2'), set('x1'), set('x2')];
  assert.deepEqual(['w1', 'w2', 'x1', 'x2', 'elsewhere'].map((id) => rest(id, plain)), [null, 50, 100, 200, 100]);
  assert.equal(rest('w1', plain, {}, 45), 45);
  assert.deepEqual([rest('w2', plain, { restAfterLastWarmUp: false }), rest('w2', plain, { warmUpRestScaling: 0 }), rest('x2', plain, { restBetweenExercises: false })], [null, null, null]);
  const sides = [set('l1', { side: 'left' }), set('r1', { side: 'right' }), set('l2', { side: 'left' }), set('r2', { side: 'right' })];
  assert.deepEqual([rest('l1', sides), rest('r1', sides), rest('l1', sides, { restBetweenSideSets: false })], [25, 100, null]);

  const drops = [set('x1'), dropOf('x1', 'd1'), set('x2'), dropOf('x2', 'd2')];
  assert.deepEqual(['x1', 'd1', 'x2', 'd2'].map((id) => rest(id, drops)), [null, 100, null, 200]);
  const breath = (kind: SetKind, changes = {}, pieceKind = kind) => rest('x1', [set('x1', { kind }), miniOf('x1', 'm', { kind: pieceKind }), set('x2')], changes);
  assert.deepEqual((['myo', 'restPause', 'cluster'] as const).map((kind) => breath(kind)), [15, 20, 15]);
  assert.deepEqual((['myo', 'restPause', 'cluster'] as const).map((kind) => breath(kind, { intraSetRestSeconds: 25 })), [25, 25, 25]);
  const own = { intraSetRestSeconds: 25, intraSetRestMyoSeconds: 10, intraSetRestPauseSeconds: 30, intraSetRestClusterSeconds: 0 };
  assert.deepEqual((['myo', 'restPause', 'cluster', 'standard'] as const).map((kind) => breath(kind, own, 'standard')), [10, 30, null, null]);
  assert.equal(rest('x1', [set('x1'), miniOf('x1', 'm'), set('x2')]), null);
});

test('the base rest is the narrowest setting, then the type and its reps', () => {
  const typed = settingsWith({ defaultRestDurationSeconds: 100, restDurationsByExerciseType: { compoundUpper: 70 } });
  const exerciseType = 'compoundUpper' as const;
  const base = (context: Parameters<typeof baseRestSeconds>[1]) => baseRestSeconds(typed, context);
  assert.equal(base({ restOverrideSeconds: 30, exerciseType, planRestSeconds: 150 }), 150);
  assert.equal(base({ restOverrideSeconds: 30, exerciseType, planRestSeconds: 0 }), 30);
  assert.equal(base({ restOverrideSeconds: 0, exerciseType }), 70);
  assert.equal(base({}), 100);
  assert.deepEqual([5, 6, 7, null, 0].map((reps) => defaultRestSeconds('compoundLower', reps)), [180, 180, 120, 120, 120]);
  assert.deepEqual([defaultRestSeconds('isolationUpper', 5), defaultRestSeconds('isolationLower'), defaultRestSeconds('core', 5)], [90, 90, 60]);
  // The user's rest for heavy sets is for multi-joint work of six reps or fewer, whatever its type's is.
  const own = settingsWith({ restDurationsByExerciseType: { heavy: 240, compoundLower: 100, isolationUpper: 80 } });
  const rest = (type: ExerciseType, reps: number | null) => baseRestSeconds(own, { exerciseType: type }, reps);
  assert.deepEqual([rest('compoundLower', 5), rest('compoundLower', 8), rest('compoundLower', null), rest('isolationUpper', 5)], [240, 100, 100, 80]);
  assert.deepEqual([rest('compoundUpper', 6), rest('compoundUpper', 7)], [240, 120]);
  // A drop's rest is judged on its parent's reps; a warm-up's never is.
  const heavy = { exerciseType: 'compoundLower' } as const;
  const sets = [set('w', { reps: 3, isWarmup: true }), set('p', { reps: 5 }), dropOf('p', 'd', { reps: 12 }), set('x')];
  assert.deepEqual([restWithinExercise(sets[2]!, of('e', ...sets), settings, heavy), restWithinExercise(sets[0]!, of('e', ...sets), settings, heavy)], [180, 90]);
});

test('across the workout: none after the last set, and a superset rests by its round', () => {
  const rest = (setId: string, workout: WorkoutExercise[], changes: Partial<WorkoutSettings> = {}, custom?: number) => {
    const exercise = workout.find(({ sets }) => sets.some((row) => row.id === setId))!;
    return restAfterCompleting(exercise.sets.find((row) => row.id === setId)!, exercise, workout, { ...REST, ...changes }, {}, custom);
  };
  const m = (id: string, logged: number, open: number, group: string | null = 'g') => exercise(id, { logged, open, group });
  assert.deepEqual([rest('a-2', [m('a', 1, 1, null), m('b', 1, 0, null)]), rest('a-2', [m('a', 1, 1, null), m('b', 1, 0, null)], {}, 60)], [null, null]);
  assert.equal(rest('a-2', [m('a', 1, 1, null), m('b', 0, 1, null)]), 200);
  const fresh = [m('a', 0, 2), m('b', 0, 2)];
  assert.deepEqual([null, 15, 0].map((supersetTransitionRestSeconds) => rest('a-1', fresh, { supersetTransitionRestSeconds })), [null, 15, null]);
  assert.equal(rest('a-1', fresh, {}, 40), 40);
  assert.equal(rest('b-1', [m('a', 1, 1), m('b', 0, 2)]), 100);
  const lastRound = [m('a', 2, 0), m('b', 1, 1), m('c', 0, 1, null)];
  assert.deepEqual([rest('b-2', lastRound), rest('b-2', lastRound, { restBetweenExercises: false })], [200, null]);
  assert.equal(rest('a-1', [m('a', 0, 2)]), 100, 'a lone member keeps its own rules');
  const warm = [{ ...m('a', 0, 1), sets: [set('w', { isWarmup: true }), set('a-1')] }, m('b', 0, 1)];
  assert.equal(rest('w', warm), 50);
  const pair = [{ ...m('a', 0, 1), sets: [set('l', { side: 'left' }), set('r', { side: 'right' })] }, m('b', 0, 1)];
  assert.equal(rest('l', pair), 25);
  const dropped = [{ ...m('a', 0, 2), sets: [set('a-1'), dropOf('a-1', 'd'), set('a-2')] }, m('b', 0, 2)];
  assert.deepEqual(['a-1', 'd'].map((id) => rest(id, dropped, { supersetTransitionRestSeconds: 30 })), [null, 30]);
});

test('what a set needs before it can be logged', () => {
  const problem = (mode: WorkoutExercise['trackingMode'], fields: Partial<WorkoutSet>, isAssisted?: boolean) => setProblem(workoutSet({ id: 's', ...fields }), mode, isAssisted);
  assert.deepEqual([problem('weightReps', { reps: 8, weightKg: 60 }), problem('weightReps', { weightKg: 60 }), problem('weightReps', { reps: 8, weightKg: -30 }), problem('weightReps', { reps: 8, weightKg: -30 }, true)], [null, 'noReps', 'negativeWeight', null]);
  assert.deepEqual([problem('repsOnly', { reps: 0 }), problem('repsOnly', { reps: 1 }), problem('timeOnly', {}), problem('timeOnly', { durationSec: 5 })], ['noReps', null, 'noTime', null]);
  assert.deepEqual([problem('distanceTime', { durationSec: 5 }), problem('distanceTime', { distanceMeters: 5 }), problem('distanceTime', { distanceMeters: 5, durationSec: 5 })], ['noDistance', 'noTime', null]);
  const piece = { parentSetId: 'p', kind: 'stretch' } as const;
  assert.deepEqual([problem('weightReps', piece), problem('weightReps', { ...piece, durationSec: 30 }), problem('weightReps', { parentSetId: 'p', kind: 'partials' })], ['noTime', null, 'noReps']);
});
