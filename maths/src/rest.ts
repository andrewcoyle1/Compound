import { roundHalfAway } from './numbers.ts';
import {
  type ExerciseType, type TrackingMode, type WorkoutExercise, type WorkoutSet, type WorkoutSettings, isSubSet, isTimedKind, pairedSetIds,
  workingSetNumber,
} from './training.ts';
import type { SetKind } from './workout.ts';

// How long the rest after a set is, and what a set needs before it can be logged.

/** Sets of this many reps or fewer on a multi-joint lift count as heavy. */
export const HEAVY_REP_CEILING = 6;

export type RestContext = {
  /** The rest set on this exercise everywhere. */
  restOverrideSeconds?: number | null;
  exerciseType?: ExerciseType | null;
  /** The plan's rest on this exercise in this workout. */
  planRestSeconds?: number | null;
};

/** `seconds`, or `null` for nothing to wait. */
const positive = (seconds: number | null | undefined): number | null => (seconds != null && seconds > 0 ? seconds : null);

/** A type's rest until the user sets their own (ACSM 2009, Singer 2024). */
export function defaultRestSeconds(type: ExerciseType, reps?: number | null): number {
  if (type === 'core') return 60;
  if (type === 'isolationUpper' || type === 'isolationLower') return 90;
  return positive(reps) != null && reps! <= HEAVY_REP_CEILING ? 180 : 120;
}

/** The unscaled rest, narrowest setting first: the plan's, the exercise's, the user's for heavy sets, the user's for its type, the type's default, then the global default. */
export function baseRestSeconds(settings: WorkoutSettings, context: RestContext, reps?: number | null): number {
  const chosen = positive(context.planRestSeconds) ?? positive(context.restOverrideSeconds);
  if (chosen != null) return chosen;
  const type = context.exerciseType;
  if (type == null) return settings.defaultRestDurationSeconds;
  const { heavy } = settings.restDurationsByExerciseType;
  const isHeavy = type.startsWith('compound') && positive(reps) != null && reps! <= HEAVY_REP_CEILING;
  if (isHeavy && heavy != null) return heavy;
  return settings.restDurationsByExerciseType[type] ?? defaultRestSeconds(type, reps);
}

type IntraSetRests = Pick<WorkoutSettings, 'intraSetRestSeconds' | 'intraSetRestMyoSeconds' | 'intraSetRestPauseSeconds' | 'intraSetRestClusterSeconds'>;

/** The breath within a set of `kind`; `null` for a kind that takes none. */
export function intraSetRestSeconds(kind: SetKind, settings: IntraSetRests): number | null {
  if (kind === 'myo') return settings.intraSetRestMyoSeconds ?? settings.intraSetRestSeconds ?? 15;
  if (kind === 'restPause') return settings.intraSetRestPauseSeconds ?? settings.intraSetRestSeconds ?? 20;
  return kind === 'cluster' ? (settings.intraSetRestClusterSeconds ?? settings.intraSetRestSeconds ?? 15) : null;
}

/** The breath before `subSet`, by its own kind, or its parent's when it is a plain mini-set. */
export function restBeforeSubSet(subSet: WorkoutSet, exercise: WorkoutExercise, settings: WorkoutSettings): number | null {
  const parentKind = exercise.sets.find((set) => set.id === subSet.parentSetId)?.kind ?? 'standard';
  return positive(intraSetRestSeconds(subSet.kind === 'standard' ? parentKind : subSet.kind, settings));
}

/** Scaling to nothing is no rest. */
const scaled = (base: number, factor: number): number | null => positive(roundHalfAway(base * factor));

const hasFollowingSidePartner = (set: WorkoutSet, exercise: WorkoutExercise): boolean =>
  set.side === 'left' && pairedSetIds(exercise.sets, set.id).length === 2;

/** The next drop or mini-set, after `set`, of the set it belongs to. */
function followingSubSet(set: WorkoutSet, exercise: WorkoutExercise): WorkoutSet | undefined {
  const position = exercise.sets.findIndex((other) => other.id === set.id);
  const parentId = set.parentSetId ?? set.id;
  return position < 0 ? undefined : exercise.sets.slice(position + 1).find((other) => other.parentSetId === parentId);
}

