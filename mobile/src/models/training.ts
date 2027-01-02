import {
  type Codec, type Stored, type Value, boolean, date, double, int, lenient, list, lossyList, map, model, named, oneOf, omitEmpty, openOneOf, optional, record, string, withDefault,
} from './codec';

/** Workouts, exercises and programs (`workout_*.dart`, `exercise_*.dart` and the cycles in `compound_models`). */

export const trackingMode = oneOf(['weightReps', 'repsOnly', 'timeOnly', 'distanceTime']);
export const setSide = oneOf(['left', 'right', 'both']);
export const setKind = oneOf(['standard', 'drop', 'amrap', 'myo', 'restPause', 'cluster', 'partials', 'stretch', 'hold']);
export const exerciseWeightUnit = oneOf(['kilograms', 'pounds']);
export const equipmentKind = oneOf([
  'freeWeight', 'loadableBar', 'fixedWeightBar', 'bands', 'bodyWeight', 'supportEquipment', 'accessoryEquipment', 'loadableAccessoryEquipment', 'cableMachine',
  'plateLoadedMachine', 'pinLoadedMachine',
]);
export const setTargetSetType = oneOf(['standard', 'drop', 'myo', 'failure', 'amrap', 'restPause', 'cluster', 'partials', 'stretch', 'hold']);
export const deloadType = oneOf(['none', 'start', 'end']);
export const macrocycleStatus = oneOf(['notStarted', 'active', 'completed', 'ended']);
export const muscle = oneOf([
  'triceps', 'upperTraps', 'obliques', 'neck', 'lats', 'forearms', 'sideDelts', 'rearDelts', 'frontDelts', 'chest', 'biceps', 'upperBack', 'lowerBack', 'abs',
  'serratus', 'quads', 'hamstrings', 'glutes', 'calves', 'abductors', 'adductors', 'tibialis',
]);
export const muscleTargetType = oneOf(['primary', 'secondary']);
export const trackableExerciseMetric = oneOf([
  'reps', 'repsPerSide', 'weight', 'weightPerSide', 'weightPerSidePersistent', 'weightPerSideAssistance', 'duration', 'durationPerSide', 'distanceShort',
  'distanceShortPerSide', 'distanceLong',
]);
export const exerciseType = oneOf(['compoundUpper', 'compoundLower', 'isolationUpper', 'isolationLower', 'core']);
export const laterality = oneOf(['bilateral', 'unilateral', 'assymetrical', 'unilateralBilateral']);
/** `anyWorkout` is the same workout in any mesocycle; `workoutsInProgram` the same workout in this one. */
export const previousWorkoutReference = oneOf(['anyExercise', 'anyWorkout', 'workoutsInProgram']);
export const initialLogFill = oneOf(['smartProgression', 'previousValues', 'empty']);
export const progressionAdjustmentMode = oneOf(['weightFirst', 'repsFirst']);

export type EquipmentKind = Value<typeof equipmentKind>;
export type ExerciseType = Value<typeof exerciseType>;
export type Laterality = Value<typeof laterality>;
export type TrackableMetric = Value<typeof trackableExerciseMetric>;
export type Muscle = Value<typeof muscle>;
export type MuscleTargetType = Value<typeof muscleTargetType>;

export const equipmentRef = model({ kind: equipmentKind, id: string });
export type EquipmentRef = Value<typeof equipmentRef>;

export const equipmentVariation = model({
  id: string,
  resistanceEquipment: lossyList(equipmentRef),
  supportEquipment: lossyList(equipmentRef),
});

const setTypeByOldName: Record<string, Value<typeof setTargetSetType>> = { 'Drop Set': 'drop', 'Myo Set': 'myo', 'Failure Set': 'failure' };

/** A string; older documents hold an object. An unknown type is a standard set, but a missing one fails. */
const storedSetType: Codec<Value<typeof setTargetSetType>> = {
  decode(value) {
    if (value === undefined) throw new TypeError('Expected a set type');
    const read = lenient(setTargetSetType);
    const old = lenient(map).decode(value);
    return read.decode(value) ?? (old && (read.decode(old['rawValue']) ?? setTypeByOldName[String(old['name'])])) ?? 'standard';
  },
  encode: (value) => value,
};

export const setTarget = model({
  id: string,
  setNumber: int,
  minReps: optional(int),
  maxReps: optional(int),
  rirTarget: optional(int),
  setType: storedSetType,
  dropCount: optional(int),
  dropStepPercent: optional(int),
  dropReps: optional(int),
  miniSetCount: optional(int),
  amrapTargetReps: optional(int),
  partialReps: optional(int),
  holdSeconds: optional(int),
});

