import { samplePlank, sampleWorkout } from '@/sample/workout';
import type { WorkoutSettings } from '@/models/training';

import { fieldsOf } from './keypad';
import {
  type Action, type Tracker, canDoLater, correctionTarget, currentExercise, finished, insightsFor, problemWith, progress, reduce, restPlace, setsLeft, slotAt, stillTraining,
} from './model';

const start = new Date(2026, 11, 26, 18);
const second = 1000;

/** Today's pull day, with a clock that moves as it is told to. */
function workout(settings: Partial<WorkoutSettings> = {}) {
  const { tracker, surroundings, planning, at } = sampleWorkout(start, settings);
  const later = (seconds: number) => ({ ...at, now: new Date(start.getTime() + seconds * second) });
  return {
    fresh: tracker, surroundings, planning, later,
    run: (from: Tracker, seconds: number, ...actions: Action[]) => actions.reduce((next, action) => reduce(next, action, surroundings, later(seconds)), from),
  };
}
const sets = (tracker: Tracker, exercise = 0) => tracker.session.exercises[exercise]!.sets;
const figures = (tracker: Tracker, exercise = 0) => sets(tracker, exercise).map(({ weightKg, reps }) => `${weightKg ?? ''}×${reps ?? ''}`);
const id = (tracker: Tracker, set: number, exercise = 0) => sets(tracker, exercise)[set]!.id;
const log = (tracker: Tracker, set: number, exercise = 0): Action => ({ type: 'log', setId: id(tracker, set, exercise) });
const logAll = (tracker: Tracker, exercise = 0): Action[] => sets(tracker, exercise).map(({ id: setId }) => ({ type: 'log', setId }));
const type = (keys: string): Action[] => [...keys].map((key) => ({ type: 'key', key }));
const at = (seconds: number) => start.getTime() + seconds * second;

describe('a workout from its plan', () => {
  it('opens on the first exercise, filled in from last time and warmed up', () => {
    const { fresh } = workout();
    expect(currentExercise(fresh)?.name).toBe('T-Bar Row');
    expect(figures(fresh)).toEqual(['36×5', '60×11', '60×11', '60×11']);
    expect(fresh.session).toMatchObject({ name: 'Pull Day A', workoutTemplateId: 'sample-pull', mesocycleId: 'sample-mesocycle' });
  });

  it('has no warm-ups when the user turned them off', () => {
    const { fresh } = workout({ addSmartWarmUps: false });
    expect(sets(fresh).map(({ isWarmup, index }) => [isWarmup, index])).toEqual([[false, 1], [false, 2], [false, 3]]);
  });
});

describe('a timed set’s stopwatch', () => {
  const plank = () => {
    const { fresh, surroundings, run } = workout();
    const added = run(fresh, 0, { type: 'addExercises', exercises: [samplePlank(surroundings.library)] });
    const index = added.session.exercises.length - 1;
    return { added, run, surroundings, index, setId: id(added, 0, index), held: (tracker: Tracker) => sets(tracker, index)[0]! };
  };
  const toggle = (setId: string, seconds: number, targetSeconds?: number): Action => ({ type: 'toggleHold', setId, at: at(seconds), targetSeconds });

  it('writes the seconds held without logging the set, and nothing for a double tap', () => {
    const { added, run, setId, held } = plank();
    const holding = run(added, 0, toggle(setId, 0, 45));
    expect(holding.hold).toEqual({ setId, startedAt: at(0), targetSeconds: 45 });
    const stopped = run(holding, 41, toggle(setId, 41.4));
    expect(stopped.hold).toBeUndefined();
    expect(held(stopped)).toMatchObject({ durationSec: 41, completedAt: undefined });
    expect(held(run(holding, 0, toggle(setId, 0.3))).durationSec).toBe(held(added).durationSec);
  });

  it('is stopped by logging the set, whose time is then what was held', () => {
    const { added, run, surroundings, setId, held } = plank();
    const holding = run(added, 0, toggle(setId, 0));
    expect(problemWith(holding, setId, surroundings)).toBeUndefined();
    const logged = run(holding, 30, { type: 'log', setId });
    expect(held(logged)).toMatchObject({ durationSec: 30, completedAt: new Date(at(30)) });
    expect(logged.hold).toBeUndefined();
    expect(held(run(logged, 31, { type: 'undo' }))).toMatchObject({ durationSec: 30, completedAt: undefined });
  });

  it('keeps the time of one still running when another is started', () => {
    const { added, run, index, held } = plank();
    const more = run(added, 0, { type: 'addSet', exerciseIds: [added.session.exercises[index]!.id] });
    const next = run(more, 0, toggle(id(more, 0, index), 0), toggle(id(more, 1, index), 20));
    expect(held(next).durationSec).toBe(20);
    expect(next.hold?.setId).toBe(id(more, 1, index));
  });
});

