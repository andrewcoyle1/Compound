import { roundHalfAway } from './numbers.ts';
import { estimated1RM } from './oneRepMax.ts';
import {
  type EquipmentRef, type ExerciseType, type SetTarget, type TrackingMode, type WorkoutExercise, type WorkoutSession, type WorkoutSet,
  type WorkoutSettings, effectiveRirTarget, exerciseAt, historyKeyFor, isSameLoad, isSubSet, kindOfTarget, loadKg, workingSetNumber,
} from './training.ts';
import type { WeightRounding } from './weightRounding.ts';

// Smart progression: double progression with a load step that is a share of the working weight, resets
// from the estimated one-rep max, and AMRAP targets. docs/specs/smart-progression.md.

// MARK: - Effort

/** None to six or more reps in reserve; six or more is stored as six, an RPE of 4. */
export const RIR_CHOICES = [0, 1, 2, 3, 4, 5, 6] as const;
export const rirFromRpe = (rpe: number): number => 10 - rpe;
/** The RPE a choice stores; anything easier than six in reserve is stored as six. */
export const rpeFromRir = (rir: number): number => 10 - Math.min(Math.max(rir, 0), 6);
export const rirText = (rir: number): string => (rir >= 6 ? '6+' : `${rir}`);
/** The reps in reserve a logged RPE reads as, to the nearest rep. */
export const rirChoice = (rpe: number): number => Math.min(Math.max(roundHalfAway(rirFromRpe(rpe)), 0), 6);
/** The choice an RPE selects: none for a half step, 6+ for anything easier. */
export function exactRirChoice(rpe: number | null): number | null {
  if (rpe == null) return null;
  const rir = rirFromRpe(rpe);
  if (rir >= 6) return 6;
  return rir >= 0 && Number.isInteger(rir) ? rir : null;
}

// MARK: - Rules

/** How big a step is, and how hard a set may be logged before it earns one. */
export const PROGRESSION = {
  // A smallest step bigger than this share is too big a jump. ACSM 2009's range is 2–10%.
  maximumFraction: 0.1,
  // The reps in reserve a reset aims for without a target.
  resetReserve: 2,
  // A reset is kept between 5% and 15% under the weight missed; without an estimate it takes 10% off.
  resetFloorFraction: 0.85,
  resetCeilingFraction: 0.95,
  resetFallbackFraction: 0.9,
  // A miss logged under this RPE was stopped short, not failed.
  resetMinimumRpe: 9.5,
  // The range a set with neither end is progressed through, and how far a range with one end reaches.
  defaultMinReps: 8,
  defaultMaxReps: 12,
  defaultRangeWidth: 4,
  // Past sessions read.
  historyLimit: 3,
} as const;

const isCompound = (type: ExerciseType | null | undefined): boolean => type === 'compoundUpper' || type === 'compoundLower';

/** The share of the working weight to add: 2.5% for upper-body compounds and an unknown type, else 5%. */
export const loadStepFraction = (type: ExerciseType | null | undefined): number => (type == null || type === 'compoundUpper' ? 0.025 : 0.05);

/** The load for `reps` with `reserve` left, from a one-rep max: Epley turned round. */
export function loadForOneRepMax(oneRepMaxKg: number, reps: number, reserve: number): number {
  const toFailure = Math.max(reps, 1) + Math.max(reserve, 0);
  return toFailure <= 1 ? oneRepMaxKg : oneRepMaxKg / (1 + toFailure / 30);
}

/** One suggested set, with only the fields its tracking mode uses; `{}` suggests nothing. */
export type SuggestedSet = {
  weightKg?: number | null;
  reps?: number | null;
  durationSec?: number | null;
  distanceMeters?: number | null;
  /** An AMRAP set's target for the session, under the set plan. */
  targetReps?: number | null;
};

export const isEmptySuggestion = (set: SuggestedSet): boolean => Object.values(set).every((value) => value == null);

/** Why a suggestion looks the way it does. */
export type Rationale = 'noHistory' | 'progressWeight' | 'addReps' | 'hold' | 'deload';

/** What was decided for one exercise, and one set per working set. */
export type ProgressionSuggestion = { rationale: Rationale; sets: readonly SuggestedSet[] };

export function suggestionAt(suggestion: ProgressionSuggestion, index: number): SuggestedSet | null {
  const set = suggestion.sets[index];
  return set && !isEmptySuggestion(set) ? set : null;
}

