/** Every figure on the Progress tab (`progress_overview.dart`, `progress_figures.dart`). */
import { type Muscle, MUSCLES, dailyMuscleSets, weekStartOf, weeklyMuscleSets, weightTrend } from '@maths';

import { addDays, dayKeyOf, daysFrom, startOfDay } from '@/day';
import { exerciseLibrary, muscleTargets } from '@/features/library/exercises';
import { mealsOnDay, totalsOf } from '@/features/nutrition/mealDay';
import { sessionSetCount } from '@/features/workout/stats';
import * as format from '@/format';
import type { DietPlan, MealLog } from '@/models/nutrition';
import type { Exercise, Mesocycle, WorkoutSession } from '@/models/training';
import type { BodyMeasurement, WeightGoal } from '@/models/user';

import { countedSessions } from '../today/day';
import { mathsSession } from '../today/weeklyReview';
import { type ExpenditureLogs, expenditureOf } from './expenditure';
import { goalFraction } from './goal';

export type ProgressLogs = ExpenditureLogs & {
  uid: string;
  sessions: readonly WorkoutSession[];
  dietPlan?: DietPlan;
  goal?: WeightGoal;
  /** The user's own exercises. */
  exercises: readonly Exercise[];
  mesocycle?: Mesocycle;
  /** The unit an exercise's weights are in. */
  unitOf?: (exerciseId: string) => format.WeightUnit;
};

export type Point = { at: Date; value: number; /** The measurement it was read from. */ id?: string };

/** Worked out once, when first asked for: each screen needs only some of the figures. */
const once = <T>(work: () => T) => {
  let done: { value: T } | undefined;
  return () => (done ??= { value: work() }).value;
};

export function progressOf(logs: ProgressLogs, now: Date, firstWeekday: number) {
  const { uid, profile, sessions, meals, measurements, steps } = logs;
  const today = dayKeyOf(now);
  const weightUnit = profile.submittedWeightUnitPreference ?? 'kilograms';
  const lengthUnit = profile.submittedLengthUnitPreference ?? 'centimeters';

  const readings = (value: (entry: BodyMeasurement) => number | undefined | null): Point[] =>
    measurements.flatMap((entry) => {
      const reading = value(entry);
      return reading === undefined || reading === null ? [] : { at: entry.date, value: reading, id: entry.id };
    });
  const weighIns = once(() => readings(({ weightKg }) => weightKg));
  const trend = once(() => {
    const values = weightTrend(weighIns().map(({ value }) => value), weighIns().map(({ at }) => dayKeyOf(at)));
    return weighIns().map(({ at }, index): Point => ({ at, value: values[index]! }));
  });

  const finished = once(() => countedSessions(sessions, uid, now).sort((a, b) => a.endedAt!.getTime() - b.endedAt!.getTime()));
  const forMaths = once(() => finished().map(mathsSession));
  const library = once(() => exerciseLibrary(logs.exercises));
  const muscles = once(() => muscleTargets(library()));
  const muscleDays = once(() => dailyMuscleSets(forMaths(), muscles()));

  /** Each day with food logged, oldest first. */
  const loggedDays = once(() => {
    const byDay = new Map<string, MealLog[]>();
    for (const meal of meals) if (meal.dayKey <= today) byDay.set(meal.dayKey, [...(byDay.get(meal.dayKey) ?? []), meal]);
    return [...byDay]
      .sort(([a], [b]) => (a < b ? -1 : 1))
      .map(([day, eaten]) => ({ day, at: startOfDay(day), meals: eaten, totals: totalsOf(eaten) }))
      .filter(({ totals }) => totals.calories + totals.proteinGrams + totals.carbGrams + totals.fatGrams > 0);
  });

  return {
    ...logs,
    now,
    today,
    weekStart: weekStartOf(today, firstWeekday),
    weightUnit,
    lengthUnit,
    lengthSymbol: lengthUnit === 'inches' ? 'in' : 'cm',
    unitOf: logs.unitOf ?? (() => weightUnit),
    inWeightUnit: (points: readonly Point[], unit = weightUnit) => points.map((point) => ({ ...point, value: format.inUnit(point.value, unit) })),
    inLengthUnit: (points: readonly Point[]) => points.map((point) => ({ ...point, value: lengthUnit === 'inches' ? point.value / centimetersPerInch : point.value })),
    /** Every measurement that has this reading, oldest first. */
    readings,
    weighIns,
    trend,
    finished,
    forMaths,
    library,
    muscles,
    muscleDays,
    loggedDays,
    workouts: once(() => finished().map((session): Point => ({ at: session.endedAt!, value: sessionSetCount(session) }))),
    /** The larger reading of a day, oldest first. */
    steps: once(() => {
      const best = new Map<string, Point>();
      for (const { date, number } of steps) {
        const day = dayKeyOf(date);
        if (day <= today && number > (best.get(day)?.value ?? -1)) best.set(day, { at: startOfDay(day), value: number });
      }
      return [...best.values()].sort((a, b) => a.at.getTime() - b.at.getTime());
    }),
    expenditure: once(() => expenditureOf(logs, now)),
    eatenOn: (day: string) => totalsOf(mealsOnDay(meals, day)),
  };
}
export type Progress = ReturnType<typeof progressOf>;

