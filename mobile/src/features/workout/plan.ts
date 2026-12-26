/** Building the workout a plan starts, an empty one, and the exercises one gains on the way (`session_builder.dart`). */
import {
  type SessionPrefill, type WeightRounding, deloadSession, effectiveRirTarget, generateWarmUps, isSameLoad, kindOfTarget, pairedSetCount, plannedDropWeightKg,
  prefillWorkingSets, rpeFromRir, sidesPerSet, splittingSides,
} from '@maths';

import { targetsIn } from '@/features/library/workouts';
import type { GymProfile } from '@/models/gym';
import type { Exercise, SetTarget, WorkoutExercise, WorkoutSession, WorkoutSet, WorkoutSettings, WorkoutTemplate, WorkoutTemplateExercise } from '@/models/training';

import { lastOfPlan, suggestionsFor } from './history';
import {
  type UnitPreference, chooseVariation, isPerSide, loadsPerSet, machineBaseKg, roundingFor, trackingModeOf, weightUnitFor, withMachineBase,
} from './load';
import { sessionPicture } from './pictures';
import { activeVariation, exerciseAt, rulesExercise, rulesSession, rulesSet, rulesTarget, storedSets } from './rules';

/** Who a workout is for, and when and with which ids it is made. */
export type Making = { uid: string; now: Date; newId: () => string };

/** What a workout is planned from. */
export type Planning = {
  /** Every exercise as it is now. A plan keeps the copy taken when it was made. */
  library: readonly Exercise[];
  sessions: readonly WorkoutSession[];
  settings: WorkoutSettings;
  gyms: readonly GymProfile[];
  favoriteGymId?: string;
  unitsFor: (exerciseId: string) => UnitPreference;
};

/** The day of a program a workout is, its microcycle counted from 1. One opened from the library has no microcycle. */
export type ProgramDay = { mesocycleId: string; microcycle?: number; isDeload: boolean };

const blankSet = ({ uid, now, newId }: Making, index: number, fields: Partial<WorkoutSet> = {}): WorkoutSet => ({
  id: newId(), authorId: uid, index, isWarmup: false, dateCreated: now,
  reps: undefined, weightKg: undefined, durationSec: undefined, distanceMeters: undefined, rpe: undefined, side: undefined, kind: undefined, parentSetId: undefined,
  targetReps: undefined, bands: undefined, weightUnit: undefined, loadCount: undefined, machineBaseKg: undefined, completedAt: undefined,
  ...fields,
});

const renumbered = (sets: readonly WorkoutSet[]) => sets.map((set, position) => ({ ...set, index: position + 1 }));

/** Empty sets, each of the kind its target asks for and starting at the effort it aims for. */
export function emptySets(count: number, { targets = [], perSide }: { targets?: readonly SetTarget[]; perSide: boolean }, making: Making): WorkoutSet[] {
  return Array.from({ length: Math.max(count, 1) }, (_, i) => {
    const target = targets[i] && rulesTarget(targets[i]);
    const rir = target ? effectiveRirTarget(target) : null;
    const kind = kindOfTarget(target?.setType ?? 'standard');
    return blankSet(making, i + 1, { rpe: rir === null ? undefined : rpeFromRir(rir), side: perSide ? 'both' : undefined, kind: kind === 'standard' ? undefined : kind });
  });
}

/** A drop's step when the plan doesn't say. */
const defaultDropPercent = 20;

/** What the plan lays on a set: its drops, mini-sets, or the partials, stretch or hold that end it. */
function planned(set: WorkoutSet, target: SetTarget, rounding: WeightRounding, making: Making): WorkoutSet[] {
  const piece = (fields: Partial<WorkoutSet>) => blankSet(making, set.index, { side: set.side, parentSetId: set.id, ...fields });
  const { weightKg } = set;
  switch (target.setType) {
    case 'standard':
      return [set];
    case 'failure':
    case 'amrap':
      return [{ ...set, targetReps: set.targetReps ?? target.amrapTargetReps }];
    case 'drop': {
      const drops: WorkoutSet[] = [];
      for (let i = 0; i < (target.dropCount ?? 0); i++) {
        const above = (drops.at(-1) ?? set).weightKg ?? null;
        drops.push(piece({ kind: 'drop', weightKg: plannedDropWeightKg(above, target.dropStepPercent ?? defaultDropPercent, rounding) ?? undefined, reps: target.dropReps }));
      }
      return [set, ...drops];
    }
    case 'myo':
    case 'restPause':
    case 'cluster':
      return [set, ...Array.from({ length: Math.max(target.miniSetCount ?? 0, 0) }, () => piece({ weightKg }))];
    case 'partials':
      return [set, piece({ kind: 'partials', weightKg, reps: target.partialReps })];
    case 'stretch':
      return [set, piece({ kind: 'stretch', durationSec: target.holdSeconds })];
    case 'hold':
      return [set, piece({ kind: 'hold', weightKg, durationSec: target.holdSeconds })];
  }
}