/** The suggestion for `set`, a row of `exercise`, by its number, so both halves of a pair read the same one; none for a warm-up. */
export const suggestionFor = (suggestion: ProgressionSuggestion, set: WorkoutSet, exercise: WorkoutExercise): SuggestedSet | null =>
  set.isWarmup ? null : suggestionAt(suggestion, workingSetNumber(set, exercise) - 1);

/** `weightFirst` takes a majority of the sets at the top of the range; `repsFirst` wants them all. */
export type ProgressionAdjustmentMode = 'weightFirst' | 'repsFirst';

export type ProgressionInput = {
  trackingMode: TrackingMode;
  setTargets: readonly SetTarget[];
  /** Completed working sets per past session, most recent first, at most three. */
  history: readonly (readonly WorkoutSet[])[];
  adjustmentMode: ProgressionAdjustmentMode;
  rounding: WeightRounding;
  amrap?: AmrapProgression | null;
  exerciseType?: ExerciseType | null;
};

// MARK: - AMRAP

/** The target at which beating it adds weight rather than a rep; `null` never adds weight. */
export type AmrapProgression = { ceiling: number | null };

const DEFAULT_AMRAP_CEILING = 12;

/** The AMRAP rule `settings` run, or `null` with the set plan or the rule off. */
export function amrapProgression(settings: WorkoutSettings): AmrapProgression | null {
  if (!settings.setPlanning || settings.amrapRaisesTarget === false) return null;
  const stored = settings.amrapAddsWeightAtTarget;
  // Builds before `amrapAddsWeight` stored the largest 64-bit integer to mean never.
  const isLegacyNever = stored != null && stored > Number.MAX_SAFE_INTEGER;
  if (!(settings.amrapAddsWeight ?? !isLegacyNever)) return { ceiling: null };
  return { ceiling: isLegacyNever ? DEFAULT_AMRAP_CEILING : (stored ?? DEFAULT_AMRAP_CEILING) };
}

/**
 * Next session's AMRAP set: the target rises a rep once beaten twice running at one weight; at the
 * ceiling the set adds weight instead and the target returns to `templateTarget`.
 */
function nextAmrapSet({ ceiling }: AmrapProgression, { templateTarget, last, previous, heavier }: {
  templateTarget: number;
  last: WorkoutSet;
  previous: WorkoutSet | undefined;
  heavier: (kg: number) => number;
}): SuggestedSet {
  const target = last.targetReps ?? templateTarget;
  const aiming = (weightKg: number | null, reps: number): SuggestedSet => ({ weightKg, reps, targetReps: reps });
  const beaten = [last, previous].every((set) => set?.reps != null && set.reps > target);
  if (!beaten || previous?.weightKg !== last.weightKg) return aiming(last.weightKg, target);
  if (ceiling != null && target >= ceiling && last.weightKg != null) return aiming(heavier(last.weightKg), templateTarget);
  return aiming(last.weightKg, target + 1);
}

// MARK: - The engine

/** What to suggest for every working set of one exercise at the start of a session. */
export function suggestProgression(input: ProgressionInput): ProgressionSuggestion {
  const reference = input.history[0];
  if (!reference || reference.length === 0) return { rationale: 'noHistory', sets: input.setTargets.map(() => ({})) };
  const isRepBased = input.trackingMode === 'weightReps' || input.trackingMode === 'repsOnly';
  return isRepBased ? suggestRepBased(input, reference) : suggestMeasured(input, reference);
}

type RepRange = { min: number; max: number; isPrescribed: boolean };

/** The template's range, one end widened by the default width; the default range is not prescribed, so it cannot be missed. */
function repRange(target: SetTarget | undefined): RepRange {
  const { minReps, maxReps } = target ?? {};
  const width = PROGRESSION.defaultRangeWidth;
  if (minReps != null) return { min: minReps, max: maxReps == null ? minReps + width : Math.max(minReps, maxReps), isPrescribed: true };
  if (maxReps != null) return { min: Math.max(1, maxReps - width), max: maxReps, isPrescribed: true };
  return { min: PROGRESSION.defaultMinReps, max: PROGRESSION.defaultMaxReps, isPrescribed: false };
}

