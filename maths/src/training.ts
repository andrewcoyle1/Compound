import { type SetKind, type SetSide, pairedSetCount } from './workout.ts';

// A workout as the training rules read it: the session being worked, not the log the coach reads
// (`workout.ts`). Times are epoch milliseconds. Every change returns a new value.

export type TrackingMode = 'weightReps' | 'repsOnly' | 'timeOnly' | 'distanceTime';
export type ExerciseType = 'compoundUpper' | 'compoundLower' | 'isolationUpper' | 'isolationLower' | 'core';
export type WeightUnit = 'kilograms' | 'pounds';
export type DistanceUnit = 'meters' | 'miles';

/** One planned or logged row. `weightKg` is the total, a plate-loaded machine's own weight included. */
export type WorkoutSet = {
  id: string;
  index: number;
  authorId: string;
  reps: number | null;
  weightKg: number | null;
  durationSec: number | null;
  distanceMeters: number | null;
  rpe: number | null;
  side: SetSide | null;
  kind: SetKind;
  /** The set this drop, mini-set or piece belongs to. */
  parentSetId: string | null;
  targetReps: number | null;
  bands: readonly string[] | null;
  weightUnit: WeightUnit | null;
  loadCount: number | null;
  machineBaseKg: number | null;
  isWarmup: boolean;
  completedAt: number | null;
};

const EMPTY_SET: Omit<WorkoutSet, 'id'> = {
  index: 1,
  authorId: '',
  reps: null,
  weightKg: null,
  durationSec: null,
  distanceMeters: null,
  rpe: null,
  side: null,
  kind: 'standard',
  parentSetId: null,
  targetReps: null,
  bands: null,
  weightUnit: null,
  loadCount: null,
  machineBaseKg: null,
  isWarmup: false,
  completedAt: null,
};

/** A set with everything not given left empty. */
export const workoutSet = (set: Partial<WorkoutSet> & { id: string }): WorkoutSet => ({ ...EMPTY_SET, ...set });

/** `failure` was written before `amrap` existed and is read as it. */
export type SetTargetType = SetKind | 'failure';

export const kindOfTarget = (type: SetTargetType): SetKind => (type === 'failure' ? 'amrap' : type);

/** What a template asks of one set. */
export type SetTarget = {
  setType?: SetTargetType | null;
  minReps?: number | null;
  maxReps?: number | null;
  rirTarget?: number | null;
  amrapTargetReps?: number | null;
};

/** A target's own reps in reserve; none left for an AMRAP set without one. */
export function effectiveRirTarget(target: SetTarget | undefined): number | null {
  return target?.rirTarget ?? (kindOfTarget(target?.setType ?? 'standard') === 'amrap' ? 0 : null);
}

export type EquipmentKind =
  | 'loadableBar' | 'plateLoadedMachine' | 'cableMachine' | 'pinLoadedMachine' | 'freeWeight' | 'fixedWeightBar'
  | 'bodyWeight' | 'bands' | 'supportEquipment' | 'accessoryEquipment' | 'loadableAccessoryEquipment';
export type EquipmentRef = { kind: EquipmentKind; id: string };

export type WorkoutExercise = {
  id: string;
  templateId: string;
  name: string;
  trackingMode: TrackingMode;
  index: number;
  imageName: string | null;
  sets: readonly WorkoutSet[];
  setTargets: readonly SetTarget[];
  supersetGroupId: string | null;
  weightUnit: WeightUnit | null;
  loadsPerSet: number | null;
  /** The chosen variation's equipment. */
  resistanceEquipment: readonly EquipmentRef[] | null;
};

const EMPTY_EXERCISE: Omit<WorkoutExercise, 'id' | 'templateId'> = {
  name: '',
  trackingMode: 'weightReps',
  index: 0,
  imageName: null,
  sets: [],
  setTargets: [],
  supersetGroupId: null,
  weightUnit: null,
  loadsPerSet: null,
  resistanceEquipment: null,
};

/** An exercise with everything not given left empty; its template is itself when none is named. */
export const workoutExercise = (exercise: Partial<WorkoutExercise> & { id: string }): WorkoutExercise => ({
  ...EMPTY_EXERCISE,
  templateId: exercise.id,
  ...exercise,
});

export type WorkoutSession = { exercises: readonly WorkoutExercise[]; isDeload?: boolean | null };