const occurrenceAt = (exercises: readonly WorkoutTemplateExercise[], index: number) =>
  exercises.slice(0, index).filter(({ exercise }) => exercise.id === exercises[index]!.exercise.id).length;

/** What each exercise of a plan starts on: its equipment, unit, targets and last time. */
function loads(plan: WorkoutTemplate, last: WorkoutSession | undefined, gym: GymProfile | undefined, microcycle: number | undefined, unitsFor: Planning['unitsFor']) {
  return plan.exercises.map((planned, index) => {
    const { exercise } = planned;
    const occurrence = occurrenceAt(plan.exercises, index);
    const lastTime = last && exerciseAt(last, exercise.id, occurrence);
    const chosenVariationId = chooseVariation(exercise, { gym, last: lastTime, lastGymId: last?.gymProfileId });
    const refs = exercise.equipmentVariations.find(({ id }) => id === chosenVariationId)?.resistanceEquipment;
    return { planned, exercise, occurrence, lastTime, chosenVariationId, refs, weightUnit: weightUnitFor(unitsFor(exercise.id), refs, gym), setTargets: targetsIn(planned, microcycle) };
  });
}

/** The gym a plan is done at: its own, else the user's favorite. */
export const gymFor = ({ gymProfileId }: Pick<WorkoutTemplate, 'gymProfileId'>, { gyms, favoriteGymId }: Pick<Planning, 'gyms' | 'favoriteGymId'>) =>
  gyms.find(({ id }) => id === gymProfileId) ?? gyms.find(({ id }) => id === favoriteGymId);

/** The workout a plan starts, filled in as the user's settings ask. */
export function plannedSession(template: WorkoutTemplate, planning: Planning, making: Making, day?: ProgramDay): WorkoutSession {
  const { uid, now, newId } = making;
  const { library, sessions, settings, unitsFor } = planning;
  const current = new Map(library.map((exercise) => [exercise.id, exercise]));
  const plan = { ...template, exercises: template.exercises.map((one) => ({ ...one, exercise: current.get(one.exercise.id) ?? one.exercise })) };
  const gym = gymFor(plan, planning);
  const last = lastOfPlan(sessions, plan.workoutId);
  const starts = loads(plan, last, gym, day?.microcycle, unitsFor);
  const fill = settings.smartProgressionInitialLogFill;
  const prefill: SessionPrefill =
    fill !== 'smartProgression'
      ? fill
      : {
          suggestions: suggestionsFor(
            starts.map(({ exercise, setTargets, refs, occurrence, weightUnit }) => ({
              exercise, exerciseId: exercise.id, trackingMode: trackingModeOf(exercise), setTargets, refs, occurrence, rounding: roundingFor(refs, exercise, gym, weightUnit),
            })),
            { sessions, settings, workoutTemplateId: plan.workoutId, mesocycleId: day?.mesocycleId },
          ),
        };

  const exercises = starts.map((start, index): WorkoutExercise => {
    const { exercise, setTargets, refs, weightUnit, lastTime } = start;
    const rounding = roundingFor(refs, exercise, gym, weightUnit);
    // Last time speaks for this time only on the same kind of load.
    const lastSets = lastTime && isSameLoad(activeVariation(lastTime)?.resistanceEquipment, refs) ? lastTime.sets : undefined;
    const empty = emptySets(setTargets.length, { targets: setTargets, perSide: isPerSide(exercise) }, making);
    const filled = storedSets(
      prefillWorkingSets(empty.map(rulesSet), {
        prefill, templateId: exercise.id, occurrence: start.occurrence, previousSets: lastSets?.map(rulesSet) ?? null, round: rounding.round,
      }),
      empty,
      now,
    );
    const working = settings.setPlanning ? filled.flatMap((set, i) => (setTargets[i] ? planned(set, setTargets[i], rounding, making) : [set])) : filled;
    const lastWorking = lastSets?.find((set) => !set.isWarmup) ?? lastSets?.at(-1);
    const warmUps = generateWarmUps({
      trackingMode: trackingModeOf(exercise),
      workingWeightKg: working[0]?.weightKg ?? lastWorking?.weightKg ?? null,
      workingReps: working[0]?.reps ?? lastWorking?.reps ?? null,
      setTargets: setTargets.map(rulesTarget),
      newId,
      authorId: uid,
      exerciseType: exercise.type,
      round: rounding.round,
      count: start.planned.warmupSetCount,
    });
    return withMachineBase({
      ...newExercise(exercise, index + 1, making),
      sets: renumbered([...storedSets(warmUps, [], now), ...working]),
      setTargets,
      chosenVariationId: start.chosenVariationId,
      supersetGroupId: start.planned.supersetGroupId,
      planNotes: start.planned.notes,
      planSlotId: start.planned.id,
      restSeconds: start.planned.restSeconds,
      linkUrl: start.planned.linkUrl,
      substituteExerciseIds: start.planned.substituteExerciseIds,
      weightUnit,
      machineBaseKg: machineBaseKg(refs, gym),
    });
  });

  const session: WorkoutSession = {
    ...emptySession(plan.name, making), workoutTemplateId: plan.workoutId, mesocycleId: day?.mesocycleId, exercises, gymProfileId: gym?.id,
  };
  return day?.isDeload ? deloaded(session, library, gym, now) : session;
}

