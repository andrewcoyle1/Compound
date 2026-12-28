/** How a finished workout reads: its highlights, its exercises and its sets (`workout_text.dart`). */
import { weekStartOf } from '@maths';

import { dayKeyOf } from '@/day';
import { asWeightUnit, exerciseWeightUnit, isFinishedWorkout, loadKg, loggedSets, sessionWeightUnit, setCount, volumeKg } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';

/** The finished workouts, newest first. The stored ones also hold rest days, deleted ones and the one under way. */
export const finishedWorkouts = (sessions: readonly WorkoutSession[]) =>
  sessions.filter(isFinishedWorkout).sort((a, b) => b.dateCreated.getTime() - a.dateCreated.getTime());

/** Exercises with something logged: what a summary lists. */
export const doneExercises = ({ exercises }: WorkoutSession) => exercises.filter((exercise) => loggedSets(exercise).length > 0);

/** Which of its author's workouts in its week this one was, counting from 1. */
export function weeklyWorkoutNumber(session: WorkoutSession, history: readonly WorkoutSession[], firstWeekday: number): number {
  const weekOf = ({ dateCreated }: WorkoutSession) => weekStartOf(dayKeyOf(dateCreated), firstWeekday);
  const week = weekOf(session);
  const earlier = history.filter(
    (one) => one.authorId === session.authorId && one.id !== session.id && isFinishedWorkout(one) && one.dateCreated <= session.dateCreated && weekOf(one) === week,
  );
  return earlier.length + 1;
}

/** CLDR's English ordinal categories. */
function ordinal(number: number): 'one' | 'two' | 'few' | 'other' {
  if ([11, 12, 13].includes(number % 100)) return 'other';
  return ({ 1: 'one', 2: 'two', 3: 'few' } as const)[number % 10] ?? 'other';
}

/** "3rd workout of the week". A first is not news. */
export const weeklyWorkoutText = (number: number) => (number < 2 ? undefined : t('highlightWeeklyWorkout', { number, ordinal: ordinal(number) }));

/** "6-week streak", from two weeks on. */
export const streakText = ({ weekStreakCount = 0 }: WorkoutSession) => (weekStreakCount > 1 ? t('highlightStreak', { weeks: weekStreakCount }) : undefined);

/** "3 × 8 @ 80 kg", from the first set done. */
export function exerciseSets(exercise: WorkoutExercise, session: WorkoutSession): string {
  const sets = loggedSets(exercise);
  const detail = sets[0] && firstSet(sets[0], exercise, session);
  const count = setCount(sets);
  return detail ? `${formatNumber(count)} × ${detail}` : t('setCount', { count });
}

function firstSet(set: WorkoutSet, { trackingMode, weightUnit }: WorkoutExercise, session: WorkoutSession): string | undefined {
  switch (trackingMode) {
    case 'weightReps': {
      if (set.reps === undefined) return undefined;
      const unit = asWeightUnit(set.weightUnit) ?? asWeightUnit(weightUnit) ?? sessionWeightUnit(session);
      const load = loadKg(set);
      return load ? `${formatNumber(set.reps)} @ ${format.weight(load, unit)}` : formatNumber(set.reps);
    }
    case 'repsOnly':
      return set.reps === undefined ? undefined : formatNumber(set.reps);
    case 'timeOnly':
      return set.durationSec === undefined ? undefined : format.duration(set.durationSec);
    case 'distanceTime':
      return set.distanceMeters === undefined ? undefined : format.distance(set.distanceMeters, 'kilometers');
  }
}

/** "3 sets · 1,920 kg volume", or only the sets when nothing was lifted. */
export function exerciseSummary(exercise: WorkoutExercise): string {
  const sets = loggedSets(exercise);
  const count = t('setCount', { count: setCount(sets) });
  const volume = sets.reduce((sum, set) => sum + volumeKg(set), 0);
  return volume > 0 ? t('exerciseSummary', { sets: count, volume: format.weight(volume, exerciseWeightUnit(exercise)) }) : count;
}

/** "80 kg × 8 reps", "12 reps", "0:45", "2 km in 7:45"; nothing when the set holds none of it. */
export function setValue(set: WorkoutSet, exercise: WorkoutExercise, distanceUnit: format.DistanceUnit): string | undefined {
  const duration = set.durationSec === undefined ? undefined : format.duration(set.durationSec);
  const reps = set.reps === undefined ? undefined : t('repCount', { count: set.reps });
  switch (exercise.trackingMode) {
    case 'weightReps': {
      const load = loadKg(set);
      return load && reps ? `${format.weight(load, exerciseWeightUnit(exercise))} × ${reps}` : reps;
    }
    case 'repsOnly':
      return reps;
    case 'timeOnly':
      return duration;
    case 'distanceTime': {
      const distance = set.distanceMeters === undefined ? undefined : format.distance(set.distanceMeters, distanceUnit);
      return distance && duration ? t('setDistanceInDuration', { distance, duration }) : (distance ?? duration);
    }
  }
}

const kindNames = {
  drop: 'setKindDrop', amrap: 'setKindAmrap', myo: 'setKindMyo', restPause: 'setKindRestPause', cluster: 'setKindCluster', partials: 'setKindPartials',
  stretch: 'setKindStretch', hold: 'setKindHold',
} as const;

/** "Drop set"; nothing for a standard set. */
export const setKindName = (kind: string | undefined) => (kind && kind in kindNames ? t(kindNames[kind as keyof typeof kindNames]) : undefined);

/** "Set 2L". A left and right pair share a number, and warm-ups and drops have none. */
export function setLabel(set: WorkoutSet, { sets }: WorkoutExercise): string | undefined {
  if (set.isWarmup || set.parentSetId) return undefined;
  const before = sets.slice(0, sets.indexOf(set) + 1).filter((one) => !one.isWarmup);
  const side = set.side === 'left' ? 'L' : set.side === 'right' ? 'R' : '';
  return t('setLabel', { number: formatNumber(setCount(before)), side });
}