describe('logging', () => {
  it('stamps the set and rests as long as the plan asks', () => {
    const { fresh, run } = workout();
    const logged = run(fresh, 60, log(fresh, 0), log(fresh, 1));
    expect(sets(logged)[1]).toMatchObject({ completedAt: new Date(at(60)), weightUnit: 'kilograms' });
    expect(logged.restEndsAt).toBe(at(60 + 150));
    expect(slotAt(logged, at(61))).toEqual({ type: 'skipRest' });
    expect(slotAt(logged, at(211))).toMatchObject({ type: 'log', setId: id(fresh, 2) });
  });

  it('has the set just logged to correct while its rest runs, but not a warm-up', () => {
    const { fresh, run } = workout();
    const warm = run(fresh, 0, log(fresh, 0));
    expect(correctionTarget(warm, at(1))).toBeUndefined();
    const logged = run(warm, 60, log(fresh, 1));
    expect(correctionTarget(logged, at(61))?.set.id).toBe(id(fresh, 1));
    expect(correctionTarget(logged, at(300))).toBeUndefined();
  });

  it('refuses a set without reps', () => {
    const { fresh, run, surroundings } = workout();
    const empty = run(fresh, 0, { type: 'openKeypad', setId: id(fresh, 1), field: 'reps' }, { type: 'backspace' });
    expect(problemWith(empty, id(fresh, 1), surroundings)).toBe('noReps');
    expect(run(empty, 1, log(fresh, 1))).toBe(empty);
  });

  it('calls the rest off when the set it followed is un-logged or deleted', () => {
    const { fresh, run } = workout();
    const logged = run(fresh, 0, log(fresh, 1));
    expect(run(logged, 5, { type: 'unlog', setId: id(fresh, 1) })).toMatchObject({ restEndsAt: undefined, restStartedAt: undefined });
    expect(run(logged, 5, { type: 'deleteSet', setId: id(fresh, 1) }).restEndsAt).toBeUndefined();
    expect(run(logged, 5, { type: 'deleteSet', setId: id(fresh, 3) }).restEndsAt).toBe(logged.restEndsAt);
  });

  it('starts no rest when the timers are off', () => {
    const { fresh, run } = workout({ useRestTimers: false });
    expect(run(fresh, 0, log(fresh, 1)).restEndsAt).toBeUndefined();
  });

  it('goes on to the next exercise once the rest after the last set ends', () => {
    const { fresh, run } = workout();
    const done = run(fresh, 0, ...logAll(fresh));
    expect(currentExercise(done)?.name).toBe('T-Bar Row');
    expect(currentExercise(run(done, 200, { type: 'restEnded' }))?.name).toBe('Wide Grip Cable Lat Pulldown');
    expect(currentExercise(run(done, 5, { type: 'skipRest' }))?.name).toBe('Wide Grip Cable Lat Pulldown');
  });

  it('offers to finish once nothing is left', () => {
    const { fresh, run } = workout();
    const done = run(fresh, 0, ...fresh.session.exercises.flatMap((_, exercise) => logAll(fresh, exercise)));
    expect(slotAt(done, at(1))).toEqual({ type: 'finish' });
    expect(progress(done.session.exercises)).toEqual({ done: 14, total: 14 });
  });
});