export const workoutSet = model({
  id: string,
  authorId: string,
  index: int,
  reps: optional(int),
  weightKg: optional(double),
  durationSec: optional(int),
  distanceMeters: optional(double),
  rpe: optional(double),
  side: optional(openOneOf(setSide.values)),
  /** Missing or unknown is a standard set. */
  kind: optional(openOneOf(setKind.values)),
  parentSetId: optional(string),
  targetReps: optional(int),
  bands: lenient(list(string)),
  weightUnit: lenient(openOneOf(exerciseWeightUnit.values)),
  loadCount: lenient(int),
  machineBaseKg: lenient(double),
  level: lenient(int),
  isWarmup: named('isWarmup', boolean),
  completedAt: optional(date),
  dateCreated: date,
});

export const workoutExercise = model({
  id: string,
  authorId: string,
  templateId: string,
  name: string,
  trackingMode,
  index: int,
  notes: optional(string),
  imageName: optional(string),
  sets: list(workoutSet),
  setTargets: withDefault(list(setTarget), []),
  chosenVariationId: optional(string),
  equipmentVariations: lossyList(equipmentVariation),
  supersetGroupId: optional(string),
  planNotes: optional(string),
  planSlotId: optional(string),
  restSeconds: optional(int),
  linkUrl: optional(string),
  substituteExerciseIds: omitEmpty(list(string)),
  weightUnit: lenient(exerciseWeightUnit),
  loadsPerSet: lenient(int),
  machineBaseKg: lenient(double),
  levels: lenient(int),
});

/** `workout_sessions/{id}` */
export const workoutSession = model({
  id: string,
  authorId: string,
  name: string,
  workoutTemplateId: optional(string),
  mesocycleId: optional(string),
  dateCreated: date,
  dateModified: date,
  endedAt: optional(date),
  notes: optional(string),
  exercises: list(workoutExercise),
  deletedAt: optional(date),
  isRestDay: boolean,
  likedByUserIds: list(string),
  weekStreakCount: optional(int),
  pausedSeconds: optional(double),
  stravaActivityId: optional(int),
  gymProfileId: optional(string),
  isDeload: optional(boolean),
  isShort: optional(boolean),
  isKeptPrivate: optional(boolean),
  hidden: optional(boolean),
});

/** One unknown muscle or target empties the map, as in Swift. */
const muscleGroups: Codec<Partial<Record<Muscle, MuscleTargetType>>> = lenient(
  {
    decode: (value) => Object.fromEntries(Object.entries(map.decode(value)).map(([key, target]) => [muscle.decode(key), muscleTargetType.decode(target)])),
    encode: (value) => ({ ...value }),
  },
  {},
);

export const exercise = model(
  {
    id: string,
    authorId: lenient(string, ''),
    name: string,
    description: lenient(string),
    imageUrl: lenient(string),
    trackableMetrics: lossyList(trackableExerciseMetric),
    type: lenient(exerciseType),
    laterality: lenient(laterality),
    muscleGroups,
    isBodyweight: lenient(boolean, false),
    equipmentVariations: lossyList(equipmentVariation),
    rangeOfMotion: lenient(int, 0),
    stability: lenient(int, 0),
    bodyWeightContribution: lenient(int, 0),
    alternateNames: lenient(list(string), []),
    isSystemExercise: lenient(boolean, false),
    dateCreated: date,
    dateModified: date,
    clickCount: lenient(int),
    bookmarkCount: lenient(int),
    favouriteCount: lenient(int),
  },
  {
    upgrade(stored: Stored) {
      const created = lenient(date, new Date(0)).decode(stored['date_created']);
      return { ...stored, date_created: created, date_modified: lenient(date, created).decode(stored['date_modified']) };
    },
  },
);

export const exerciseSettings = model({
  id: string,
  authorId: string,
  note: optional(string),
  restDurationOverride: optional(int),
});

const microcycleSetTargets = model({ fromMicrocycle: int, setTargets: list(setTarget) });

export const workoutTemplateExercise = model({
  id: string,
  exercise,
  setTargets: list(setTarget),
  setRestTimers: boolean,
  notes: optional(string),
  warmupSetCount: optional(int),
  restSeconds: optional(int),
  substituteExerciseIds: omitEmpty(list(string)),
  supersetGroupId: optional(string),
  linkUrl: optional(string),
  setTargetsByMicrocycle: omitEmpty(list(microcycleSetTargets)),
});

