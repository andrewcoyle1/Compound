/** What logged work amounts to (`workout_stats.dart` and `workout_session_highlights.dart`). */
import { pairedSetCount } from '@maths';

import type { DistanceUnit, WeightUnit } from '@/format';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';

/** The weight as entered and shown: the total less a machine's base kept out of it. */
export const loadKg = ({ weightKg, machineBaseKg = 0 }: WorkoutSet) => (weightKg === undefined ? undefined : weightKg - machineBaseKg);

/** Weight × reps, counting both sides and a dumbbell in each hand. Assistance, a negative load, has none. */
export function volumeKg(set: WorkoutSet): number {
  const load = loadKg(set);
  if (load === undefined || load < 0 || set.reps === undefined) return 0;
  return load * set.reps * (set.side === 'both' ? 2 : 1) * Math.max(1, set.loadCount ?? 1);
}

export const workingSets = ({ sets }: WorkoutExercise) => sets.filter((set) => !set.isWarmup);
/** The working sets that were done: what every summary counts. */
export const loggedSets = (exercise: WorkoutExercise) => workingSets(exercise).filter((set) => set.completedAt);

/** How many sets these are: a left and right pair is one, and a drop or mini-set is part of its parent. */
export const setCount = (sets: readonly WorkoutSet[]) =>
  pairedSetCount(sets.map(({ side, parentSetId }) => ({ side: side as 'left' | 'right' | 'both' | undefined, parentSetId })));

export const sessionSetCount = ({ exercises }: WorkoutSession) => exercises.reduce((sum, exercise) => sum + setCount(loggedSets(exercise)), 0);
export const sessionVolumeKg = ({ exercises }: WorkoutSession) => exercises.flatMap(loggedSets).reduce((sum, set) => sum + volumeKg(set), 0);

/** How long the workout was under way, less the time it was paused; `undefined` while it is running. */
export function activeSeconds({ dateCreated, endedAt, pausedSeconds = 0 }: WorkoutSession): number | undefined {
  return endedAt && Math.max(0, (endedAt.getTime() - dateCreated.getTime()) / 1000 - pausedSeconds);
}

export const asWeightUnit = (unit: string | undefined): WeightUnit | undefined => (unit === 'pounds' || unit === 'kilograms' ? unit : undefined);

/** The unit most of the logged sets were entered in. */
export function sessionWeightUnit({ exercises }: WorkoutSession): WeightUnit {
  const units = exercises.flatMap(loggedSets).flatMap((set) => asWeightUnit(set.weightUnit) ?? []);
  return units.filter((unit) => unit === 'pounds').length * 2 > units.length ? 'pounds' : 'kilograms';
}

/** The unit an exercise's weights are shown in: its own, else the first set's that has one. */
export const exerciseWeightUnit = ({ weightUnit, sets }: WorkoutExercise): WeightUnit =>
  asWeightUnit(weightUnit) ?? sets.map((set) => asWeightUnit(set.weightUnit)).find((unit) => unit) ?? 'kilograms';

/** Tonnes from 1,000 kg up; pounds stay pounds. `undefined` when nothing was lifted. */
export function volumeText(session: WorkoutSession): string | undefined {
  const kilograms = sessionVolumeKg(session);
  if (kilograms <= 0) return undefined;
  const unit = sessionWeightUnit(session);
  if (unit === 'kilograms' && kilograms >= 1000) return t('unitTonnesShort', { value: formatNumber(kilograms / 1000, 1) });
  return format.weight(kilograms, unit);
}

/** "52:10 · 18 sets · 12.4 t" */
export function sessionFigures(session: WorkoutSession): string {
  const seconds = activeSeconds(session);
  return [seconds !== undefined && format.duration(seconds), t('setCount', { count: sessionSetCount(session) }), volumeText(session)].filter(Boolean).join(' · ');
}

/** Finished work of this person's own: what a record is judged against, and what counts toward a streak. */
export const isFinishedWorkout = ({ endedAt, isRestDay, deletedAt }: WorkoutSession) => endedAt !== undefined && !isRestDay && !deletedAt;

export type PersonalRecord = {
  exerciseName: string;
  trackingMode: WorkoutExercise['trackingMode'];
  /** The heaviest load in kilograms, or the most reps, seconds or meters. */
  value: number;
  reps: number;
  weightUnit: WeightUnit;
};

type Mark = { value: number; reps: number };
const beats = (a: Mark, b: Mark) => a.value > b.value || (a.value === b.value && a.reps > b.reps);

/** The heaviest set of its own, then the most reps at that weight; for other exercises the most reps, time or distance. */
function bestMark(templateId: string, mode: WorkoutExercise['trackingMode'], sessions: readonly WorkoutSession[]): Mark | undefined {
  const sets = sessions.flatMap(({ exercises }) => exercises.filter((exercise) => exercise.templateId === templateId).flatMap(loggedSets));
  const marks = sets.map((set): Mark => {
    switch (mode) {
      case 'weightReps':
        return { value: set.parentSetId || !set.reps ? 0 : (loadKg(set) ?? 0), reps: set.reps ?? 0 };
      case 'repsOnly':
        return { value: set.reps ?? 0, reps: 0 };
      case 'timeOnly':
        return { value: set.durationSec ?? 0, reps: 0 };
      case 'distanceTime':
        return { value: set.distanceMeters ?? 0, reps: 0 };
    }
  });
  return marks.filter(({ value }) => value > 0).reduce<Mark | undefined>((best, mark) => (!best || beats(mark, best) ? mark : best), undefined);
}

/** The exercises in `session` that beat everything their author did before it. A first-ever lift is no record. */
export function personalRecords(session: WorkoutSession, history: readonly WorkoutSession[]): PersonalRecord[] {
  const earlier = history.filter(
    (one) => one.authorId === session.authorId && isFinishedWorkout(one) && one.id !== session.id && one.dateCreated < session.dateCreated,
  );
  const seen = new Set<string>();
  return session.exercises.flatMap((exercise) => {
    const { templateId, trackingMode, name } = exercise;
    if (seen.has(templateId)) return [];
    seen.add(templateId);
    const now = bestMark(templateId, trackingMode, [session]);
    const before = bestMark(templateId, trackingMode, earlier);
    if (!now || !before || !beats(now, before)) return [];
    const unit = loggedSets(exercise).map((set) => asWeightUnit(set.weightUnit)).find((one) => one) ?? asWeightUnit(exercise.weightUnit);
    return [{ exerciseName: name, trackingMode, ...now, weightUnit: unit ?? sessionWeightUnit(session) }];
  });
}

/** "100 kg × 5", "12 reps", "1:30", "5.2 km" */
export function recordText({ trackingMode, value, reps, weightUnit }: PersonalRecord, distanceUnit: DistanceUnit): string {
  switch (trackingMode) {
    case 'weightReps':
      return `${format.weight(value, weightUnit)} × ${formatNumber(reps)}`;
    case 'repsOnly':
      return t('repCount', { count: value });
    case 'timeOnly':
      return format.duration(value);
    case 'distanceTime':
      return format.distance(value, distanceUnit);
  }
}