describe('the rest', () => {
  it('takes 15 seconds more, and keeps its row once it has run out', () => {
    const { fresh, run } = workout();
    const logged = run(run(fresh, -60, log(fresh, 0)), 0, log(fresh, 1));
    const longer = run(logged, 10, { type: 'addRest' });
    expect(longer.restEndsAt).toBe(at(165));
    const over = run(longer, 165, { type: 'restEnded' });
    expect(over).toMatchObject({ restEndsAt: undefined, restStartedAt: at(0) });
    expect(restPlace(over, over.session.exercises[0]!)).toEqual({ belowSetId: id(fresh, 1) });
    expect(run(longer, 100, { type: 'restEnded' })).toBe(longer);
  });

  it('is as long as the user set on the row', () => {
    const { fresh, run } = workout();
    expect(run(fresh, 0, { type: 'customRest', setId: id(fresh, 1), seconds: 45 }, log(fresh, 1)).restEndsAt).toBe(at(45));
  });
});

describe('typing', () => {
  it('replaces the value with the first key, and carries it onto the sets that held the same once done', () => {
    const { fresh, run } = workout();
    const typed = run(fresh, 0, { type: 'openKeypad', setId: id(fresh, 1), field: 'weight' }, ...type('62.5'));
    expect(figures(typed)).toEqual(['36×5', '62.5×11', '60×11', '60×11']);
    expect(figures(run(typed, 1, { type: 'closeKeypad' }))).toEqual(['36×5', '62.5×11', '62.5×11', '62.5×11']);
  });

  it('leaves the other sets alone when Propagate Changes is off', () => {
    const { fresh, run } = workout({ propagateChanges: false });
    expect(figures(run(fresh, 0, { type: 'openKeypad', setId: id(fresh, 1), field: 'weight' }, ...type('65'), { type: 'closeKeypad' }))).toEqual(['36×5', '65×11', '60×11', '60×11']);
  });

  it('steps the weight, and goes from weight to reps', () => {
    const { fresh, run } = workout();
    const opened = run(fresh, 0, { type: 'openKeypad', setId: id(fresh, 1), field: 'weight' }, { type: 'step', direction: 1 });
    expect(opened.keypad).toMatchObject({ field: 'weight', text: '62.5' });
    expect(run(opened, 0, { type: 'nextField', setId: id(fresh, 1) }).keypad).toMatchObject({ field: 'reps', text: '11' });
  });

  it('keeps the reps of a logged set when they are cleared', () => {
    const { fresh, run } = workout();
    const cleared = run(fresh, 0, log(fresh, 1), { type: 'openKeypad', setId: id(fresh, 1), field: 'reps' }, { type: 'backspace' });
    expect(sets(cleared)[1]?.reps).toBe(11);
  });

  it('has the fields each kind of exercise is logged with', () => {
    const { fresh } = workout();
    expect((['weightReps', 'repsOnly', 'timeOnly', 'distanceTime'] as const).map((mode) => fieldsOf(sets(fresh)[1]!, mode))).toEqual([
      ['weight', 'reps'], ['reps'], ['duration'], ['distance', 'duration'],
    ]);
  });
});

describe('correcting', () => {
  it('never takes reps below one, and takes a run of taps back at once', () => {
    const { fresh, run } = workout();
    const logged = run(fresh, 0, log(fresh, 1));
    const tap: Action = { type: 'correctReps', setId: id(fresh, 1), delta: -4 };
    const corrected = run(logged, 1, tap, tap, tap, tap);
    expect(sets(corrected)[1]?.reps).toBe(1);
    expect(sets(run(corrected, 2, { type: 'undo' }))[1]).toMatchObject({ reps: 11, completedAt: new Date(at(0)) });
  });

  it('keeps reps in reserve as RPE, and clears the one already chosen', () => {
    const { fresh, run } = workout();
    const rir: Action = { type: 'toggleRir', setId: id(fresh, 1), rir: 1 };
    const chosen = run(fresh, 0, log(fresh, 1), rir);
    expect(sets(chosen)[1]?.rpe).toBe(9);
    expect(sets(run(chosen, 1, rir))[1]?.rpe).toBeUndefined();
  });

  it('puts a deleted set back', () => {
    const { fresh, run } = workout();
    const deleted = run(fresh, 0, { type: 'deleteSet', setId: id(fresh, 2) });
    expect(sets(deleted)).toHaveLength(3);
    expect(sets(run(deleted, 1, { type: 'undo' }))).toEqual(sets(fresh));
  });
});

