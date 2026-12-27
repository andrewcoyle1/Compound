import { roundHalfAway } from './numbers.ts';
import { intraSetRestSeconds } from './rest.ts';
import {
  type WeightUnit, type WorkoutExercise, type WorkoutSet, type WorkoutSettings, acceptableSides, isSubSet, isTimedKind, matchingSet, pairedSetIds,
  restsWithinTheSet, workoutSet,
} from './training.ts';
import { WEIGHT_EPSILON, type WeightRounding, type WeightStep, nearestWeight, previousWeight, weightFromKg, weightToKg } from './weightRounding.ts';
import type { SetKind } from './workout.ts';

// Drop sets, myo-reps and the other set kinds in the active workout, and the rows they are made of.

/** A line of the set-number menu: a kind, or a warm-up. */
export type SetTypeChoice = SetKind | 'warmup';

export const setTypeChoice = (set: WorkoutSet): SetTypeChoice => (set.isWarmup ? 'warmup' : set.kind);

/** The types a set's menu offers; a plan's other kind is kept at the end. */
export function setTypeOptions(set: WorkoutSet): SetTypeChoice[] {
  return [...new Set<SetTypeChoice>(['standard', 'warmup', 'drop', 'myo', 'amrap', setTypeChoice(set)])];
}

/** Not on a sub-row, which is part of its set. */
export const offersSetTypes = (set: WorkoutSet): boolean => !isSubSet(set);
/** Another drop belongs to a drop set. */
export const offersDrop = (set: WorkoutSet): boolean => !set.isWarmup && !isSubSet(set) && set.kind === 'drop';
/** A mini-set belongs to a set that rests within itself. */
export const offersMiniSet = (set: WorkoutSet): boolean => !set.isWarmup && !isSubSet(set) && restsWithinTheSet(set.kind);

/** What a sub-row is: a drop changes the weight, a mini-set takes a breath. */
export type SubSetKind = 'drop' | 'mini';

/** `null` for a set of its own. */
export const subSetKind = (set: WorkoutSet): SubSetKind | null => (!isSubSet(set) ? null : set.kind === 'drop' ? 'drop' : 'mini');

/** The drops and mini-sets of `parentId`, in order. */
export const subSetsOf = (parentId: string, sets: readonly WorkoutSet[]): WorkoutSet[] => sets.filter((set) => set.parentSetId === parentId);

/** Whether `set` is a sub-row of one of `family`. */
const belongsTo = (family: readonly string[], set: WorkoutSet): boolean => set.parentSetId != null && family.includes(set.parentSetId);

/**
 * `sets` with `setId` and its pair made `choice`. Sub-rows the new type has no use for go; a drop or myo
 * set left with none gets its first.
 */
export function changingSetType(choice: SetTypeChoice, setId: string, sets: readonly WorkoutSet[], { firstSubSetId, dropWeightKg }: {
  firstSubSetId: string;
  dropWeightKg: number | null;
}): WorkoutSet[] {
  const set = sets.find(({ id }) => id === setId);
  if (!set || setTypeChoice(set) === choice) return [...sets];
  const family = pairedSetIds(sets, setId);
  const isWarmup = choice === 'warmup';
  const kind = isWarmup ? 'standard' : choice;
  const subKind: SubSetKind | null = kind === 'drop' ? 'drop' : restsWithinTheSet(kind) ? 'mini' : null;
  const keptKind = subKind && { drop: 'drop', mini: 'standard' }[subKind];

  const updated = sets
    .filter((row) => !belongsTo(family, row) || row.kind === keptKind)
    .map((row) => (family.includes(row.id) ? { ...row, isWarmup, kind } : row));
  if (!subKind || subSetsOf(setId, updated).length > 0) return updated;
  return addingSubSet(subKind, setId, updated, { id: firstSubSetId, weightKg: subKind === 'drop' ? dropWeightKg : set.weightKg });
}

/** `sets` with a new drop or mini-set of `parentId`, reps empty, on its side, after its set's (and pair's) other rows. */
export function addingSubSet(subKind: SubSetKind, parentId: string, sets: readonly WorkoutSet[], { id, weightKg }: { id: string; weightKg: number | null }): WorkoutSet[] {
  const parent = sets.find((set) => set.id === parentId);
  if (!parent) return [...sets];
  const family = pairedSetIds(sets, parentId);
  const position = sets.findLastIndex((set) => family.includes(set.id) || belongsTo(family, set)) + 1;
  const added = workoutSet({
    id,
    authorId: parent.authorId,
    index: Math.max(...sets.map((set) => set.index), 0) + 1,
    weightKg,
    side: parent.side,
    kind: subKind === 'drop' ? 'drop' : 'standard',
    parentSetId: parent.id,
  });
  return sets.toSpliced(position, 0, added);
}

/** Taken off a drop's parent without a plan. Compound's own. */
export const DROP_PERCENT = 20;