const centimetersPerInch = 2.54;

/** The days of the week under way. */
export const weekDays = ({ weekStart }: Progress) => daysFrom(weekStart);

/** The last `count` days, today last. */
export const lastDays = (today: string, count: number) => Array.from({ length: count }, (_, index) => addDays(today, index - count + 1));

/** A card's chart shows this many of the latest readings. */
export const cardReadings = 7;
export const lastFew = <T>(items: readonly T[]): T[] => items.slice(-cardReadings);
export const sinceWeekAgo = (points: readonly Point[], today: string) => points.filter(({ at }) => dayKeyOf(at) > addDays(today, -cardReadings));

const habitDays = 30;
export type Habit = { /** Whether it was done, the last thirty days, oldest first. */ days: boolean[]; daysThisWeek: number };

export function habit(dates: readonly Date[], { today, weekStart }: Pick<Progress, 'today' | 'weekStart'>): Habit {
  const done = new Set(dates.map(dayKeyOf));
  return {
    days: lastDays(today, habitDays).map((day) => done.has(day)),
    daysThisWeek: [...done].filter((day) => day >= weekStart && day <= today).length,
  };
}

export type GoalProgress = { goal: WeightGoal; /** None until a weigh-in since the goal was set. */ trendKg?: number; fraction?: number };

/** The trend against the goal, once the user has weighed in since setting it. */
export function goalProgress({ goal, trend }: Progress): GoalProgress | undefined {
  if (!goal) return undefined;
  const latest = trend().at(-1);
  if (!latest || latest.at < goal.createdAt) return { goal };
  return { goal, trendKg: latest.value, fraction: goalFraction(goal, latest.value) };
}

/** A muscle's hard sets on each of the last seven days. */
export const setsInLastWeek = (muscle: Muscle, { muscleDays, today }: Progress): Point[] =>
  lastDays(today, cardReadings).map((day) => ({ at: startOfDay(day), value: muscleDays()[muscle]?.[day] ?? 0 }));

export const total = (points: readonly Point[]) => points.reduce((sum, { value }) => sum + value, 0);

/** The two muscles trained most this week. */
export function topMuscles(progress: Progress): Muscle[] {
  const trained = MUSCLES.map((muscle) => ({ muscle, sets: total(setsInLastWeek(muscle, progress)) })).filter(({ sets }) => sets > 0);
  return trained
    .sort((a, b) => b.sets - a.sets)
    .slice(0, 2)
    .map(({ muscle }) => muscle);
}

const lowerBody: readonly Muscle[] = ['quads', 'hamstrings', 'glutes', 'calves', 'abductors', 'adductors', 'tibialis'];
export const muscleRegions = [
  { title: 'muscleRegionUpper', muscles: MUSCLES.filter((muscle) => !lowerBody.includes(muscle)) },
  { title: 'muscleRegionLower', muscles: MUSCLES.filter((muscle) => lowerBody.includes(muscle)) },
] as const;

/** The workouts finished in the week under way: only the program's, when it is given. */
export const workoutsThisWeek = ({ finished, weekStart }: Progress, mesocycleId?: string) =>
  finished().filter((session) => dayKeyOf(session.endedAt!) >= weekStart && (!mesocycleId || session.mesocycleId === mesocycleId));

/** Every muscle's hard sets in each of the last twelve weeks, the seven days to today last. */
export const weeklySets = ({ forMaths, muscles, today }: Progress) => weeklyMuscleSets(forMaths(), muscles(), today, 12, MUSCLES) as Record<Muscle, number[]>;