describe('progression as the workout goes', () => {
  it('lightens the sets still to come after a set well short, unless they were changed', () => {
    const { fresh, run } = workout({ smartProgressionApplyInSession: true, propagateChanges: false });
    const short = run(fresh, 0, { type: 'openKeypad', setId: id(fresh, 3), field: 'weight' }, ...type('50'), { type: 'closeKeypad' });
    const logged = run(short, 1, { type: 'openKeypad', setId: id(fresh, 1), field: 'reps' }, ...type('5'), log(fresh, 1));
    expect(figures(logged)).toEqual(['36×5', '60×5', '57×8', '50×11']);
  });

  it('knows last time and what is suggested', () => {
    const { fresh, planning, surroundings } = workout();
    const { last, suggestions } = insightsFor(fresh.session, planning.sessions, surroundings);
    expect(last['system-t-bar-row#0']?.sets.filter(({ isWarmup }) => !isWarmup).map(({ reps }) => reps)).toEqual([10, 10, 10]);
    expect(suggestions['system-t-bar-row#0']?.rationale).toBe('addReps');
  });
});

describe('kinds of set', () => {
  it('gives a drop set its first drop, 20% lighter, and deletes them together', () => {
    const { fresh, run } = workout();
    const dropped = run(fresh, 0, { type: 'setType', setId: id(fresh, 1), choice: 'drop' });
    expect(sets(dropped)[2]).toMatchObject({ kind: 'drop', parentSetId: id(fresh, 1), weightKg: 47.5 });
    expect(sets(run(dropped, 1, { type: 'deleteSet', setId: id(fresh, 1) }))).toHaveLength(3);
  });

  it('adds a set like the last one', () => {
    const { fresh, run } = workout();
    const more = run(fresh, 0, { type: 'addSet', exerciseIds: [fresh.session.exercises[0]!.id] });
    expect(sets(more).at(-1)).toMatchObject({ index: 5, weightKg: 60, reps: 11, completedAt: undefined });
  });
});

describe('the exercises', () => {
  it('puts one off to the end and opens the next', () => {
    const { fresh, run } = workout();
    const [first] = fresh.session.exercises;
    expect(canDoLater(fresh, first!)).toBe(true);
    const later = run(fresh, 0, { type: 'doLater', exerciseId: first!.id });
    expect(later.session.exercises.at(-1)).toMatchObject({ id: first!.id, index: 5 });
    expect(currentExercise(later)?.name).toBe('Wide Grip Cable Lat Pulldown');
  });

  it('opens the next when the open one is deleted', () => {
    const { fresh, run } = workout();
    const less = run(fresh, 0, { type: 'deleteExercise', exerciseId: fresh.session.exercises[0]!.id });
    expect(less.session.exercises.map(({ index }) => index)).toEqual([1, 2, 3, 4]);
    expect(currentExercise(less)?.name).toBe('Wide Grip Cable Lat Pulldown');
  });

  it('keeps what was logged when one is swapped, and goes on with the rest', () => {
    const { fresh, run, surroundings } = workout();
    const replacement = surroundings.library.get('system-seated-row')!;
    const swapped = run(fresh, 0, log(fresh, 0), log(fresh, 1), { type: 'swap', exerciseId: fresh.session.exercises[0]!.id, replacement });
    const [old, fresh2] = swapped.session.exercises;
    expect(old?.sets).toHaveLength(2);
    expect(fresh2).toMatchObject({ name: 'Seated Row', index: 2 });
    expect(fresh2?.sets).toHaveLength(2);
    expect(currentExercise(swapped)?.id).toBe(fresh2?.id);
  });

  it('adds one with a set, and puts open weights on the pound when the unit changes', () => {
    const { fresh, run, surroundings } = workout();
    const added = run(fresh, 0, { type: 'addExercises', exercises: [surroundings.library.get('system-barbell-squat')!] });
    expect(added.session.exercises.at(-1)).toMatchObject({ name: 'Barbell Squat', index: 6, sets: [{ index: 1 }] });
    const pounds = run(fresh, 0, { type: 'weightUnit', exerciseId: fresh.session.exercises[0]!.id, unit: 'pounds', converts: true });
    expect(sets(pounds)[1]!.weightKg! * 2.20462).toBeCloseTo(132, 5);
  });
});

