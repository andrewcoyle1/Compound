import type { Exercise, WorkoutSession } from '@/models/training';

import { workoutFromSession } from './fromSession';

const library = [{ id: 'bench', name: 'Bench Press' }, { id: 'mine', name: 'Cable Row' }] as Exercise[];
const at = new Date(2026, 11, 26);
const set = (reps: number, more = {}) => ({ id: `${reps}`, index: 0, reps, isWarmup: false, completedAt: at, ...more });
const logged = (templateId: string, name: string, index: number, sets: object[], more = {}) => ({ id: name, templateId, name, index, trackingMode: 'weightReps', sets, substituteExerciseIds: [], ...more });
const context = () => {
  let next = 0;
  return { uid: 'me', name: 'Push', now: at, newId: () => `id-${next++}` };
};

it('plans what was done with the exercises the library has', () => {
  const session = {
    exercises: [
      logged('theirs', ' cable row', 1, [set(12, { side: 'left' }), set(11, { side: 'right' }), set(10)], { supersetGroupId: 'g' }),
      logged('bench', 'Bench', 0, [set(5, { isWarmup: true }), set(8), set(6, { parentSetId: '8' }), set(7, { completedAt: undefined })], { restSeconds: 90, planNotes: 'Pause' }),
      logged('odd', 'Something Else', 2, [set(8)], { supersetGroupId: 'g' }),
    ],
  } as unknown as WorkoutSession;
  const workout = workoutFromSession(session, library, context())!;
  expect(workout.exercises.map(({ exercise, setTargets }) => [exercise.id, setTargets.map(({ setNumber, minReps, maxReps }) => [setNumber, minReps, maxReps])])).toEqual([
    ['bench', [[1, 8, 8]]], ['mine', [[1, 12, 12], [2, 10, 10]]],
  ]);
  expect(workout.exercises[0]).toMatchObject({ restSeconds: 90, notes: 'Pause' });
  // Its partner was left out, and one exercise alone is no superset.
  expect(workout.exercises[1]!.supersetGroupId).toBeUndefined();
});

it('makes nothing of a workout with no known exercise, and one open set of one not logged', () => {
  expect(workoutFromSession({ exercises: [logged('odd', 'Something Else', 0, [set(8)])] } as unknown as WorkoutSession, library, context())).toBeUndefined();
  const [only] = workoutFromSession({ exercises: [logged('bench', 'Bench', 0, [])] } as unknown as WorkoutSession, library, context())!.exercises;
  expect(only!.setTargets).toEqual([{ id: 'id-1', setNumber: 1, setType: 'standard' }]);
});