/** The settings the rules read. */
export type WorkoutSettings = {
  supersetAutoScroll: boolean;
  exerciseAutoNext: boolean;
  useRestTimers: boolean;
  restAfterLastWarmUp: boolean;
  restBetweenExercises: boolean;
  restBetweenSideSets: boolean;
  supersetTransitionRestSeconds: number | null;
  intraSetRestSeconds: number | null;
  intraSetRestMyoSeconds: number | null;
  intraSetRestPauseSeconds: number | null;
  intraSetRestClusterSeconds: number | null;
  warmUpRestScaling: number;
  betweenExercisesRestScaling: number;
  sideSetRestScaling: number;
  /** `heavy` is for sets of `HEAVY_REP_CEILING` reps or fewer on a multi-joint lift. */
  restDurationsByExerciseType: Readonly<Partial<Record<ExerciseType | 'heavy', number>>>;
  defaultRestDurationSeconds: number;
  setPlanning: boolean | null;
  amrapRaisesTarget: boolean | null;
  amrapAddsWeightAtTarget: number | null;
  amrapAddsWeight: boolean | null;
};

export const DEFAULT_WORKOUT_SETTINGS: Readonly<WorkoutSettings> = {
  supersetAutoScroll: true,
  exerciseAutoNext: true,
  useRestTimers: true,
  restAfterLastWarmUp: true,
  restBetweenExercises: true,
  restBetweenSideSets: false,
  supersetTransitionRestSeconds: null,
  intraSetRestSeconds: null,
  intraSetRestMyoSeconds: null,
  intraSetRestPauseSeconds: null,
  intraSetRestClusterSeconds: null,
  warmUpRestScaling: 0.75,
  betweenExercisesRestScaling: 1,
  sideSetRestScaling: 0.5,
  restDurationsByExerciseType: {},
  defaultRestDurationSeconds: 90,
  setPlanning: null,
  amrapRaisesTarget: null,
  amrapAddsWeightAtTarget: null,
  amrapAddsWeight: null,
};

// MARK: - Sets

export const isSubSet = (set: WorkoutSet): boolean => set.parentSetId != null;

/** A stretch or hold, which is logged as a time. */
export const isTimedKind = (kind: SetKind): boolean => kind === 'stretch' || kind === 'hold';

/** Mini-sets and clusters: rows with a breath between them. */
export const restsWithinTheSet = (kind: SetKind): boolean => kind === 'myo' || kind === 'restPause' || kind === 'cluster';

/** The weight as entered and shown: the total less the machine's own. */
export const loadKg = (set: WorkoutSet): number | null => (set.weightKg == null ? null : set.weightKg - (set.machineBaseKg ?? 0));

/** The marker beside a set number, as in "2L". */
export const sideInitial = (side: SetSide | null): string => (side === 'left' ? 'L' : side === 'right' ? 'R' : '');

/**
 * The sides a row takes last time's figures from, in order: a limb its own side, then a row for both;
 * a row for both takes the left.
 */
export const acceptableSides = (side: SetSide | null): readonly (SetSide | null)[] =>
  side === 'left' || side === 'right' ? [side, 'both', null] : ['both', null, 'left'];

/** The ids of the rows that make up the same set as `setId`: itself, and its other side when it is half of a pair. */
export function pairedSetIds(sets: readonly WorkoutSet[], setId: string): string[] {
  const position = sets.findIndex((set) => set.id === setId);
  const set = sets[position];
  if (!set) return [];
  const after = sets[position + 1];
  if (set.side === 'left' && after?.side === 'right' && !after.isWarmup) return [set.id, after.id];
  const before = sets[position - 1];
  if (set.side === 'right' && before?.side === 'left' && !before.isWarmup) return [before.id, set.id];
  return [set.id];
}

/** Sets fully done, a pair counting once both halves are. */
export function fullyCompletedSetCount(sets: readonly WorkoutSet[]): number {
  const done = new Set(sets.filter((set) => set.completedAt != null).map((set) => set.id));
  return pairedSetCount(sets.filter((set) => pairedSetIds(sets, set.id).every((id) => done.has(id))));
}

const renumbered = (sets: readonly WorkoutSet[]): WorkoutSet[] => sets.map((set, i) => ({ ...set, index: i + 1 }));

/** Each `both` row as a left and a right row, figures and tick copied; the left keeps the row's id. */
export function splittingSides(sets: readonly WorkoutSet[], newId: () => string): WorkoutSet[] {
  return renumbered(
    sets.flatMap((set) =>
      set.side !== 'both'
        ? [set]
        : [
            { ...set, side: 'left' },
            { ...set, id: newId(), side: 'right', targetReps: null, weightUnit: null, loadCount: null, machineBaseKg: null },
          ],
    ),
  );
}

/** Each left/right pair as one `both` row with the left's figures, ticked only when both sides were. */
export function joiningSides(sets: readonly WorkoutSet[]): WorkoutSet[] {
  const joined: WorkoutSet[] = [];
  for (const set of sets) {
    const left = joined.at(-1);
    if (set.side === 'right' && left?.side === 'left' && !left.isWarmup && !set.isWarmup) {
      joined[joined.length - 1] = { ...left, side: 'both', completedAt: set.completedAt == null ? null : left.completedAt };
    } else {
      joined.push(set);
    }
  }
  return renumbered(joined.map((set) => (set.side === null ? set : { ...set, side: 'both' })));
}

