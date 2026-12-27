/** Making someone else's workouts the user's own (`copySharedItem`, `buildProgramFromMesocycles`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { type Exercise, type WorkoutTemplate, exercise as exerciseModel } from '@/models/training';

type Made = { uid: string; now: Date; newId: () => string };

/**
 * Copies of days with new ids throughout, and of the exercises in them that are neither the app's nor in the user's
 * `library`. Everything that names one of those points at its copy; without that a day would hold exercises the user doesn't have.
 */
export function copiedDays(days: readonly WorkoutTemplate[], library: readonly Exercise[], { uid, now, newId }: Made): { days: WorkoutTemplate[]; exercises: Exercise[] } {
  const own = { authorId: uid, dateCreated: now, dateModified: now };
  const known = new Set(library.map(({ id }) => id));
  const copies = new Map<string, Exercise>();
  days.forEach(({ exercises }) =>
    exercises.forEach(({ exercise }) => {
      if (!exercise.isSystemExercise && !known.has(exercise.id) && !copies.has(exercise.id)) copies.set(exercise.id, { ...exercise, ...own, id: newId() });
    }),
  );
  return {
    exercises: [...copies.values()],
    days: days.map((day) => ({
      ...day, ...own, workoutId: newId(),
      // Their gym means nothing here.
      gymProfileId: undefined,
      exercises: day.exercises.map((planned) => ({
        ...planned, id: newId(), exercise: copies.get(planned.exercise.id) ?? planned.exercise,
        substituteExerciseIds: planned.substituteExerciseIds.map((id) => copies.get(id)?.id ?? id),
      })),
    })),
  };
}

export const savingExercise = (exercise: Exercise): Change => ({ path: `${paths.exercises}/${exercise.id}`, stored: exerciseModel.encode(exercise) });