/** An intensity technique is prefilled but never progressed. */
function isProgressable(target: SetTarget | undefined): boolean {
  const kind = kindOfTarget(target?.setType ?? 'standard');
  return kind === 'standard' || kind === 'amrap';
}

/** The last target, like the last set of a session, applies past the end of the list. */
const atOrLast = <T>(items: readonly T[], index: number): T | undefined => items[index] ?? items.at(-1);

/** The sets judged, with their ranges: those whose target progresses. */
const judged = (input: ProgressionInput, session: readonly WorkoutSet[]) =>
  session.flatMap((set, i) => {
    const target = atOrLast(input.setTargets, i);
    return isProgressable(target) ? [{ set, target, range: repRange(target) }] : [];
  });

const isMiss = ({ set, range }: { set: WorkoutSet; range: RepRange }): boolean =>
  set.reps != null && range.isPrescribed && set.reps < range.min;

/** Whether any miss was a failure, not stopped short on purpose. */
const failedAnySet = (input: ProgressionInput, session: readonly WorkoutSet[]): boolean =>
  judged(input, session).some((entry) => isMiss(entry) && (entry.set.rpe ?? 10) >= PROGRESSION.resetMinimumRpe);

function reachedTop(input: ProgressionInput, session: readonly WorkoutSet[]): boolean {
  const sets = judged(input, session);
  const top = sets.filter(({ set, range }) => set.reps != null && set.reps >= range.max).length;
  return input.adjustmentMode === 'weightFirst' ? top * 2 > sets.length : top === sets.length;
}

/** False when any set was logged harder than its target allows; a compound lift without one is held to one in reserve. */
function rpeWithinTarget(input: ProgressionInput, session: readonly WorkoutSet[]): boolean {
  return judged(input, session).every(({ set, target }) => {
    const rir = effectiveRirTarget(target) ?? (isCompound(input.exerciseType) ? 1 : null);
    return set.rpe == null || rir == null || set.rpe <= 10 - rir + 0.5;
  });
}

function heaviestWeight(session: readonly WorkoutSet[]): number {
  const weights = session.flatMap((set) => set.weightKg ?? []);
  return weights.length > 0 ? Math.max(...weights) : 0;
}

function classify(input: ProgressionInput, reference: readonly WorkoutSet[]): Exclude<Rationale, 'noHistory'> {
  const previous = input.history[1];
  const wasAsHeavy = previous != null && heaviestWeight(previous) >= heaviestWeight(reference);
  if (judged(input, reference).some(isMiss)) {
    // A miss twice running at the same weight or heavier is a pattern; once is a bad day.
    return wasAsHeavy && failedAnySet(input, reference) && failedAnySet(input, previous) ? 'deload' : 'hold';
  }
  if (!rpeWithinTarget(input, reference) || !reachedTop(input, reference)) return 'addReps';
  // Without an RPE the top must be reached two sessions running at this weight (ACSM 2009).
  const isConfirmed = reference.some((set) => set.rpe != null) || (wasAsHeavy && reachedTop(input, previous));
  return isConfirmed ? 'progressWeight' : 'addReps';
}

function suggestRepBased(input: ProgressionInput, reference: readonly WorkoutSet[]): ProgressionSuggestion {
  const classified = classify(input, reference);
  const tracksWeight = input.trackingMode === 'weightReps';
  const fraction = loadStepFraction(input.exerciseType);
  let addedWeight = false;
  let addedRepInstead = false;

  const suggest = (index: number): SuggestedSet => {
    const target = atOrLast(input.setTargets, index);
    const last = atOrLast(reference, index)!;
    const weightKg = tracksWeight ? last.weightKg : null;
    const { reps } = last;
    const range = repRange(target);

    // An AMRAP set with a planned target follows its own rule.
    if (input.amrap && target?.amrapTargetReps != null && kindOfTarget(target.setType ?? 'standard') === 'amrap') {
      return nextAmrapSet(input.amrap, {
        templateTarget: target.amrapTargetReps,
        last,
        previous: atOrLast(input.history[1] ?? [], index),
        heavier: (kg) => increasedWeight(kg, fraction, input.rounding),
      });
    }
    if (!isProgressable(target)) return { weightKg, reps };

    switch (classified) {
      case 'progressWeight': {
        if (!tracksWeight) return { reps: (reps ?? range.max) + 1 };
        const progressed = progressedSet(weightKg, reps, range, fraction, input.rounding);
        if (progressed.weightKg === weightKg) addedRepInstead = true;
        else addedWeight = true;
        return progressed;
      }
      case 'addReps':
        return { weightKg, reps: reps == null ? range.min : Math.min(reps + 1, range.max) };
      case 'deload':
        return { weightKg: tracksWeight ? resetWeight(last, target, range.min, input.rounding) : null, reps: range.min };
      case 'hold':
        return { weightKg, reps };
    }
  };

  const sets = Array.from({ length: Math.max(reference.length, input.setTargets.length) }, (_, i) => suggest(i));
  // Every set that would have added weight took a rep instead.
  return { rationale: addedRepInstead && !addedWeight ? 'addReps' : classified, sets };
}

