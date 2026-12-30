/** One week of the user's training, weight and eating (`weekly_review.dart`). */
import { type LoggedSession, MUSCLES, type Muscle, dailyMuscleSets, planDayTarget, sumMacros, weeklySessionGoal, weightTrend } from '@maths';

import { addDays, dayKeyOf } from '@/day';
import { exerciseLibrary, muscleName, muscleTargets } from '@/features/library/exercises';
import { type PersonalRecord, asWeightUnit, loadKg, loggedSets, personalRecords, sessionVolumeKg } from '@/features/workout/stats';
import type { WeightUnit } from '@/format';
import * as format from '@/format';
import { t } from '@/l10n';
import type { Exercise, WorkoutSession } from '@/models/training';

import { type Logs, countedSessions, mealMacros } from './day';

/** A workout as the maths reads it: dated by its end, each weight the load as shown. */
export const mathsSession = ({ endedAt, dateCreated, isDeload, exercises }: WorkoutSession): LoggedSession => {
  const at = endedAt ?? dateCreated;
  return {
    day: dayKeyOf(at),
    at: at.getTime(),
    isDeload: isDeload ?? false,
    exercises: exercises.map(({ templateId, name, setTargets, sets }) => ({
      templateId,
      name,
      plannedSets: setTargets.length,
      sets: sets.map((set) => ({
        id: set.id,
        reps: set.reps,
        weightKg: loadKg(set),
        rpe: set.rpe,
        side: set.side as 'left' | 'right' | 'both' | undefined,
        kind: set.kind as never,
        parentSetId: set.parentSetId,
        isWarmup: set.isWarmup,
        completed: set.completedAt !== undefined,
      })),
    })),
  };
};

export type WeeklyReview = {
  /** The day keys of the week's first and last days. */
  weekStart: string;
  lastDay: string;
  sessionCount: number;
  goal: number;
  volumeKg: number;
  /** The fraction gained on the week before, when that had any. */
  volumeChange?: number;
  volumeUnit: WeightUnit;
  /** Hard sets, most first. */
  setsPerMuscle: { muscle: Muscle; sets: number }[];
  personalRecords: PersonalRecord[];
  averageRpe?: number;
  /** The trend at the week's last weigh-in, and its change from before the week. */
  trendKg?: number;
  trendChangeKg?: number;
  nutrition?: { daysOnTarget: number; daysLogged: number };
};

/** How far a day may land from its calorie target and still count. */
const calorieTolerance = 0.1;

type Input = Pick<Logs, 'uid' | 'profile' | 'sessions' | 'measurements' | 'meals' | 'dietPlan'> & { exercises: readonly Exercise[] };

export function weeklyReview({ uid, profile, sessions, measurements, meals, dietPlan, exercises }: Input, weekStart: string, now: Date): WeeklyReview {
  const nextWeek = addDays(weekStart, 7);
  const counted = countedSessions(sessions, uid, now);
  const within = (from: string, to: string) => counted.filter(({ dateCreated }) => dayKeyOf(dateCreated) >= from && dayKeyOf(dateCreated) < to);
  const week = within(weekStart, nextWeek);
  const volumeKg = total(week);
  const previousKg = total(within(addDays(weekStart, -7), weekStart));
  const sets = week.flatMap((session) => session.exercises.flatMap(loggedSets));
  const rpes = sets.flatMap(({ rpe }) => rpe ?? []);
  const units = sets.flatMap(({ weightUnit }) => asWeightUnit(weightUnit) ?? []);
  return {
    weekStart,
    lastDay: addDays(weekStart, 6),
    sessionCount: week.length,
    goal: weeklySessionGoal(profile.weeklySessionGoal),
    volumeKg,
    volumeChange: previousKg > 0 ? (volumeKg - previousKg) / previousKg : undefined,
    volumeUnit: units.filter((unit) => unit === 'pounds').length * 2 > units.length ? 'pounds' : 'kilograms',
    setsPerMuscle: setsPerMuscle(week, exercises),
    personalRecords: records(week, sessions),
    averageRpe: rpes.length > 0 ? rpes.reduce((sum, rpe) => sum + rpe, 0) / rpes.length : undefined,
    ...trend(measurements, weekStart, nextWeek),
    nutrition: adherence(meals, dietPlan, weekStart, nextWeek),
  };
}

