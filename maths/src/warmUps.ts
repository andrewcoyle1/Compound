import { type ExerciseType, type SetTarget, type TrackingMode, type WorkoutSet, workoutSet } from './training.ts';

// The warm-up ramp before the working sets: lighter sets whose reps taper as the load rises.

/** The share of the working weight for each of `count` warm-ups. Compound's own ramp. */
export function warmUpFractions(count: number): number[] {
  if (count <= 0) return [];
  if (count === 1) return [0.6];
  if (count === 2) return [0.5, 0.75];
  if (count === 3) return [0.45, 0.65, 0.82];
  return [0.45, 0.6, 0.75, 0.85, ...Array<number>(count - 4).fill(0.9)];
}

/** Reps at `fraction` of the working weight. */
export const warmUpReps = (fraction: number): number => (fraction <= 0.5 ? 8 : fraction <= 0.7 ? 5 : fraction <= 0.85 ? 3 : 2);

/**
 * How many warm-ups without a plan: one for isolation and core; otherwise three for six reps or fewer,
 * two up to twelve (or unknown), one past.
 */
export function warmUpCount(workingReps: number | null, type: ExerciseType | null | undefined): number {
  if (type === 'isolationUpper' || type === 'isolationLower' || type === 'core') return 1;
  if (workingReps == null || workingReps <= 0) return 2;
  return workingReps <= 6 ? 3 : workingReps <= 12 ? 2 : 1;
}

/** An exercise earlier in the workout, as far as it warms others up. */
export interface EarlierExercise {
  name: string;
  /** Those it trains directly, not those that only help. */
  mainMuscles: readonly string[];
  /** A working set done, or still to come before the exercise asked about. */
  hasWorkingSet: boolean;
}

/**
 * The exercises that have already warmed every one of `mainMuscles`, in workout order, or none when a
 * muscle is still cold. A muscle that only helped is not warm. Compound's own rule: no study found tests it.
 */
export function warmedBy(mainMuscles: readonly string[], earlier: readonly EarlierExercise[]): string[] {
  const warming = earlier.filter((e) => e.hasWorkingSet && e.mainMuscles.some((m) => mainMuscles.includes(m)));
  const isWarm = mainMuscles.length > 0 && mainMuscles.every((m) => warming.some((e) => e.mainMuscles.includes(m)));
  return isWarm ? [...new Set(warming.map((e) => e.name))] : [];
}

/**
 * How many of `count` warm-ups stay once the muscles are warm, the heaviest ones: none for isolation and core,
 * two for six reps or fewer, otherwise one.
 */
export function warmUpCountWhenWarm(count: number, workingReps: number | null, type: ExerciseType | null | undefined): number {
  if (type === 'isolationUpper' || type === 'isolationLower' || type === 'core') return 0;
  return Math.min(count, workingReps != null && workingReps > 0 && workingReps <= 6 ? 2 : 1);
}

/**
 * The warm-ups for one exercise. Without a planned `count`, how many follows from the working reps and
 * type, and a warm-up the rounding puts at or above the working weight, or onto the one before, is
 * dropped; work at body weight or with assistance then gets none. Without `round` weights are unrounded.
 * With `isWarm` only the heaviest stay (`warmUpCountWhenWarm`); a planned `count` is kept whole.
 */
export function generateWarmUps({ trackingMode, workingWeightKg, workingReps, setTargets, newId, authorId = '', exerciseType, round = (kg) => kg, count, isWarm = false }: {
  trackingMode: TrackingMode;
  workingWeightKg: number | null;
  workingReps: number | null;
  setTargets: readonly SetTarget[];
  newId: () => string;
  authorId?: string;
  exerciseType?: ExerciseType | null;
  round?: (kg: number) => number;
  count?: number | null;
  isWarm?: boolean;
}): WorkoutSet[] {
  if (trackingMode !== 'weightReps' && trackingMode !== 'repsOnly') return [];
  const isUnloaded = trackingMode === 'repsOnly' || (workingWeightKg != null && workingWeightKg <= 0);
  if (count == null && isUnloaded) return [];

  const targetReps = workingReps ?? setTargets[0]?.minReps ?? setTargets[0]?.maxReps ?? null;
  // Assistance, stored negative, warms up with more of it.
  const weightAt = (working: number, fraction: number) => round(working >= 0 ? working * fraction : working * (2 - fraction));
  const sets = warmUpFractions(count ?? warmUpCount(targetReps, exerciseType)).map((fraction, i) =>
    workoutSet({
      id: newId(),
      authorId,
      index: i + 1,
      // Work at body weight has no load to taper against.
      reps: trackingMode === 'weightReps' ? warmUpReps(fraction) : targetReps,
      weightKg: workingWeightKg == null ? null : weightAt(workingWeightKg, fraction),
      isWarmup: true,
    }),
  );
  const whenWarm = (all: WorkoutSet[]) =>
    isWarm ? all.slice(all.length - warmUpCountWhenWarm(all.length, targetReps, exerciseType)).map((set, i) => ({ ...set, index: i + 1 })) : all;
  if (count != null) return sets;
  if (workingWeightKg == null) return whenWarm(sets);

  const kept: WorkoutSet[] = [];
  let heaviest = 0;
  for (const set of sets) {
    const weight = set.weightKg!;
    if (weight <= heaviest || weight >= workingWeightKg) continue;
    heaviest = weight;
    kept.push({ ...set, index: kept.length + 1 });
  }
  return whenWarm(kept);
}
