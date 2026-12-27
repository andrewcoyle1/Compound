/** What the Live Activity shows of the workout under way (`live_activity_content.dart`), with the names `WorkoutActivityAttributes.ContentState` has. */
import { fullyCompletedSetCount, isSubSet, pairedSetCount, setProblem, sideInitial, subSetKind, subSetsOf } from '@maths';
import type * as rules from '@maths';

import type { ActivitySummary } from '@/data/companion';
import type { WorkoutExercise, WorkoutSession } from '@/models/training';

import { type Surroundings, type Tracker, currentExercise, loadingOf } from './model';
import { rulesExercise } from './rules';
import { activeSeconds, loadKg, sessionSetCount, sessionVolumeKg, sessionWeightUnit } from './stats';

type Sets = readonly rules.WorkoutSet[];
const isOpen = ({ completedAt }: rules.WorkoutSet) => completedAt === null;

/** The exercise asked for while it has a set to log, else the next one that has, else the first. */
export function exerciseWithWorkLeft(from: number, exercises: readonly { sets: Sets }[]): number {
  const hasWorkLeft = (index: number) => exercises[index]!.sets.some(isOpen);
  if (from < 0 || from >= exercises.length) return from;
  const inTurn = exercises.map((_, index) => (from + index) % exercises.length);
  // Past the end it starts over at the first, so what is left comes in the workout's order.
  return inTurn.find(hasWorkLeft) ?? from;
}

/** Sets with drops or mini-sets still to do read as not done, so one counts once its last piece is logged. */
function countingPieces(sets: Sets): Sets {
  const underWay = new Set(sets.filter((set) => isSubSet(set) && isOpen(set)).map(({ parentSetId }) => parentSetId));
  return sets.map((set) => (underWay.has(set.id) ? { ...set, completedAt: null } : set));
}

/** "Warmup 1 of 2" while a warm-up is next, and "Set 1 of 4" once the working sets start. */
function position(sets: Sets, plansSets: boolean) {
  const isWarmup = sets.find(isOpen)?.isWarmup ?? false;
  const group = (plansSets ? countingPieces(sets) : sets).filter((set) => set.isWarmup === isWarmup);
  return { done: fullyCompletedSetCount(group), total: pairedSetCount(group), isWarmup };
}

/** Where a set is among its drops or mini-sets; nothing for a set with none. */
function pieceOf(target: rules.WorkoutSet, sets: Sets) {
  const parentId = target.parentSetId ?? target.id;
  const parent = sets.find(({ id }) => id === parentId);
  const after = subSetsOf(parentId, sets);
  if (!parent || after.length === 0) return undefined;
  const word = isSubSet(target) ? target : after[0]!;
  const isNamed = word.kind === 'partials' || word.kind === 'stretch' || word.kind === 'hold';
  return {
    index: [parent, ...after].findIndex(({ id }) => id === target.id) + 1,
    count: after.length + 1,
    isDrop: subSetKind(word) === 'drop',
    technique: isNamed ? word.kind : undefined,
  };
}

/** The kind of a set, or of the one it is a piece of; nothing for a plain set. */
function kindOf(target: rules.WorkoutSet, sets: Sets) {
  const { kind } = sets.find(({ id }) => id === target.parentSetId) ?? target;
  return kind === 'standard' ? undefined : kind;
}

function lastLogged(exercises: readonly WorkoutExercise[]) {
  return exercises
    .flatMap((exercise, index) => exercise.sets.map((set) => ({ exercise, index, set })))
    .filter(({ set }) => set.completedAt)
    .reduce<{ exercise: WorkoutExercise; index: number; set: WorkoutExercise['sets'][number] } | undefined>(
      (latest, one) => (latest && latest.set.completedAt! >= one.set.completedAt! ? latest : one),
      undefined,
    );
}

/** A bundled picture's name. The extension has no picture of the user's own, and draws a symbol for those. */
const bundledPicture = (name: string | undefined) => (name?.includes('/') ? undefined : name);

export function activityState(tracker: Tracker, surroundings: Surroundings, now: Date) {
  const { session, restEndsAt, pausedAt } = tracker;
  const plansSets = surroundings.settings.setPlanning ?? false;
  const exercises = session.exercises.map(rulesExercise);
  const working = exercises.map(({ sets }) => sets.filter(({ isWarmup }) => !isWarmup));
  const total = working.reduce((sum, sets) => sum + pairedSetCount(sets), 0);
  const done = working.reduce((sum, sets) => sum + fullyCompletedSetCount(plansSets ? countingPieces(sets) : sets), 0);

  const index = exerciseWithWorkLeft(session.exercises.findIndex(({ id }) => id === currentExercise(tracker)?.id), exercises);
  const exercise = session.exercises[index];
  const sets = exercises[index]?.sets ?? [];
  const target = sets.find(isOpen);
  const stored = exercise?.sets.find(({ id }) => id === target?.id);
  const units = exercise && loadingOf(exercise, surroundings).units;
  const place = position(sets, plansSets);
  const piece = plansSets && target ? pieceOf(target, sets) : undefined;
  const all = exercises.flatMap((one) => one.sets);
  const logged = restEndsAt !== undefined && restEndsAt > now.getTime() ? lastLogged(session.exercises) : undefined;

  return {
    isActive: pausedAt === undefined,
    completedSetsCount: done,
    totalSetsCount: total,
    // Each piece of the set under way moves the bar its share of one set.
    progress: total === 0 ? 0 : Math.min(1, (done + (piece ? (piece.index - 1) / piece.count : 0)) / total),
    currentExerciseName: exercise?.name,
    currentExerciseImageName: bundledPicture(exercise?.imageName),
    currentExerciseIndex: Math.max(index, 0),
    totalExercisesCount: exercises.length,
    currentExerciseCompletedSetsCount: place.done,
    currentExerciseTotalSetsCount: place.total,
    targetIsWarmup: place.isWarmup,
    targetSetId: target?.id,
    targetWeightKg: stored && loadKg(stored),
    targetReps: stored?.reps,
    targetDistanceMeters: stored?.distanceMeters,
    targetDurationSec: stored?.durationSec,
    targetSide: (target && !target.isWarmup && sideInitial(target.side)) || undefined,
    targetKind: plansSets && target ? kindOf(target, sets) : undefined,
    targetPiece: piece,
    // The tracker would refuse a set without its figures, so its button is off.
    canComplete: exercise !== undefined && target !== undefined && setProblem(target, exercise.trackingMode, units?.isAssisted) === null,
    weightUnit: units?.weight ?? 'kilograms',
    distanceUnit: units?.distance,
    restEndsAt: restEndsAt === undefined ? undefined : restEndsAt / 1000,
    isAllSetsComplete: all.length > 0 && !all.some(isOpen),
    lastLoggedSetId: logged?.set.id,
    lastLoggedReps: logged?.set.reps,
    lastLoggedWeightKg: logged && loadKg(logged.set),
    lastLoggedWeightUnit: logged && loadingOf(logged.exercise, surroundings).unit,
    restLeadsToNewExercise: logged !== undefined && logged.index !== index,
    isWorkoutEnded: false,
    isProcessingIntent: false,
  };
}

/** What the activity shows for a while once the workout is finished. */
export function activitySummary(session: WorkoutSession): ActivitySummary {
  return {
    durationSeconds: activeSeconds(session),
    completedSetsCount: sessionSetCount(session),
    volumeKg: sessionVolumeKg(session) || undefined,
    weightUnit: sessionWeightUnit(session),
  };
}
