import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { loggedSets } from '@/features/workout/stats';
import { type Exercise, type SetTarget, type WorkoutExercise, type WorkoutSession, type WorkoutTemplate, type WorkoutTemplateExercise, workoutTemplate } from '@/models/training';

import { withoutLoneMembers } from './editor';

type NewId = () => string;

/**
 * A planned workout made from a logged one, often a friend's (`workoutTemplateFromSession`). An exercise the
 * library hasn't got is left out; undefined when none is left. Each set done asks for the reps it had.
 */
export function workoutFromSession(session: WorkoutSession, library: readonly Exercise[], { uid, name, now, newId }: { uid: string; name: string; now: Date; newId: NewId }): WorkoutTemplate | undefined {
  const exercises = [...session.exercises]
    .sort((a, b) => a.index - b.index)
    .flatMap((logged): WorkoutTemplateExercise[] => {
      const exercise = inLibrary(logged, library);
      if (!exercise) return [];
      const { planNotes: notes, restSeconds, linkUrl, substituteExerciseIds, supersetGroupId } = logged;
      return [{ id: newId(), exercise, setTargets: targetsOf(logged, newId), setRestTimers: false, setTargetsByMicrocycle: [], notes, restSeconds, linkUrl, substituteExerciseIds, supersetGroupId }];
    });
  if (exercises.length === 0) return undefined;
  return { workoutId: newId(), authorId: uid, name, dateCreated: now, dateModified: now, exercises: withoutLoneMembers(exercises) };
}

export const savingWorkout = (workout: WorkoutTemplate, uid: string): Change => ({ path: `${paths.workouts(uid)}/${workout.workoutId}`, stored: workoutTemplate.encode(workout) });

/** The same exercise, else one of the same name: a friend's own exercises have ids of their own. */
function inLibrary({ templateId, name }: WorkoutExercise, library: readonly Exercise[]) {
  const plain = (text: string) => text.trim().toLowerCase();
  return library.find(({ id }) => id === templateId) ?? library.find((one) => plain(one.name) === plain(name));
}

/** A drop or mini set belongs to the set before it, and a left and right pair are one set. */
function targetsOf(logged: WorkoutExercise, newId: NewId): SetTarget[] {
  const whole = loggedSets(logged).filter(({ parentSetId }) => !parentSetId);
  const counted = whole.filter(({ side }, index) => !(side === 'right' && whole[index - 1]?.side === 'left'));
  const target = (index: number, reps?: number): SetTarget => ({ id: newId(), setNumber: index + 1, setType: 'standard', ...(reps === undefined ? {} : { minReps: reps, maxReps: reps }) });
  return counted.length > 0 ? counted.map(({ reps }, index) => target(index, reps)) : [target(0)];
}