/**
 * The rest after `set` within its exercise, or `null` for none. A rest set by hand wins unscaled;
 * otherwise the base is scaled by where the set sits: after the last warm-up, between limbs, after the
 * last set.
 */
export function restWithinExercise(
  set: WorkoutSet, exercise: WorkoutExercise, settings: WorkoutSettings, context: RestContext, customRestSeconds?: number | null,
): number | null {
  if (customRestSeconds != null) return customRestSeconds;
  if (set.isWarmup) {
    const isLast = exercise.sets.findLast((other) => other.isWarmup)?.id === set.id;
    return isLast && settings.restAfterLastWarmUp ? scaled(baseRestSeconds(settings, context), settings.warmUpRestScaling) : null;
  }
  const next = followingSubSet(set, exercise);
  if (next) return restBeforeSubSet(next, exercise, settings);

  const parent = exercise.sets.find((other) => other.id === set.parentSetId) ?? set;
  const base = baseRestSeconds(settings, context, parent.reps ?? set.reps);
  if (hasFollowingSidePartner(parent, exercise)) return settings.restBetweenSideSets ? scaled(base, settings.sideSetRestScaling) : null;
  if (exercise.sets.findLast((other) => !other.isWarmup && !isSubSet(other))?.id === parent.id) {
    return settings.restBetweenExercises ? scaled(base, settings.betweenExercisesRestScaling) : null;
  }
  return base;
}

/**
 * The rest after `set` knowing the whole workout: none after the last open set, and in a superset the
 * walk to the partner, the base after the round and the between-exercises rest after the block.
 * `workout` may hold `set` logged or not.
 */
export function restAfterCompleting(
  set: WorkoutSet, exercise: WorkoutExercise, workout: readonly WorkoutExercise[], settings: WorkoutSettings, context: RestContext,
  customRestSeconds?: number | null,
): number | null {
  const isOpen = (other: WorkoutSet) => other.completedAt == null && other.id !== set.id;
  const hasOpenSet = (other: WorkoutExercise) => other.sets.some(isOpen);
  if (!workout.some(hasOpenSet)) return null;

  const group = exercise.supersetGroupId;
  const partners = group == null ? [] : workout.filter((other) => other.supersetGroupId === group && other.id !== exercise.id);
  if (customRestSeconds != null || partners.length === 0 || set.isWarmup || hasFollowingSidePartner(set, exercise) || followingSubSet(set, exercise)) {
    return restWithinExercise(set, exercise, settings, context, customRestSeconds);
  }

  const round = workingSetNumber(set, exercise);
  const partnerIsStillDue = partners.some((partner) =>
    partner.sets.some((other) => !other.isWarmup && isOpen(other) && workingSetNumber(other, partner) <= round),
  );
  if (partnerIsStillDue) return positive(settings.supersetTransitionRestSeconds);

  const base = baseRestSeconds(settings, context, set.reps);
  if ([exercise, ...partners].some(hasOpenSet)) return base;
  return settings.restBetweenExercises ? scaled(base, settings.betweenExercisesRestScaling) : null;
}

/** What stops a set being logged. */
export type SetProblem = 'noReps' | 'noTime' | 'negativeWeight' | 'noDistance';

/** What stops `set` being logged, or `null` when it can be. Only an assisted exercise may log a weight below zero. */
export function setProblem(set: WorkoutSet, trackingMode: TrackingMode, isAssisted = false): SetProblem | null {
  const needsTime = positive(set.durationSec) == null ? 'noTime' : null;
  if ((isSubSet(set) && isTimedKind(set.kind)) || trackingMode === 'timeOnly') return needsTime;
  if (trackingMode === 'distanceTime') return positive(set.distanceMeters) == null ? 'noDistance' : needsTime;
  if (trackingMode === 'weightReps' && !isAssisted && (set.weightKg ?? 0) < 0) return 'negativeWeight';
  return positive(set.reps) == null ? 'noReps' : null;
}
