import { type Action, type Exercise, type Workout, correctionTarget, findSet, primarySlot, progress, reduce, startWorkout, workingSetNumber } from './model';
import { correctionTitle, duration, figures, slotTitle } from './text';

const exercise = (id: string): Exercise => ({
  id,
  name: id,
  image: 0,
  restSeconds: 120,
  progressionNote: 'Up today',
  sets: [
    { id: `${id}-1`, isWarmup: true, weightKg: 30, reps: 10 },
    { id: `${id}-2`, isWarmup: false, weightKg: 60, reps: 8, last: { weightKg: 57.5, reps: 10, rir: 1 } },
    { id: `${id}-3`, isWarmup: false, weightKg: 60, reps: 8 },
  ],
});

const fresh = () => startWorkout({ name: 'Pull', exercises: [exercise('row'), exercise('curl')] }, 0);
const run = (workout: Workout, ...actions: Action[]) => actions.reduce(reduce, workout);
const set = (workout: Workout, id: string) => findSet(workout, id)?.set;
const log = (setId: string, now = 1000): Action => ({ type: 'log', setId, now });
const type = (keys: string): Action[] => [...keys].map((key) => ({ type: 'key', key }));

describe('the one button', () => {
  it('logs the first open set, warm-ups first', () => {
    expect(primarySlot(fresh())).toEqual({ kind: 'log', setId: 'row-1' });
    expect(slotTitle(fresh(), primarySlot(fresh()))).toBe('Log warm-up · 30 kg × 10');
  });

  it('skips the rest while one runs, then names the next working set', () => {
    const resting = run(fresh(), log('row-1'));
    expect(primarySlot(resting)).toEqual({ kind: 'skipRest', endsAt: 61_000 });
    const over = run(resting, { type: 'restEnded', now: 61_000 });
    expect(slotTitle(over, primarySlot(over))).toBe('Log set 1 · 60 kg × 8');
  });

  it('moves to the next unfinished exercise, back to a skipped one, then finishes', () => {
    const done = (id: string) => [log(`${id}-1`), log(`${id}-2`), log(`${id}-3`), { type: 'skipRest' } as const];
    const first = run(fresh(), ...done('row'));
    expect(slotTitle(first, primarySlot(first))).toBe('Next: curl');
    const second = run(fresh(), { type: 'selectExercise', exerciseId: 'curl' }, ...done('curl'));
    expect(primarySlot(second)).toEqual({ kind: 'next', exerciseId: 'row' });
    expect(primarySlot(run(first, { type: 'selectExercise', exerciseId: 'curl' }, ...done('curl')))).toEqual({ kind: 'finish' });
  });
});

describe('logging', () => {
  it('starts the rest the set calls for: the exercise’s, or a minute after a warm-up', () => {
    expect(run(fresh(), log('row-1')).rest?.endsAt).toBe(61_000);
    expect(run(fresh(), log('row-2')).rest?.endsAt).toBe(121_000);
  });

  it('refuses a set without reps, and one already logged', () => {
    const empty = run(fresh(), { type: 'openKeypad', setId: 'row-1', field: 'reps' }, { type: 'backspace' });
    expect(run(empty, log('row-1'))).toBe(empty);
    const logged = run(fresh(), log('row-1'));
    expect(run(logged, log('row-1', 5000))).toBe(logged);
  });

  it('undoes the log and the rest it started', () => {
    const undone = run(fresh(), log('row-2'), { type: 'unlog', setId: 'row-2' });
    expect(undone.rest).toBeUndefined();
    expect(set(undone, 'row-2')?.completedAt).toBeUndefined();
  });

  it('offers the last set for correction only while its rest runs', () => {
    const resting = run(fresh(), log('row-2'), { type: 'correctReps', setId: 'row-2', delta: 1 });
    const target = correctionTarget(resting);
    expect(target && correctionTitle(target.exercise, target.set)).toBe('row · Set 1 · 60 kg × 9');
    expect(correctionTarget(run(resting, { type: 'skipRest' }))).toBeUndefined();
  });

  it('never corrects below one rep, and a second tap clears the reps in reserve', () => {
    expect(set(run(fresh(), { type: 'correctReps', setId: 'row-2', delta: -20 }), 'row-2')?.reps).toBe(1);
    const rir: Action = { type: 'toggleRir', setId: 'row-2', rir: 2 };
    expect(set(run(fresh(), rir), 'row-2')?.rir).toBe(2);
    expect(set(run(fresh(), rir, rir), 'row-2')?.rir).toBeUndefined();
  });

  it('extends a running rest, and ends it only once its time is up', () => {
    const resting = run(fresh(), log('row-1'), { type: 'addRest', seconds: 15 });
    expect(resting.rest?.endsAt).toBe(76_000);
    expect(run(resting, { type: 'restEnded', now: 61_000 })).toBe(resting);
  });
});

