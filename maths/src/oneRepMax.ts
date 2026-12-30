import type { LoggedSession, LoggedSet } from './workout.ts';

/** No estimate is made past this many reps to failure (Reynolds 2006). */
export const MAX_REPS_TO_FAILURE = 10;

/** Reps done plus reps in reserve: RIR = 10 − RPE when an RPE was logged, else none. */
export function repsToFailure(reps: number, rpe?: number | null): number {
  const reserve = rpe == null ? 0 : Math.max(0, 10 - rpe);
  return reps + reserve;
}

/**
 * Epley's form on reps to failure, `weight × (1 + n / 30)`, and the weight itself at n = 1. `null`
 * with no weight, no reps, or past `MAX_REPS_TO_FAILURE`.
 */
export function estimated1RM(weightKg: number, reps: number, rpe: number | null = null): number | null {
  if (!(weightKg > 0) || !(reps >= 1)) return null;
  const toFailure = repsToFailure(reps, rpe);
  if (toFailure > MAX_REPS_TO_FAILURE) return null;
  if (toFailure <= 1) return weightKg;
  return weightKg * (1 + toFailure / 30);
}

/** One logged set's estimate; a set with no weight or no reps has none. */
export function setEstimated1RM(set: LoggedSet): number | null {
  if (set.weightKg == null || set.reps == null) return null;
  return estimated1RM(set.weightKg, set.reps, set.rpe ?? null);
}

export type OneRepMaxPoint = { day: string; at: number; value: number };

/**
 * Each exercise's best estimate in each of its seven most recent sessions, newest first, by template
 * id. Warm-ups, unfinished sets and sub-sets are left out.
 */
export function recentBestSets(sessions: readonly LoggedSession[]): Map<string, { name: string; points: OneRepMaxPoint[] }> {
  const result = new Map<string, { name: string; points: OneRepMaxPoint[] }>();
  for (const session of [...sessions].sort((a, b) => b.at - a.at)) {
    for (const exercise of session.exercises ?? []) {
      const best = (exercise.sets ?? [])
        .filter((set) => !set.isWarmup && set.completed && set.parentSetId == null)
        .reduce((highest, set) => Math.max(highest, setEstimated1RM(set) ?? 0), 0);
      if (!(best > 0)) continue;
      const current = result.get(exercise.templateId) ?? { name: exercise.name, points: [] };
      result.set(exercise.templateId, current);
      if (current.points.length < 7) current.points.push({ day: session.day, at: session.at, value: best });
    }
  }
  return result;
}

export type ExerciseOneRepMax = { name: string; last7Workouts: { day: string; value: number }[]; latest1RM: number };

/** `recentBestSets` with the best of those sessions, keyed by template id. */
export function exerciseOneRM(sessions: readonly LoggedSession[]): Record<string, ExerciseOneRepMax> {
  return Object.fromEntries(
    [...recentBestSets(sessions)].map(([templateId, { name, points }]) => [
      templateId,
      { name, last7Workouts: points.map(({ day, value }) => ({ day, value })), latest1RM: Math.max(...points.map((point) => point.value)) },
    ]),
  );
}