const total = (sessions: readonly WorkoutSession[]) => sessions.reduce((sum, session) => sum + sessionVolumeKg(session), 0);

function setsPerMuscle(week: readonly WorkoutSession[], own: readonly Exercise[]) {
  if (week.length === 0) return [];
  const daily = dailyMuscleSets(week.map(mathsSession), muscleTargets(exerciseLibrary(own)));
  return MUSCLES.flatMap((muscle) => {
    const days = daily[muscle];
    return days ? { muscle, sets: Object.values(days).reduce((sum, sets) => sum + sets, 0) } : [];
  }).sort((a, b) => b.sets - a.sets || muscleName(a.muscle).localeCompare(muscleName(b.muscle)));
}

/** One for each exercise: a lift beaten twice keeps its later mark. */
function records(week: readonly WorkoutSession[], history: readonly WorkoutSession[]): PersonalRecord[] {
  const all = [...week].sort((a, b) => a.dateCreated.getTime() - b.dateCreated.getTime()).flatMap((session) => personalRecords(session, history));
  return all.filter(({ exerciseName }, index) => !all.slice(index + 1).some((later) => later.exerciseName === exerciseName));
}

/** Only weigh-ins up to the week's end count, so a past week doesn't change with later ones. */
function trend(measurements: Logs['measurements'], weekStart: string, nextWeek: string): Pick<WeeklyReview, 'trendKg' | 'trendChangeKg'> {
  const weighIns = measurements.flatMap(({ date, weightKg }) => (weightKg === undefined || dayKeyOf(date) >= nextWeek ? [] : { day: dayKeyOf(date), weightKg }));
  const first = weighIns.findIndex(({ day }) => day >= weekStart);
  if (first < 0) return {};
  const values = weightTrend(weighIns.map(({ weightKg }) => weightKg), weighIns.map(({ day }) => day));
  const last = values.length - 1;
  const before = first > 0 ? first - 1 : last > first ? first : undefined;
  return { trendKg: values[last], trendChangeKg: before === undefined ? undefined : values[last]! - values[before]! };
}

function adherence(meals: Logs['meals'], plan: Logs['dietPlan'], weekStart: string, nextWeek: string): WeeklyReview['nutrition'] {
  if (!plan || plan.days.length === 0) return undefined;
  const days = new Set(meals.map(({ dayKey }) => dayKey).filter((day) => day >= weekStart && day < nextWeek));
  const onTarget = [...days].filter((day) => {
    const target = planDayTarget(plan.days, day)?.calories ?? 0;
    const eaten = sumMacros(meals.filter(({ dayKey }) => dayKey === day).map(mealMacros)).calories;
    return target > 0 && Math.abs(eaten - target) <= target * calorieTolerance;
  });
  return { daysOnTarget: onTarget.length, daysLogged: days.size };
}

/** The one line at the top; the first that fits. `isOver` is whether the week has ended. */
export function takeaway({ sessionCount, goal, personalRecords: { length: count }, volumeChange }: WeeklyReview, isOver: boolean): string {
  if (sessionCount >= goal) return count > 0 ? t('weeklyReviewGoalAndRecords', { count }) : t('weeklyReviewGoalHit', { sessions: sessionCount, goal });
  if (!isOver) return t('weeklyReviewSessionsLeft', { count: goal - sessionCount });
  if (sessionCount === 0) return t('weeklyReviewNoSessions');
  if (volumeChange !== undefined && volumeChange >= 0.1) return t('weeklyReviewVolumeUp', { percent: format.percent(volumeChange) });
  return t('weeklyReviewSessionsToGo', { count: goal - sessionCount });
}