describe('the keypad', () => {
  const open = (field: 'weight' | 'reps', setId = 'row-2') => run(fresh(), { type: 'openKeypad', setId, field });

  it('replaces the number on the first key, then appends', () => {
    expect(set(run(open('weight'), ...type('62.5')), 'row-2')?.weightKg).toBe(62.5);
  });

  it('refuses a second point, a third decimal and a fourth digit of reps', () => {
    expect(run(open('weight'), ...type('1..255')).keypad?.text).toBe('1.25');
    expect(run(open('reps'), ...type('1234')).keypad?.text).toBe('123');
  });

  it('steps to the next multiple of 2.5 either way, and not below zero', () => {
    const at61 = run(open('weight'), ...type('61'));
    expect(run(at61, { type: 'step', direction: 1 }).keypad?.text).toBe('62.5');
    expect(run(at61, { type: 'step', direction: -1 }).keypad?.text).toBe('60');
    expect(run(open('weight'), ...type('0'), { type: 'step', direction: -1 }).keypad?.text).toBe('0');
  });

  it('goes from weight to reps, and closes when the set is logged', () => {
    const reps = run(open('weight'), { type: 'nextField' });
    expect(reps.keypad).toMatchObject({ field: 'reps', text: '8' });
    expect(run(reps, log('row-2')).keypad).toBeUndefined();
  });

  it('keeps a logged set’s reps while the field is empty', () => {
    const cleared = run(fresh(), log('row-2'), { type: 'openKeypad', setId: 'row-2', field: 'reps' }, { type: 'backspace' });
    expect(cleared.keypad?.text).toBe('');
    expect(set(cleared, 'row-2')?.reps).toBe(8);
  });
});

describe('the sets', () => {
  it('numbers and counts working sets without the warm-ups', () => {
    expect(workingSetNumber(exercise('row'), 'row-3')).toBe(2);
    const row = run(fresh(), log('row-1'), log('row-2')).exercises[0];
    expect(row && progress(row)).toEqual({ done: 1, total: 2, fraction: 0.5 });
  });

  it('adds a set like the last one, under an id no set has', () => {
    const added = run(fresh(), { type: 'deleteSet', setId: 'row-2' }, { type: 'addSet' });
    expect(added.exercises[0]?.sets.map((item) => item.id)).toEqual(['row-1', 'row-3', 'row-4']);
    expect(set(added, 'row-4')).toMatchObject({ weightKg: 60, reps: 8, isWarmup: false });
  });

  it('fills an open set from last time, and leaves a logged one', () => {
    const fill: Action = { type: 'fillFromLast', setId: 'row-2' };
    expect(set(run(fresh(), fill), 'row-2')).toMatchObject({ weightKg: 57.5, reps: 10 });
    expect(set(run(fresh(), log('row-2'), fill), 'row-2')).toMatchObject({ weightKg: 60, reps: 8 });
  });
});

it('writes figures and times', () => {
  expect(figures({ reps: 1 })).toBe('1 rep');
  expect(figures({ weightKg: 1002.5, reps: 3 })).toBe('1,002.5 kg × 3');
  expect(duration(150)).toBe('2:30');
});