// MARK: - Exercises

export const workingSets = (exercise: WorkoutExercise): WorkoutSet[] => exercise.sets.filter((set) => !set.isWarmup);

/** The sides one more set of `exercise` is made of. */
export function sidesPerSet(exercise: WorkoutExercise): readonly (SetSide | null)[] {
  const sides = workingSets(exercise).map((set) => set.side);
  if (sides.includes('left') || sides.includes('right')) return ['left', 'right'];
  return sides.includes('both') ? ['both'] : [null];
}

/** The number `set` is shown as: 1L, 1R and 2L share theirs. */
export function workingSetNumber(set: WorkoutSet, exercise: WorkoutExercise): number {
  const working = workingSets(exercise);
  const position = working.findIndex((candidate) => candidate.id === set.id);
  return pairedSetCount(position < 0 ? working : working.slice(0, position + 1));
}

/**
 * `last`'s row for `set`, a row of `current`: a warm-up by its place among the warm-ups, a working set
 * by its number, then its side.
 */
export function matchingSet(set: WorkoutSet, current: WorkoutExercise, last: WorkoutExercise): WorkoutSet | null {
  if (set.isWarmup) {
    const warmups = (exercise: WorkoutExercise) => exercise.sets.filter((other) => other.isWarmup && other.side === set.side);
    return warmups(last)[warmups(current).findIndex((other) => other.id === set.id)] ?? null;
  }
  const number = workingSetNumber(set, current);
  const candidates = workingSets(last).filter((other) => workingSetNumber(other, last) === number);
  for (const side of acceptableSides(set.side)) {
    const match = candidates.find((other) => other.side === side);
    if (match) return match;
  }
  return null;
}

/** `set` as it is logged, with the unit and how many were lifted. */
export const stampingSet = (set: WorkoutSet, exercise: WorkoutExercise): WorkoutSet => ({
  ...set,
  weightUnit: set.weightUnit ?? exercise.weightUnit,
  loadCount: set.loadCount ?? exercise.loadsPerSet,
});

/**
 * The kind of load the equipment lifts, as a key: a bar or plate machine first, then a stack, a free
 * weight (by id), a fixed bar, body weight and bands; `null` for none of them.
 */
export function loadKind(refs: readonly EquipmentRef[]): string | null {
  const has = (kind: EquipmentKind) => refs.some((ref) => ref.kind === kind);
  if (has('loadableBar')) return 'barAndPlates';
  if (has('plateLoadedMachine')) return 'plateMachine';
  if (has('cableMachine') || has('pinLoadedMachine')) return 'stack';
  const freeWeights = refs.filter((ref) => ref.kind === 'freeWeight');
  const freeWeight = freeWeights.find((ref) => !ref.id.endsWith('plates')) ?? freeWeights[0];
  if (freeWeight) return `freeWeight:${freeWeight.id}`;
  if (has('fixedWeightBar')) return 'fixedBar';
  if (has('bodyWeight')) return 'bodyweight';
  return has('bands') ? 'bands' : null;
}

/** Whether two variations lift the same kind of load; either side unknown matches. */
export function isSameLoad(a: readonly EquipmentRef[] | null | undefined, b: readonly EquipmentRef[] | null | undefined): boolean {
  const left = a ? loadKind(a) : null;
  const right = b ? loadKind(b) : null;
  return left == null || right == null || left === right;
}

// MARK: - Sessions

const appearances = (session: WorkoutSession, templateId: string): WorkoutExercise[] =>
  session.exercises.filter((exercise) => exercise.templateId === templateId).sort((a, b) => a.index - b.index);

/** Which appearance of its template `exercise` is in `session`, from 0. */
export const occurrenceOf = (exercise: WorkoutExercise, session: WorkoutSession): number =>
  Math.max(appearances(session, exercise.templateId).findIndex((other) => other.id === exercise.id), 0);

/** The `occurrence`th appearance of `templateId`, from 0. */
export const exerciseAt = (session: WorkoutSession, templateId: string, occurrence: number): WorkoutExercise | undefined =>
  appearances(session, templateId)[occurrence];

/** The key last time's figures and a suggestion are kept under: `"<templateId>#<occurrence>"`. */
export const historyKeyFor = (templateId: string, occurrence: number): string => `${templateId}#${occurrence}`;

export const historyKey = (exercise: WorkoutExercise, session: WorkoutSession): string =>
  historyKeyFor(exercise.templateId, occurrenceOf(exercise, session));