/** A deload week's workout: about half the working sets, each a tenth lighter on what the gym has. */
export function deloaded(session: WorkoutSession, library: readonly Exercise[], gym: GymProfile | undefined, now: Date): WorkoutSession {
  const stored = new Map(session.exercises.map((exercise) => [exercise.id, exercise]));
  const { exercises } = deloadSession(rulesSession(session), ({ id, templateId }) => {
    const exercise = stored.get(id)!;
    return roundingFor(activeVariation(exercise)?.resistanceEquipment, library.find((one) => one.id === templateId), gym, exercise.weightUnit).round;
  });
  return {
    ...session,
    isDeload: true,
    exercises: exercises.map(({ id, sets }) => ({ ...stored.get(id)!, sets: storedSets(sets, stored.get(id)!.sets, now) })),
  };
}

/** A workout with nothing in it. An empty one is called "Workout" in every language, as the other clients save it. */
export const emptySession = (name: string, { uid, now, newId }: Making): WorkoutSession => ({
  id: newId(), authorId: uid, name, dateCreated: now, dateModified: now, exercises: [], isRestDay: false, likedByUserIds: [],
  workoutTemplateId: undefined, mesocycleId: undefined, endedAt: undefined, notes: undefined, deletedAt: undefined, weekStreakCount: undefined, pausedSeconds: undefined,
  stravaActivityId: undefined, gymProfileId: undefined, isDeload: undefined, hidden: undefined,
});

const newExercise = (exercise: Exercise, index: number, { uid, newId }: Making): WorkoutExercise => ({
  id: newId(), authorId: uid, templateId: exercise.id, name: exercise.name, trackingMode: trackingModeOf(exercise), index, imageName: sessionPicture(exercise),
  sets: [], setTargets: [], equipmentVariations: exercise.equipmentVariations, substituteExerciseIds: [], loadsPerSet: loadsPerSet(exercise),
  notes: undefined, chosenVariationId: undefined, supersetGroupId: undefined, planNotes: undefined, planSlotId: undefined, restSeconds: undefined, linkUrl: undefined,
  weightUnit: undefined, machineBaseKg: undefined,
});

/** The sets a swapped-in exercise has when none were left to do. */
const defaultSetCount = 3;
/** What an exercise with no plan aims for. */
const defaultTarget = (id: string): SetTarget => ({
  id, setNumber: 1, minReps: 8, maxReps: 12, setType: 'standard',
  rirTarget: undefined, dropCount: undefined, dropStepPercent: undefined, dropReps: undefined, miniSetCount: undefined, amrapTargetReps: undefined, partialReps: undefined,
  holdSeconds: undefined,
});

/** An exercise on the equipment and unit the gym gives it. */
function onEquipment(session: WorkoutExercise, exercise: Exercise, gym: GymProfile | undefined, units: UnitPreference): WorkoutExercise {
  const chosenVariationId = chooseVariation(exercise, { gym });
  const refs = exercise.equipmentVariations.find(({ id }) => id === chosenVariationId)?.resistanceEquipment;
  return withMachineBase({ ...session, chosenVariationId, weightUnit: weightUnitFor(units, refs, gym), machineBaseKg: machineBaseKg(refs, gym) });
}

/** An exercise added to a workout under way, with one set. */
export function addedExercise(exercise: Exercise, index: number, { gym, units }: { gym?: GymProfile; units: UnitPreference }, making: Making): WorkoutExercise {
  const setTargets = [defaultTarget(making.newId())];
  const sets = emptySets(1, { targets: setTargets, perSide: isPerSide(exercise) }, making);
  return onEquipment({ ...newExercise(exercise, index, making), sets, setTargets }, exercise, gym, units);
}