/** Timed and distance work: progress when every planned set was finished. */
function suggestMeasured(input: ProgressionInput, reference: readonly WorkoutSet[]): ProgressionSuggestion {
  const allCompleted = reference.every((set) => set.completedAt != null) && reference.length >= input.setTargets.length;
  const toNearest = (value: number, step: number) => roundHalfAway(value / step) * step;

  const suggest = (index: number): SuggestedSet => {
    const { durationSec, distanceMeters } = atOrLast(reference, index)!;
    if (!allCompleted || !isProgressable(atOrLast(input.setTargets, index))) return { durationSec, distanceMeters };
    if (input.trackingMode === 'timeOnly') {
      // Ten per cent on the nearest 5 s, and never less than 5 s more.
      return { durationSec: durationSec == null ? null : Math.max(toNearest(durationSec * 1.1, 5), durationSec + 5), distanceMeters };
    }
    if (distanceMeters == null) return { durationSec, distanceMeters };
    // Five per cent on a step that suits the distance, at least that step.
    const step = distanceMeters < 200 ? 1 : distanceMeters < 2000 ? 10 : 50;
    return { durationSec, distanceMeters: Math.max(toNearest(distanceMeters * 1.05, step), distanceMeters + step) };
  };
  return {
    rationale: allCompleted ? 'progressWeight' : 'hold',
    sets: Array.from({ length: Math.max(reference.length, input.setTargets.length) }, (_, i) => suggest(i)),
  };
}

/**
 * Adds `fraction` of the weight, at least one increment, and rounds; where rounding swallows the step
 * whole it adds twice the step. Assistance steps by the increment alone.
 */
function increasedWeight(weight: number, fraction: number, { round, minimumIncrementKg }: WeightRounding): number {
  const step = Math.max(weight > 0 ? weight * fraction : 0, minimumIncrementKg);
  const once = round(weight + step);
  return once > weight ? once : round(weight + step * 2);
}

/** Heavier at the bottom of the range, or a rep more where the step is too big or there is nowhere to go. */
function progressedSet(weightKg: number | null, reps: number | null, range: RepRange, fraction: number, rounding: WeightRounding): SuggestedSet {
  const oneMore = { weightKg, reps: (reps ?? range.max) + 1 };
  if (weightKg == null) return oneMore;
  const heavier = increasedWeight(weightKg, fraction, rounding);
  if (!(heavier > weightKg + 0.001) || (reps != null && !isJumpAffordable(weightKg, reps, heavier, range.min))) return oneMore;
  return { weightKg: heavier, reps: range.min };
}

/** A step within the maximum fraction always is; a bigger one waits until the reps at `weight` carry `heavier` for `minReps` (Epley). */
function isJumpAffordable(weight: number, reps: number, heavier: number, minReps: number): boolean {
  if (!(weight > 0) || !((heavier - weight) / weight > PROGRESSION.maximumFraction)) return true;
  return weight * (1 + reps / 30) >= heavier * (1 + minReps / 30);
}

/**
 * After two sessions of misses: the weight for the bottom of the range with reps in reserve, from the
 * estimated one-rep max, kept 5–15% under the weight missed; else 10% off. Rounded down where rounding
 * would put it back up.
 */
