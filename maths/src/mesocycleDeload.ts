import type { WorkoutExercise, WorkoutSession, WorkoutSet } from './training.ts';
import { isSubSet } from './training.ts';

/** A mesocycle's deload week: about half the working sets at 90% of the planned weight, reps as planned. */
export const DELOAD = { setFraction: 0.5, loadFraction: 0.9 } as const;

/** Working sets to keep out of `planned`, rounded up, at least one. */
export const deloadSetCount = (planned: number): number => (planned <= 0 ? 0 : Math.max(1, Math.ceil(planned * DELOAD.setFraction)));

/** The lighter weight before rounding; more help for assistance. */
export const deloadWeight = (weightKg: number): number => (weightKg >= 0 ? weightKg * DELOAD.loadFraction : weightKg * (2 - DELOAD.loadFraction));

/** `deloadWeight` rounded, and lighter than `weightKg` even where the nearest weight is the one lifted: up to four steps down are tried. */
export function roundedDeloadWeight(weightKg: number, round: (kg: number) => number): number {
  const drop = weightKg - deloadWeight(weightKg);
  for (let steps = 1; steps <= 4; steps++) {
    const rounded = round(weightKg - drop * steps);
    if (rounded < weightKg - 0.001) return rounded;
  }
  return weightKg;
}

/** `sets` with the first working sets left, renumbered from one; a set's drops and right half go with it, and every warm-up stays. */
export function deloadSets(sets: readonly WorkoutSet[]): WorkoutSet[] {
  let count = 0;
  let previousSide: WorkoutSet['side'] = null;
  const numbered = sets.map((set) => {
    if (set.isWarmup) return { set, number: 0 };
    if (!isSubSet(set)) {
      if (!(set.side === 'right' && previousSide === 'left')) count++;
      previousSide = set.side;
    }
    return { set, number: count };
  });
  const keep = deloadSetCount(count);
  return numbered.filter(({ number }) => number <= keep).map(({ set }, i) => ({ ...set, index: i + 1 }));
}

/** A deload session: every exercise cut by `deloadSets`, every non-zero weight made lighter by its exercise's rounding. */
export function deloadSession(session: WorkoutSession, rounding: (exercise: WorkoutExercise) => (kg: number) => number): WorkoutSession {
  return {
    isDeload: true,
    exercises: session.exercises.map((exercise) => ({
      ...exercise,
      sets: deloadSets(exercise.sets).map((set) =>
        set.weightKg ? { ...set, weightKg: roundedDeloadWeight(set.weightKg, rounding(exercise)) } : set,
      ),
    })),
  };
}
