import type { Exercise, StravaImportedActivity, WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';
import { systemExercises } from '@/features/library/exercises';

import { exerciseType, systemTypes } from './exerciseType';
import { isFirstWorkout, notOnStrava, stravaTotals } from './rules';
import { describe as inWords, strengthFile, uploadedSets } from './upload';

const start = new Date('2023-11-14T22:13:20.400Z');
const set = (fields: Partial<WorkoutSet> = {}) => ({ id: 'a', reps: 8, weightKg: 100, isWarmup: false, completedAt: start, ...fields }) as WorkoutSet;
const exercise = (sets: WorkoutSet[], fields: Partial<WorkoutExercise> = {}) => ({ templateId: 'system-barbell-bench-press', name: 'Bench', sets, ...fields }) as WorkoutExercise;
const session = (exercises: WorkoutExercise[], fields: Partial<WorkoutSession> = {}) =>
  ({ id: 's', authorId: 'me', name: 'Push', dateCreated: start, endedAt: new Date(start.getTime() + 600_900), isRestDay: false, exercises, ...fields }) as WorkoutSession;
const own = (id: string, muscleGroups: Exercise['muscleGroups']) => ({ id, muscleGroups }) as Exercise;

test('every exercise that comes with the app has a type', () => expect(systemExercises().filter(({ id }) => !systemTypes[id])).toEqual([]));

test('an exercise the user made goes by its first primary muscle, and one without is left out', () => {
  expect(exerciseType('mine', [own('mine', { biceps: 'primary', triceps: 'secondary', chest: 'primary' })])).toBe('BENCH_PRESS_GENERIC');
  expect(exerciseType('mine', [own('mine', { triceps: 'secondary' })])).toBeUndefined();
  expect(exerciseType('deleted', [])).toBeUndefined();
});

describe('strengthFile', () => {
  it('is in Strava’s format', () => {
    const file = strengthFile(session([exercise([set()])], { pausedSeconds: 60 }), []);
    expect(JSON.parse(JSON.stringify(file))).toEqual({
      version: '1.0', start_time: '2023-11-14T22:13:20Z', utc_offset: expect.any(Number), elapsed_time: 600, active_time: 540, creator: { name: 'Compound' },
      sets: [{ exercise_type: 'BARBELL_BENCH_PRESS', repetitions: 8, weight: 100 }],
    });
  });
  it('sends the load without the machine’s own weight, and none for a bodyweight set', () => {
    const file = strengthFile(session([exercise([set({ weightKg: 60, machineBaseKg: 20 }), set({ weightKg: 0 }), set({ weightKg: undefined, reps: undefined, durationSec: 60 })])]), []);
    expect(file?.sets.map(({ weight, duration }) => [weight, duration])).toEqual([[40, undefined], [undefined, undefined], [undefined, 60]]);
  });
  it('is nothing for a workout under way, or with nothing done', () => {
    expect(strengthFile(session([exercise([set()])], { endedAt: undefined }), [])).toBeUndefined();
    expect(strengthFile(session([exercise([set({ completedAt: undefined })])]), [])).toBeUndefined();
  });
});

test('uploadedSets leaves out warm-ups, what wasn’t done and parts of a set, and counts two sides once', () => {
  const ids = (sets: Partial<WorkoutSet>[]) => uploadedSets(sets.map(set)).map(({ id }) => id);
  expect(ids([{ id: 'w', isWarmup: true }, { id: '1' }, { id: 'drop', parentSetId: '1' }, { id: 'skipped', completedAt: undefined }])).toEqual(['1']);
  expect(ids([{ id: 'l1', side: 'left' }, { id: 'r1', side: 'right' }, { id: 'l2', side: 'left' }, { id: 'r2', side: 'right' }])).toEqual(['l1', 'l2']);
  expect(ids([{ id: 'r1', side: 'right' }, { id: 'r2', side: 'right' }])).toEqual(['r1', 'r2']);
});

describe('the description', () => {
  const metric = { library: [], weightUnit: 'kilograms', distanceUnit: 'kilometers' } as const;
  it('has the notes, then a line for each exercise', () =>
    expect(inWords(session([exercise([set(), set({ reps: 7, weightKg: 97.5 })]), exercise([set({ completedAt: undefined })], { name: 'Skipped' }), exercise([set({ reps: 12, weightKg: undefined })], { name: 'Knee Raise' })], { notes: ' Felt strong ' }), metric)).toBe(
      'Felt strong\n\nBench: 100 kg × 8, 97.5 kg × 7\nKnee Raise: 12 reps',
    ));
  // As `strava_strength_file_test.dart` has them.
  it('describes every kind of set as the older apps do', () => {
    const none = { reps: undefined, weightKg: undefined };
    const mixed = session([
      exercise([
        set({ reps: 1, weightKg: undefined }), set({ reps: undefined, durationSec: 45 }), set({ ...none, durationSec: 3930 }), set({ ...none, distanceMeters: 1250 }), set({ ...none, weightKg: 0, distanceMeters: 0 }),
        set({ reps: undefined, weightKg: 1234.25 }), set({ reps: 3, weightKg: -20 }), set(none),
      ]),
    ]);
    expect(inWords(mixed, metric)).toBe('Bench: 1 rep, 100 kg × 0:45, 1:05:30, 1.2 km, 1,234.2 kg, 3 reps');
    expect(inWords(mixed, { ...metric, distanceUnit: 'miles' })).toContain('0.8 mi');
  });
  it('is in the user’s unit, or the one a set was lifted in', () =>
    expect(inWords(session([exercise([set(), set({ weightUnit: 'kilograms' })])]), { ...metric, weightUnit: 'pounds' })).toBe('Bench: 220.5 lb × 8, 100 kg × 8'));
  it('is nothing with nothing to say', () => expect(inWords(session([], { notes: ' ' }), metric)).toBeUndefined());
});

describe('rules', () => {
  const done = (id: string, day: number, fields: Partial<WorkoutSession> = {}) => session([exercise([set()])], { id, dateCreated: new Date(2026, 11, day), endedAt: new Date(2026, 11, day, 1), ...fields });
  it('finds what Strava doesn’t have, oldest first', () => {
    const sessions = [
      done('new', 5), done('old', 1), done('there', 2, { stravaActivityId: 1 }), done('waiting', 2), done('deleted', 2, { deletedAt: start }), done('rest', 2, { isRestDay: true }), done('theirs', 2, { authorId: 'you' }),
      done('empty', 2, { exercises: [] }),
    ];
    expect(notOnStrava(sessions, ['waiting'], [], 'me').map(({ id }) => id)).toEqual(['old', 'new']);
  });
  it('knows a first workout', () => {
    expect(isFirstWorkout(done('a', 1), [done('a', 1), done('rest', 1, { isRestDay: true })])).toBe(true);
    expect(isFirstWorkout(done('a', 1), [done('b', 1)])).toBe(false);
  });
  it('adds up the activities in a span', () => {
    const run = (id: string, startDate: Date): StravaImportedActivity => ({ id, name: id, sportType: 'Run', startDate, elapsedTime: 700, movingTime: 600, distance: 2000 });
    const runs = [run('a', new Date(2026, 0, 1)), run('b', new Date(2026, 5, 1)), run('c', new Date(2025, 11, 31)), run('d', new Date(2027, 0, 1))];
    expect(stravaTotals(runs, new Date(2026, 0, 1), new Date(2027, 0, 1))).toMatchObject({ count: 2, meters: 4000, seconds: 1200, latest: [{ id: 'b' }, { id: 'a' }] });
    expect(stravaTotals(runs, new Date(2020, 0, 1), new Date(2021, 0, 1))).toBeUndefined();
  });
});