function resetWeight(set: WorkoutSet, target: SetTarget | undefined, minReps: number, { round, minimumIncrementKg }: WeightRounding): number | null {
  const c = PROGRESSION;
  const weight = set.weightKg;
  if (weight == null) return null;
  const oneRepMax = weight > 0 && set.reps != null ? estimated1RM(loadKg(set)!, set.reps, set.rpe) : null;
  let intended = weight < 0 ? weight * (2 - c.resetFallbackFraction) : weight * c.resetFallbackFraction;
  if (oneRepMax != null) {
    const derived = loadForOneRepMax(oneRepMax, minReps, target?.rirTarget ?? c.resetReserve);
    intended = Math.min(Math.max(derived, weight * c.resetFloorFraction), weight * c.resetCeilingFraction);
  }
  const rounded = round(intended);
  if (!(rounded > intended + 0.001)) return rounded;
  const lower = round(intended - minimumIncrementKg);
  return lower <= intended && (lower > 0 || weight <= 0) ? lower : rounded;
}

/** Re-suggests the sets still to come from the one just logged; `null` leaves them as they are. */
export function adjustRemaining({ completed, target, mode, rounding, exerciseType }: {
  completed: WorkoutSet;
  target: SetTarget | undefined;
  mode: TrackingMode;
  rounding: WeightRounding;
  exerciseType?: ExerciseType | null;
}): SuggestedSet | null {
  const { reps, weightKg } = completed;
  if (mode !== 'weightReps' || reps == null || weightKg == null) return null;
  const range = repRange(target);
  if (range.isPrescribed && reps < range.min) {
    return { weightKg: reps === range.min - 1 ? weightKg : lighterWeight(weightKg, rounding), reps: range.min };
  }
  if (reps < range.max + 2 || (completed.rpe ?? 0) > 8) return null;
  const heavier = increasedWeight(weightKg, loadStepFraction(exerciseType), rounding);
  return heavier > weightKg && isJumpAffordable(weightKg, reps, heavier, range.min) ? { weightKg: heavier, reps: range.min } : null;
}

/** Five per cent off, rounded so it is lighter; more help for assistance. */
function lighterWeight(weight: number, { round, minimumIncrementKg }: WeightRounding): number {
  const rounded = round(weight >= 0 ? weight * 0.95 : weight * 1.05);
  return rounded < weight - 0.001 ? rounded : round(weight - minimumIncrementKg);
}

// MARK: - From past sessions

/** One exercise as the planner needs it. The caller works out its rounding from the gym. */
export type ProgressionContext = {
  templateId: string;
  trackingMode: TrackingMode;
  setTargets: readonly SetTarget[];
  rounding: WeightRounding;
  exerciseType?: ExerciseType | null;
  /** The equipment the exercise is lifted with this time. */
  resistanceEquipment?: readonly EquipmentRef[] | null;
  occurrence?: number;
};

/** A suggestion per exercise by its history key, `noHistory` ones included. `history` is most recent first. */
export function progressionSuggestions({ contexts, history, adjustmentMode, amrap }: {
  contexts: readonly ProgressionContext[];
  history: readonly WorkoutSession[];
  adjustmentMode: ProgressionAdjustmentMode;
  amrap?: AmrapProgression | null;
}): Record<string, ProgressionSuggestion> {
  return Object.fromEntries(
    contexts.map((context) => [
      historyKeyFor(context.templateId, context.occurrence ?? 0),
      suggestProgression({ ...context, history: progressionHistory(context, history), adjustmentMode, amrap }),
    ]),
  );
}

/**
 * One exercise's completed working sets per session, most recent first, as `sessions` are. Deload weeks,
 * sessions without that appearance of the exercise, ones lifted with another kind of load and ones with
 * nothing logged are passed over.
 */
export function progressionHistory(
  { templateId, occurrence = 0, resistanceEquipment }: Pick<ProgressionContext, 'templateId' | 'occurrence' | 'resistanceEquipment'>,
  sessions: readonly WorkoutSession[],
  limit: number = PROGRESSION.historyLimit,
): WorkoutSet[][] {
  const history: WorkoutSet[][] = [];
  for (const session of sessions) {
    if (history.length === limit) break;
    const exercise = session.isDeload ? undefined : exerciseAt(session, templateId, occurrence);
    if (!exercise || !isSameLoad(exercise.resistanceEquipment, resistanceEquipment)) continue;
    // A pair's left stands for it; a sub-set is part of its parent.
    const working = exercise.sets.filter((set) => !set.isWarmup && set.completedAt != null && !isSubSet(set) && set.side !== 'right');
    if (working.length > 0) history.push(working);
  }
  return history;
}
