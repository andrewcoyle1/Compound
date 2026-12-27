import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';

import { exerciseSets, exerciseSummary, finishedWorkouts, setLabel, setValue, weeklyWorkoutNumber, weeklyWorkoutText } from './describe';

const at = (day: number) => new Date(2026, 11, day, 9);
const set = (fields: Partial<WorkoutSet>): WorkoutSet => ({ id: 's', authorId: 'me', index: 0, isWarmup: false, dateCreated: at(1), completedAt: at(1), ...fields });
const exercise = (sets: WorkoutSet[], trackingMode: WorkoutExercise['trackingMode'] = 'weightReps') =>
  ({ id: 'e', authorId: 'me', templateId: 't', name: 'Row', trackingMode, index: 0, sets, setTargets: [], equipmentVariations: [], substituteExerciseIds: [] }) as WorkoutExercise;
const session = (id: string, day: number, fields: Partial<WorkoutSession> = {}) =>
  ({ id, authorId: 'me', name: 'Pull', dateCreated: at(day), dateModified: at(day), endedAt: at(day), exercises: [], isRestDay: false, likedByUserIds: [], ...fields }) as WorkoutSession;

it('lists finished workouts newest first, without rest days, deleted ones or the one under way', () => {
  const all = [session('a', 1), session('b', 3), session('rest', 2, { isRestDay: true }), session('deleted', 2, { deletedAt: at(2) }), session('running', 4, { endedAt: undefined })];
  expect(finishedWorkouts(all).map(({ id }) => id)).toEqual(['b', 'a']);
});

it('counts a workout within its week', () => {
  const all = [session('sunday', 20), session('a', 21), session('b', 23), session('c', 25)];
  expect(all.map((one) => weeklyWorkoutNumber(one, all, 1))).toEqual([1, 1, 2, 3]);
  expect([1, 2, 3, 4, 11, 21].map(weeklyWorkoutText)).toEqual([
    undefined, '2nd workout of the week', '3rd workout of the week', '4th workout of the week', '11th workout of the week', '21st workout of the week',
  ]);
});

it('describes an exercise by its first set, and leaves out a volume of nothing', () => {
  const lifted = exercise([set({ weightKg: 40, reps: 10, isWarmup: true }), set({ weightKg: 80, reps: 8 }), set({ weightKg: 80, reps: 7 })]);
  expect(exerciseSets(lifted, session('a', 1))).toBe('2 × 8 @ 80 kg');
  expect(exerciseSummary(lifted)).toBe('2 sets · 1,200 kg volume');
  const held = exercise([set({ durationSec: 45 })], 'timeOnly');
  expect(exerciseSets(held, session('a', 1))).toBe('1 × 0:45');
  expect(exerciseSummary(held)).toBe('1 set');
});

it('says what a set was in its exercise’s terms', () => {
  const say = (fields: Partial<WorkoutSet>, mode?: WorkoutExercise['trackingMode']) => setValue(set(fields), exercise([], mode), 'kilometers');
  expect(say({ weightKg: 80, reps: 8 })).toBe('80 kg × 8 reps');
  expect(say({ weightKg: 0, reps: 12 })).toBe('12 reps');
  expect(say({ distanceMeters: 2000, durationSec: 465 }, 'distanceTime')).toBe('2 km in 7:45');
  expect(say({ distanceMeters: 2000 }, 'distanceTime')).toBe('2 km');
  expect(say({}, 'timeOnly')).toBeUndefined();
});

it('numbers sets so that a left and right share one', () => {
  const sets = [
    set({ id: 'w', isWarmup: true }), set({ id: '1l', side: 'left' }), set({ id: '1r', side: 'right' }), set({ id: '2l', side: 'left' }), set({ id: 'drop', parentSetId: '2l' }),
  ];
  expect(sets.map((one) => setLabel(one, exercise(sets)))).toEqual([undefined, 'Set 1L', 'Set 1R', 'Set 2L', undefined]);
});
