/** Stored workouts as the shared training rules read them, and back (`mapping.dart`). */
import type * as rules from '@maths';

import type { SetTarget, WorkoutExercise, WorkoutSession, WorkoutSet, WorkoutSettings } from '@/models/training';

const sides: readonly string[] = ['left', 'right', 'both'] satisfies rules.SetSide[];
const kinds: readonly string[] = ['standard', 'drop', 'amrap', 'myo', 'restPause', 'cluster', 'partials', 'stretch', 'hold'] satisfies rules.SetKind[];

const sideOf = (side: string | undefined) => (side !== undefined && sides.includes(side) ? (side as rules.SetSide) : null);
const kindOf = (kind: string | undefined) => (kind !== undefined && kinds.includes(kind) ? (kind as rules.SetKind) : 'standard');
const unitOf = (unit: string | undefined): rules.WeightUnit | null => (unit === 'kilograms' || unit === 'pounds' ? unit : null);

export const rulesSet = (set: WorkoutSet): rules.WorkoutSet => ({
  id: set.id,
  index: set.index,
  authorId: set.authorId,
  reps: set.reps ?? null,
  weightKg: set.weightKg ?? null,
  durationSec: set.durationSec ?? null,
  distanceMeters: set.distanceMeters ?? null,
  rpe: set.rpe ?? null,
  side: sideOf(set.side),
  kind: kindOf(set.kind),
  parentSetId: set.parentSetId ?? null,
  targetReps: set.targetReps ?? null,
  bands: set.bands ?? null,
  weightUnit: unitOf(set.weightUnit),
  loadCount: set.loadCount ?? null,
  machineBaseKg: set.machineBaseKg ?? null,
  isWarmup: set.isWarmup,
  completedAt: set.completedAt?.getTime() ?? null,
});

/** Another client's value the rules don't know is kept, unless they changed it. */
const kept = <T>(now: T, before: T | undefined, stored: string | undefined, fresh: string | undefined) => (now === before ? stored : fresh);

/** A set the rules made or changed, as it is stored. `original` is the one it came from; a set without one is made `now`. */
export function storedSet(set: rules.WorkoutSet, original: WorkoutSet | undefined, now: Date): WorkoutSet {
  const before = original && rulesSet(original);
  return {
    id: set.id,
    authorId: set.authorId,
    index: set.index,
    reps: set.reps ?? undefined,
    weightKg: set.weightKg ?? undefined,
    durationSec: set.durationSec ?? undefined,
    distanceMeters: set.distanceMeters ?? undefined,
    rpe: set.rpe ?? undefined,
    side: kept(set.side, before?.side, original?.side, set.side ?? undefined),
    // A standard set's kind is stored as nothing.
    kind: kept(set.kind, before?.kind, original?.kind, set.kind === 'standard' ? undefined : set.kind),
    parentSetId: set.parentSetId ?? undefined,
    targetReps: set.targetReps ?? undefined,
    bands: set.bands ? [...set.bands] : undefined,
    weightUnit: kept(set.weightUnit, before?.weightUnit, original?.weightUnit, set.weightUnit ?? undefined),
    loadCount: set.loadCount ?? undefined,
    machineBaseKg: set.machineBaseKg ?? undefined,
    // The rules have no levels: the stored set keeps its own.
    level: original?.level,
    isWarmup: set.isWarmup,
    completedAt: set.completedAt === null ? undefined : new Date(set.completedAt),
    dateCreated: original?.dateCreated ?? now,
  };
}

/** Sets from the rules as they are stored, each matched by id to the one it came from. */
export function storedSets(sets: readonly rules.WorkoutSet[], originals: readonly WorkoutSet[], now: Date): WorkoutSet[] {
  const byId = new Map(originals.map((set) => [set.id, set]));
  return sets.map((set) => storedSet(set, byId.get(set.id), now));
}

export const rulesTarget = ({ setType, minReps, maxReps, rirTarget, amrapTargetReps }: SetTarget): rules.SetTarget => ({
  setType, minReps, maxReps, rirTarget, amrapTargetReps,
});

/** The equipment an exercise is done on. */
export const activeVariation = ({ equipmentVariations, chosenVariationId }: WorkoutExercise) =>
  equipmentVariations.find(({ id }) => id === chosenVariationId) ?? equipmentVariations[0];

export const rulesExercise = (exercise: WorkoutExercise): rules.WorkoutExercise => ({
  id: exercise.id,
  templateId: exercise.templateId,
  name: exercise.name,
  trackingMode: exercise.trackingMode,
  index: exercise.index,
  imageName: exercise.imageName ?? null,
  sets: exercise.sets.map(rulesSet),
  setTargets: exercise.setTargets.map(rulesTarget),
  supersetGroupId: exercise.supersetGroupId ?? null,
  weightUnit: exercise.weightUnit ?? null,
  loadsPerSet: exercise.loadsPerSet ?? null,
  resistanceEquipment: activeVariation(exercise)?.resistanceEquipment ?? null,
});

export const rulesSession = ({ exercises, isDeload }: WorkoutSession): rules.WorkoutSession => ({ exercises: exercises.map(rulesExercise), isDeload });

export const rulesSettings = (settings: WorkoutSettings): rules.WorkoutSettings => ({
  ...settings,
  supersetTransitionRestSeconds: settings.supersetTransitionRestSeconds ?? null,
  intraSetRestSeconds: settings.intraSetRestSeconds ?? null,
  intraSetRestMyoSeconds: settings.intraSetRestMyoSeconds ?? null,
  intraSetRestPauseSeconds: settings.intraSetRestPauseSeconds ?? null,
  intraSetRestClusterSeconds: settings.intraSetRestClusterSeconds ?? null,
  setPlanning: settings.setPlanning ?? null,
  amrapRaisesTarget: settings.amrapRaisesTarget ?? null,
  amrapAddsWeightAtTarget: settings.amrapAddsWeightAtTarget ?? null,
  amrapAddsWeight: settings.amrapAddsWeight ?? null,
});

/** Which time this exercise comes up in the workout, from 0. */
export function occurrenceOf(exercise: Pick<WorkoutExercise, 'id' | 'templateId'>, { exercises }: Pick<WorkoutSession, 'exercises'>): number {
  const same = exercises.filter(({ templateId }) => templateId === exercise.templateId).sort((a, b) => a.index - b.index);
  return Math.max(same.findIndex(({ id }) => id === exercise.id), 0);
}

export const exerciseAt = ({ exercises }: Pick<WorkoutSession, 'exercises'>, templateId: string, occurrence: number) =>
  exercises.filter((exercise) => exercise.templateId === templateId).sort((a, b) => a.index - b.index)[occurrence];
