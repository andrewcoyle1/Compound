/** What the user has done on one exercise, a workout at a time (`exercise_detail_stats.dart`). */
import { estimated1RM } from '@maths';

import { isFinishedWorkout, loadKg, loggedSets, setCount, volumeKg } from '@/features/workout/stats';
import type { WorkoutSession } from '@/models/training';

export type Performance = {
  sessionId: string;
  date: Date;
  workoutName: string;
  sets: number;
  reps: number;
  volumeKg: number;
  /** The heaviest set of its own, and its reps; 0 when nothing was lifted. */
  heaviestKg: number;
  repsAtHeaviest: number;
  /** The best estimate of its sets; 0 when none has one. */
  oneRepMaxKg: number;
};

/** Newest first. */
export function performances(sessions: readonly WorkoutSession[], exerciseId: string): Performance[] {
  return sessions
    .filter(isFinishedWorkout)
    .flatMap((session) => {
      const sets = session.exercises.filter(({ templateId }) => templateId === exerciseId).flatMap(loggedSets);
      if (sets.length === 0) return [];
      // A drop is lighter by design, and a set saved with no reps was not lifted.
      const lifts = sets.flatMap((set) => {
        const kg = loadKg(set) ?? 0;
        return set.parentSetId || !set.reps || kg <= 0 ? [] : { kg, reps: set.reps, oneRepMaxKg: estimated1RM(kg, set.reps, set.rpe) ?? 0 };
      });
      const heaviest = [...lifts].sort((a, b) => b.kg - a.kg || b.reps - a.reps)[0];
      return {
        sessionId: session.id,
        date: session.endedAt!,
        workoutName: session.name,
        sets: setCount(sets),
        reps: sets.reduce((sum, { reps = 0 }) => sum + reps, 0),
        volumeKg: sets.reduce((sum, set) => sum + volumeKg(set), 0),
        heaviestKg: heaviest?.kg ?? 0,
        repsAtHeaviest: heaviest?.reps ?? 0,
        oneRepMaxKg: Math.max(0, ...lifts.map(({ oneRepMaxKg }) => oneRepMaxKg)),
      };
    })
    .sort((a, b) => b.date.getTime() - a.date.getTime());
}

/** The one with the heaviest set, more reps winning a tie and then the first to do it. */
export const heaviest = (all: readonly Performance[]): Performance | undefined =>
  [...all]
    .filter(({ heaviestKg }) => heaviestKg > 0)
    .sort((a, b) => b.heaviestKg - a.heaviestKg || b.repsAtHeaviest - a.repsAtHeaviest || a.date.getTime() - b.date.getTime())[0];

/** The ones whose estimated one-rep max beat every one before, newest first. `all` is newest first. */
export const oneRepMaxRecords = (all: readonly Performance[]): Performance[] =>
  all.filter(({ oneRepMaxKg }, index) => oneRepMaxKg > Math.max(0, ...all.slice(index + 1).map((earlier) => earlier.oneRepMaxKg)));