/** One more set, or two rows when the sides are logged apart, starting from the last on its side. */
export function withAnotherSet(exercise: WorkoutExercise, making: Making): WorkoutExercise {
  const own = exercise.sets.filter(({ parentSetId }) => !parentSetId);
  const next = Math.max(0, ...exercise.sets.map(({ index }) => index)) + 1;
  const added = sidesPerSet(rulesExercise(exercise)).map((side, i) => {
    const last = own.findLast((set) => side === null || set.side === side) ?? own.at(-1);
    return blankSet(making, next + i, {
      reps: last?.reps, weightKg: last?.weightKg, durationSec: last?.durationSec, distanceMeters: last?.distanceMeters, rpe: last?.rpe, side: side ?? undefined, bands: last?.bands,
    });
  });
  return withMachineBase({ ...exercise, sets: [...exercise.sets, ...added] });
}

/**
 * `old` swapped for `replacement`: what was logged stays where it was done, out of any superset, and the
 * replacement takes the sets still open, with their targets and the plan's notes.
 */
export function swapped(old: WorkoutExercise, replacement: Exercise, { gym, units }: { gym?: GymProfile; units: UnitPreference }, making: Making): WorkoutExercise[] {
  const logged = old.sets.filter(({ completedAt }) => completedAt);
  const asRules = rulesExercise(old);
  const open = pairedSetCount(asRules.sets.filter((set) => set.completedAt === null && !set.isWarmup));
  const loggedCount = pairedSetCount(asRules.sets.filter((set) => set.completedAt !== null && !set.isWarmup));
  const isSplit = asRules.sets.some(({ side }) => side === 'left' || side === 'right');
  const perSide = isPerSide(replacement);
  const empty = emptySets(open || defaultSetCount, { perSide }, making);
  const sets = perSide && isSplit ? storedSets(splittingSides(empty.map(rulesSet), making.newId), empty, making.now) : empty;
  const targets = old.setTargets.filter(({ setNumber }) => setNumber > loggedCount).map((target) => ({ ...target, setNumber: target.setNumber - loggedCount }));
  const fresh = onEquipment(
    {
      ...newExercise(replacement, old.index, making),
      ...(logged.length === 0 ? { id: old.id } : {}),
      sets,
      setTargets: targets.length > 0 ? targets : [defaultTarget(making.newId())],
      supersetGroupId: old.supersetGroupId,
      planNotes: old.planNotes,
      planSlotId: old.planSlotId,
      restSeconds: old.restSeconds,
      linkUrl: old.linkUrl,
      substituteExerciseIds: old.substituteExerciseIds,
    },
    replacement,
    gym,
    units,
  );
  return logged.length === 0 ? [fresh] : [{ ...old, sets: logged, supersetGroupId: undefined }, fresh];
}

/** Whether sets of the one can be the other's: measured the same way, and on both sides or not alike. */
export const measuresAlike = (old: WorkoutExercise, replacement: Exercise) =>
  old.trackingMode === trackingModeOf(replacement) && old.sets.some(({ isWarmup, side }) => !isWarmup && side !== undefined) === isPerSide(replacement);

/**
 * `old` corrected to `replacement` in a finished workout. Its logged sets stay when `keepsLogged`, with an empty one for each that
 * was open; with none kept it starts over. Its place, superset and notes stay, and the targets start over.
 */
export function swappedInPlace(
  old: WorkoutExercise,
  replacement: Exercise,
  { gym, units, keepsLogged }: { gym?: GymProfile; units: UnitPreference; keepsLogged: boolean },
  making: Making,
): WorkoutExercise {
  const kept = keepsLogged ? old.sets.filter(({ completedAt }) => completedAt) : [];
  const own = rulesExercise(old).sets;
  const open = pairedSetCount(own.filter((set) => set.completedAt === null && !set.isWarmup));
  const count = kept.length === 0 ? defaultSetCount : open;
  const empty = count > 0 ? emptySets(count, { perSide: isPerSide(replacement) }, making) : [];
  const isSplit = own.some(({ side }) => side === 'left' || side === 'right');
  const fresh = kept.length > 0 && isSplit ? storedSets(splittingSides(empty.map(rulesSet), making.newId), empty, making.now) : empty;
  const { id, index, notes, supersetGroupId, planNotes, planSlotId, restSeconds, linkUrl, substituteExerciseIds } = old;
  return onEquipment(
    {
      ...newExercise(replacement, index, making),
      id, notes, supersetGroupId, planNotes, planSlotId, restSeconds, linkUrl, substituteExerciseIds,
      sets: renumbered([...kept, ...fresh]),
      setTargets: [defaultTarget(making.newId())],
    },
    replacement,
    gym,
    units,
  );
}