describe('finishing', () => {
  it('keeps only what was logged, and leaves paused time out of the clock', () => {
    const { fresh, run, later, surroundings } = workout();
    const paused = run(run(run(fresh, 0, log(fresh, 0), log(fresh, 1)), 100, { type: 'togglePause' }), 400, { type: 'togglePause' });
    const session = finished(paused, surroundings, later(1000));
    expect(session).toMatchObject({ endedAt: new Date(at(1000)), pausedSeconds: 300 });
    expect(session.exercises.map((exercise) => exercise.sets.length)).toEqual([2, 0, 0, 0, 0]);
  });

  it('asks after an hour with nothing logged, once', () => {
    const { fresh, run } = workout();
    const logged = run(fresh, 0, log(fresh, 1));
    expect(stillTraining(fresh, at(9999))).toBeUndefined();
    expect(stillTraining(logged, at(3500))).toBeUndefined();
    expect(stillTraining(logged, at(3601))).toEqual(new Date(at(0)));
    expect(stillTraining(run(logged, 3601, { type: 'seen' }), at(3700))).toBeUndefined();
  });

});

describe('the order of the exercises', () => {
  const order = (tracker: Tracker) => tracker.session.exercises.map(({ name, index }) => `${index} ${name}`);
  const names = workout().fresh.session.exercises.map(({ name }) => name);
  const numbered = (...from: number[]) => from.map((position, i) => `${i + 1} ${names[position]}`);

  it('has one put straight after the exercise that is open', () => {
    const { fresh, run } = workout();
    const next = run(fresh, 0, { type: 'doNext', exerciseId: fresh.session.exercises[3]!.id });
    expect(order(next)).toEqual(numbered(0, 3, 1, 2, 4));
    expect(currentExercise(next)?.name).toBe(names[0]);
    expect(run(fresh, 0, { type: 'doNext', exerciseId: fresh.session.exercises[0]!.id })).toBe(fresh);
  });

  it('moves a superset as one, and leaves the open exercise open', () => {
    const { fresh, run } = workout();
    const [first, second] = fresh.session.exercises;
    const paired = run(fresh, 0, { type: 'pair', exerciseId: second!.id, partnerId: first!.id });
    const moved = run(paired, 0, { type: 'moveBlock', blockId: first!.id, index: 1 });
    expect(order(moved)).toEqual(numbered(2, 0, 1, 3, 4));
    expect(currentExercise(moved)?.name).toBe(names[0]);
    expect(run(paired, 0, { type: 'moveBlock', blockId: first!.id, index: 0 })).toBe(paired);
  });
});

it('counts the working sets still to log, which finishing would leave out', () => {
  const { fresh, run } = workout();
  const { total } = progress(fresh.session.exercises);
  expect(setsLeft(fresh)).toBe(total);
  // The first exercise's warm-up isn't one of them.
  expect(setsLeft(run(fresh, 60, log(fresh, 0)))).toBe(total);
  expect(setsLeft(run(fresh, 60, ...logAll(fresh)))).toBe(total - 3);
  const all = fresh.session.exercises.flatMap((_, index) => logAll(fresh, index));
  expect(setsLeft(run(fresh, 60, ...all))).toBe(0);
});