/**
 * A drop's starting weight: `percent` off its parent, to the nearest the equipment makes, and lighter
 * than the parent. Assistance and no weight are left as they are.
 */
export function dropWeightKg(parentKg: number | null, step: WeightStep, unit: WeightUnit, percent: number = DROP_PERCENT): number | null {
  if (parentKg == null || parentKg <= 0) return parentKg;
  const parent = weightFromKg(parentKg, unit);
  const isLighter = (value: number) => value < parent - WEIGHT_EPSILON;
  const nearest = nearestWeight(step, parent * (1 - percent / 100));
  const lighter = previousWeight(step, parent);
  return weightToKg(!isLighter(nearest) && lighter != null && isLighter(lighter) ? lighter : nearest, unit);
}

/** A planned drop: `percent` off the piece before, on a weight `rounding` allows (the half kilogram without one), and lighter than that piece. */
export function plannedDropWeightKg(parentKg: number | null, percent: number, rounding: WeightRounding | null): number | null {
  if (parentKg == null || parentKg <= 0) return parentKg;
  const target = parentKg * (1 - percent / 100);
  if (!rounding) return roundHalfAway(target * 2) / 2;
  const rounded = rounding.round(target);
  return rounded < parentKg - 0.001 ? rounded : rounding.round(parentKg - rounding.minimumIncrementKg);
}

/** The ids deleting `setId` removes: it, its pair, and their sub-rows. */
export function idsRemovedByDeleting(setId: string, sets: readonly WorkoutSet[]): string[] {
  const family = pairedSetIds(sets, setId);
  return [...family, ...sets.filter((set) => belongsTo(family, set)).map(({ id }) => id)];
}

/** How many drops and mini-sets deleting `setId` takes, a pair counting once. */
export function subSetsRemovedByDeleting(setId: string, sets: readonly WorkoutSet[]): { drops: number; minis: number } {
  const removed = idsRemovedByDeleting(setId, sets);
  const kinds = sets
    .filter((set) => removed.includes(set.id) && !(set.side === 'right' && pairedSetIds(sets, set.id).length === 2))
    .map(subSetKind);
  return { drops: kinds.filter((kind) => kind === 'drop').length, minis: kinds.filter((kind) => kind === 'mini').length };
}

/** A sub-row's place among its parent's of its kind and side, from 1; 0 for a set of its own. */
export function subSetOrdinal(set: WorkoutSet, sets: readonly WorkoutSet[]): number {
  if (set.parentSetId == null) return 0;
  const siblings = subSetsOf(set.parentSetId, sets).filter((other) => subSetKind(other) === subSetKind(set) && other.side === set.side);
  return siblings.findIndex(({ id }) => id === set.id) + 1;
}

/**
 * Last session's row for `set`, a row of `current`: a set by its number and side among last time's sets
 * of their own; a drop or mini-set by its parent's match, kind and place.
 */
export function lastSet(set: WorkoutSet, current: WorkoutExercise, last: WorkoutExercise | null): WorkoutSet | null {
  if (!last) return null;
  if (!isSubSet(set)) return matchingSet(set, current, { ...last, sets: last.sets.filter((other) => !isSubSet(other)) });
  const parent = current.sets.find(({ id }) => id === set.parentSetId);
  const lastParent = parent && !isSubSet(parent) ? lastSet(parent, current, last) : null;
  if (!lastParent) return null;
  const ordinal = subSetOrdinal(set, current.sets);
  const candidates = subSetsOf(lastParent.id, last.sets).filter(
    (other) => subSetKind(other) === subSetKind(set) && subSetOrdinal(other, last.sets) === ordinal,
  );
  for (const side of acceptableSides(set.side)) {
    const match = candidates.find((other) => other.side === side);
    if (match) return match;
  }
  return null;
}

/** The piece after a set, its place among its parent's from 1, and the breath before it. */
export type NextPiece = {
  piece: WorkoutSet;
  ordinal: number;
  /** 0 is none; `null` for partials, a stretch or a hold, which follow the set with no rest. */
  restSeconds: number | null;
};

/** The next row still to log after `setId`, when it is a drop or mini-set. */
export function nextPiece(setId: string, exercise: WorkoutExercise, settings: WorkoutSettings): NextPiece | null {
  const position = exercise.sets.findIndex(({ id }) => id === setId);
  const piece = position < 0 ? undefined : exercise.sets.slice(position + 1).find((set) => set.completedAt == null);
  if (!piece || !isSubSet(piece)) return null;
  const ordinal = subSetOrdinal(piece, exercise.sets);
  if (piece.kind === 'partials' || isTimedKind(piece.kind)) return { piece, ordinal, restSeconds: null };
  const parentKind = exercise.sets.find(({ id }) => id === piece.parentSetId)?.kind ?? 'standard';
  return { piece, ordinal, restSeconds: intraSetRestSeconds(piece.kind === 'standard' ? parentKind : piece.kind, settings) ?? 0 };
}