export const workoutTemplate = model({
  workoutId: string,
  authorId: string,
  name: string,
  description: optional(string),
  gymProfileId: optional(string),
  imageUrl: optional(string),
  dateCreated: date,
  dateModified: date,
  exercises: list(workoutTemplateExercise),
});

export const mesocycle = model({
  id: string,
  authorId: string,
  name: string,
  icon: string,
  colour: string,
  numMicrocycles: int,
  deload: deloadType,
  periodisation: boolean,
  workoutTemplates: list(workoutTemplate),
  dateCreated: date,
  dateModified: date,
});

const cycleSkip = model({ mesocycleIndex: int, cycleIndex: int, position: int, templateId: string, date });

const finishedRound = model({ planned: int, done: int, skipped: int, sets: int });

/** A block as it was when it ended. Written by the SwiftUI app, and kept as it is here. */
const finishedBlock = model({
  mesocycleId: string,
  name: string,
  iteration: int,
  startedAt: date,
  endedAt: date,
  rounds: list(finishedRound),
});

export const macrocycle = model({
  id: string,
  authorId: string,
  name: string,
  mesocycleIds: list(string),
  status: macrocycleStatus,
  mesocycleIndex: int,
  mesocycleStartedAt: date,
  startMicrocycleIndex: optional(int),
  skips: list(cycleSkip),
  iteration: int,
  finishedBlocks: optional(list(finishedBlock)),
  dateCreated: date,
  dateModified: date,
});

export const workoutSettings = model({
  id: string,
  authorId: string,
  previousWorkoutReference,
  propagateChanges: boolean,
  rirTracking: boolean,
  supersetAutoScroll: boolean,
  exerciseAutoNext: boolean,
  keepAlive: boolean,
  showWorkoutTimer: boolean,
  showBodyweightContribution: boolean,
  showOnLockScreen: optional(boolean),
  setPlanning: optional(boolean),
  addSmartWarmUps: boolean,
  smartProgressionApplyInSession: boolean,
  smartProgressionInitialLogFill: initialLogFill,
  smartProgressionAdjustmentMode: progressionAdjustmentMode,
  amrapRaisesTarget: optional(boolean),
  amrapAddsWeightAtTarget: optional(int),
  amrapAddsWeight: optional(boolean),
  useRestTimers: boolean,
  restAfterLastWarmUp: boolean,
  restBetweenExercises: boolean,
  restBetweenSideSets: boolean,
  supersetTransitionRestSeconds: optional(int),
  intraSetRestSeconds: optional(int),
  intraSetRestMyoSeconds: optional(int),
  intraSetRestPauseSeconds: optional(int),
  intraSetRestClusterSeconds: optional(int),
  restTimerPlaySound: boolean,
  restTimerVibrate: boolean,
  warmUpRestScaling: double,
  betweenExercisesRestScaling: double,
  sideSetRestScaling: double,
  restDurationsByExerciseType: record(int),
  defaultRestDurationSeconds: int,
});

/** Kept apart from the workout by the SwiftUI app, so its readers can't get them. This app doesn't read or write it. */
export const workoutNotes = model({
  sessionId: string,
  authorId: string,
  notes: optional(string),
  exerciseNotes: optional(record(string)),
  dateModified: date,
});

/** Imported by the backend; the app only reads it, and shows it on the owner's own screens only. */
export const stravaImportedActivity = model({
  id: string,
  name: string,
  sportType: string,
  startDate: date,
  elapsedTime: int,
  movingTime: int,
  distance: double,
  totalElevationGain: optional(double),
  averageHeartrate: optional(double),
});

export type SetTarget = Value<typeof setTarget>;
export type WorkoutSet = Value<typeof workoutSet>;
export type WorkoutExercise = Value<typeof workoutExercise>;
export type WorkoutSession = Value<typeof workoutSession>;
export type Exercise = Value<typeof exercise>;
export type WorkoutTemplateExercise = Value<typeof workoutTemplateExercise>;
export type WorkoutTemplate = Value<typeof workoutTemplate>;
export type Mesocycle = Value<typeof mesocycle>;
export type Macrocycle = Value<typeof macrocycle>;
export type ExerciseSettings = Value<typeof exerciseSettings>;
export type WorkoutSettings = Value<typeof workoutSettings>;
export type StravaImportedActivity = Value<typeof stravaImportedActivity>;
