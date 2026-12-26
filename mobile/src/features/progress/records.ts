/** The week's training against its plan, and the latest records (`progress_carousel.dart`). */
import { setEstimated1RM } from '@maths';

import { loggedSets, setCount, volumeKg } from '@/features/workout/stats';
import type { Exercise, Mesocycle, WorkoutSession } from '@/models/training';

import { mathsSession } from '../today/weeklyReview';

export type Tally = { muscles: number; sets: number; exercises: number };

type Work = { templateId: string; sets: number; muscles: readonly string[] };
const tally = (work: readonly Work[]): Tally => ({
  muscles: new Set(work.flatMap(({ muscles }) => muscles)).size,
  sets: work.reduce((sum, { sets }) => sum + sets, 0),
  exercises: new Set(work.map(({ templateId }) => templateId)).size,
});

/** The muscles, sets and exercises that were done. */
export function workoutTally(sessions: readonly WorkoutSession[], muscleGroups: Readonly<Record<string, Exercise['muscleGroups'] | undefined>>): Tally {
  return tally(
    sessions
      .flatMap(({ exercises }) => exercises)
      .map((exercise) => ({ templateId: exercise.templateId, sets: setCount(loggedSets(exercise)), muscles: Object.keys(muscleGroups[exercise.templateId] ?? {}) }))
      .filter(({ sets }) => sets > 0),
  );
}

/** What a microcycle of the plan asks for. It stands in for a week, as most are seven days long. */
export const plannedTally = ({ workoutTemplates }: Mesocycle): Tally =>
  tally(
    workoutTemplates
      .flatMap(({ exercises }) => exercises)
      .filter(({ setTargets }) => setTargets.length > 0)
      .map(({ exercise, setTargets }) => ({ templateId: exercise.id, sets: setTargets.length, muscles: Object.keys(exercise.muscleGroups) })),
  );

export type RecordKind = 'volume' | 'reps' | 'oneRepMax';
export type ExerciseRecord = { templateId: string; name: string; /** Kilograms, or reps. */ value: number; date: Date };
const recordLimit = 7;

/** Each exercise's best, the most recently set first. `finished` is oldest first. */
export function recentRecords(kind: RecordKind, finished: readonly WorkoutSession[]): ExerciseRecord[] {
  const best = new Map<string, ExerciseRecord>();
  for (const session of finished) {
    const estimates = kind === 'oneRepMax' ? mathsSession(session).exercises! : [];
    session.exercises.forEach((exercise, index) => {
      const sets = loggedSets(exercise);
      const value =
        kind === 'volume'
          ? sets.reduce((sum, set) => sum + volumeKg(set), 0)
          : Math.max(
              0,
              ...(kind === 'reps'
                ? sets.map(({ reps = 0 }) => reps)
                : (estimates[index]?.sets ?? []).map((set) => (set.completed && !set.isWarmup ? (setEstimated1RM(set) ?? 0) : 0))),
            );
      if (value <= (best.get(exercise.templateId)?.value ?? 0)) return;
      best.set(exercise.templateId, { templateId: exercise.templateId, name: exercise.name, value, date: session.endedAt! });
    });
  }
  return [...best.values()].sort((a, b) => b.date.getTime() - a.date.getTime() || a.name.localeCompare(b.name)).slice(0, recordLimit);
}
