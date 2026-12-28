/**
 * Everything Today works out from what the user has logged (`today_state.dart`, `today_checklist.dart`).
 * Differences from the Flutter app are listed in docs/specs/react-native/parity.md.
 */
import { type Macros, type WeeklyStreak, checkInState, checkInWeekStart, planDayTarget, sumMacros, weekStartOf, weeklySessionGoal, weeklyStreak } from '@maths';

import { addDays, dayKeyOf, isSameDay, startOfDay } from '@/day';
import type { TodaysWorkout } from '@/features/programs/todaysWorkout';
import { isFinishedWorkout } from '@/features/workout/stats';
import type { MealLog, DietPlan, NutritionStrategySettings } from '@/models/nutrition';
import type { WorkoutSession } from '@/models/training';
import type { AnalyticsSettings, BodyMeasurement, Steps, User, WeightGoal } from '@/models/user';

import type { Day } from './checklist';

/** What a meal adds up to. A nutrient that wasn't recorded counts as none. */
export const mealMacros = ({ items }: MealLog): Macros =>
  sumMacros(
    items.map(({ nutrients }) => ({
      calories: nutrients.calories ?? 0,
      proteinGrams: nutrients.protein ?? 0,
      carbGrams: nutrients.carbs ?? 0,
      fatGrams: nutrients.fat_total ?? 0,
    })),
  );

export type Logs = {
  uid: string;
  profile: User;
  sessions: readonly WorkoutSession[];
  meals: readonly MealLog[];
  /** Weigh-ins and measurements, oldest first. */
  measurements: readonly BodyMeasurement[];
  steps: readonly Steps[];
  dietPlan?: DietPlan;
  goal?: WeightGoal;
  analyticsSettings?: AnalyticsSettings;
};

/** The user's own finished workouts, up to now: what counts toward the streak. */
export const countedSessions = (sessions: readonly WorkoutSession[], uid: string, now: Date) =>
  sessions.filter((session) => session.authorId === uid && isFinishedWorkout(session) && session.dateCreated <= now);

export function dayOf({ uid, profile, sessions, meals, measurements, steps, dietPlan, goal, analyticsSettings }: Logs, workout: TodaysWorkout, now: Date): Day {
  const today = dayKeyOf(now);
  const todaysMeals = meals.filter((meal) => meal.dayKey === today);
  const eaten = sumMacros(todaysMeals.map(mealMacros));
  const target = dietPlan && planDayTarget(dietPlan.days, today);
  return {
    training: training(finishedToday(sessions, uid, now), workout),
    nutrition: {
      calories: eaten.calories,
      protein: eaten.proteinGrams,
      calorieTarget: target?.calories,
      proteinTarget: target?.proteinGrams,
      mealsLogged: todaysMeals.length,
    },
    weighIn: {
      ...weighIn(measurements, now),
      goalWeeklyChangeKg: goal && goalWeeklyChange(goal),
      unit: profile.submittedWeightUnitPreference ?? 'kilograms',
    },
    // Only once steps have ever arrived: without them there is nothing to reach.
    steps: steps.length > 0 ? { today: stepsOn(steps, now), goal: stepGoal(analyticsSettings, profile, now) } : undefined,
  };
}

/** The newest of the user's own workouts finished today. */
function finishedToday(sessions: readonly WorkoutSession[], uid: string, now: Date): WorkoutSession | undefined {
  return sessions
    .filter((session) => session.authorId === uid && isFinishedWorkout(session) && isSameDay(session.endedAt!, now))
    .reduce<WorkoutSession | undefined>((newest, one) => (!newest || one.endedAt! > newest.endedAt! ? one : newest), undefined);
}

function training(finished: WorkoutSession | undefined, workout: TodaysWorkout): Day['training'] {
  if (finished) return { kind: 'done', name: finished.name };
  if (workout.kind === 'rest') return { kind: 'restDay' };
  if (workout.kind === 'planned') return { kind: 'planned', name: workout.plan.name };
  // Done by a session that hasn't synced yet.
  return workout.kind === 'done' ? { kind: 'done', name: workout.plan.name } : { kind: 'nothingPlanned' };
}

/** The latest weigh-in and, when it is less than a week old, its change from the last one at least a week before it. */
export function weighIn(measurements: readonly BodyMeasurement[], now: Date) {
  const weighIns = measurements.filter(({ weightKg }) => weightKg !== undefined);
  const latest = weighIns.at(-1);
  if (!latest) return { isToday: false };
  const weekBefore = new Date(latest.date);
  weekBefore.setDate(weekBefore.getDate() - 7);
  const before = weighIns.findLast(({ date }) => date <= weekBefore);
  const isRecent = dayKeyOf(latest.date) > addDays(dayKeyOf(now), -7);
  return {
    latestKg: latest.weightKg,
    isToday: isSameDay(latest.date, now),
    weekChangeKg: before && isRecent ? latest.weightKg! - before.weightKg! : undefined,
  };
}

/** The active goal's change a week, negative when losing. */
export function goalWeeklyChange({ status, objective, weeklyChangeKg }: WeightGoal): number | undefined {
  if (status !== 'active' || objective === 'maintain') return undefined;
  return objective === 'loseWeight' ? -Math.abs(weeklyChangeKg) : Math.abs(weeklyChangeKg);
}

const stepsOn = (steps: readonly Steps[], now: Date) => steps.filter(({ date }) => isSameDay(date, now)).reduce((sum, { number }) => sum + number, 0);

export const stepGoalChoices = [5000, 6000, 8000, 10000, 12000, 15000];

/** The goal the user chose, else 8,000 a day, or 7,000 from age 60 (Paluch 2022; Ding 2025). */
export function stepGoal(settings: AnalyticsSettings | undefined, { submittedDateOfBirth }: User, now: Date): number {
  if (settings?.dailyStepGoal !== undefined) return settings.dailyStepGoal;
  if (!submittedDateOfBirth) return 8000;
  const sixtieth = new Date(submittedDateOfBirth);
  sixtieth.setFullYear(sixtieth.getFullYear() + 60);
  return dayKeyOf(now) >= dayKeyOf(sixtieth) ? 7000 : 8000;
}

export type Streak = WeeklyStreak & { totalWorkouts: number; week: { dayKey: string; isTrained: boolean }[] };

export function streakOf({ uid, sessions, profile }: Pick<Logs, 'uid' | 'sessions' | 'profile'>, now: Date, firstWeekday: number): Streak {
  const counted = countedSessions(sessions, uid, now);
  const sessionDays = counted.map(({ dateCreated }) => dayKeyOf(dateCreated));
  const today = dayKeyOf(now);
  const weekStart = weekStartOf(today, firstWeekday);
  return {
    ...weeklyStreak({ sessionDays, today, goal: weeklySessionGoal(profile.weeklySessionGoal), firstWeekday }),
    totalWorkouts: counted.length,
    week: [0, 1, 2, 3, 4, 5, 6].map((days) => {
      const dayKey = addDays(weekStart, days);
      return { dayKey, isTrained: sessionDays.includes(dayKey) };
    }),
  };
}

/** From 5 pm, the protein still to eat, when that is at least 20 g. */
export function proteinGap({ protein, proteinTarget = 0 }: Day['nutrition'], now: Date): number | undefined {
  const gap = proteinTarget - protein;
  return now.getHours() >= 17 && proteinTarget > 0 && gap >= 20 ? gap : undefined;
}

type Pause = { startDate: Date; endDate?: Date };

/** Whether logging is paused until the user says otherwise. */
export const isOnBreak = (pause: Pause | undefined, now: Date): boolean => pause !== undefined && !pause.endDate && pause.startDate <= now;

type CheckIn = {
  settings?: Pick<NutritionStrategySettings, 'checkInWeekday'>;
  record?: { lastCompletedWeekStart?: Date; lastSkippedWeekStart?: Date };
  pause?: Pause;
  dietPlan?: DietPlan;
};

/** The Monday of the week whose check-in is waiting. There is none to do before a plan has run for part of an earlier week. */
export function dueCheckIn({ settings, record, pause, dietPlan }: CheckIn, now: Date): Date | undefined {
  const today = dayKeyOf(now);
  const weekStart = checkInWeekStart(today);
  if (!dietPlan || dayKeyOf(dietPlan.createdAt) >= weekStart) return undefined;
  const key = (date: Date | undefined) => date && dayKeyOf(date);
  const state = checkInState({
    today,
    // Monday, as the settings screen starts out.
    checkInWeekday: settings?.checkInWeekday ?? 2,
    lastCompletedWeekStart: key(record?.lastCompletedWeekStart),
    lastSkippedWeekStart: key(record?.lastSkippedWeekStart),
    loggingBreak: pause && { startDay: dayKeyOf(pause.startDate), endDay: key(pause.endDate) },
  });
  return state === 'due' ? startOfDay(weekStart) : undefined;
}

/** Whether last week has a workout or a meal to review. */
export function hasWeekToReview({ uid, sessions, meals }: Pick<Logs, 'uid' | 'sessions' | 'meals'>, now: Date, firstWeekday: number): boolean {
  const thisWeek = weekStartOf(dayKeyOf(now), firstWeekday);
  const lastWeek = addDays(thisWeek, -7);
  const isLastWeek = (dayKey: string) => dayKey >= lastWeek && dayKey < thisWeek;
  return countedSessions(sessions, uid, now).some(({ dateCreated }) => isLastWeek(dayKeyOf(dateCreated))) || meals.some(({ dayKey }) => isLastWeek(dayKey));
}

export type StarterStep = 'firstWorkout' | 'firstMeal' | 'firstWeighIn' | 'appleHealth' | 'strava';
export const starterSteps: readonly StarterStep[] = ['firstWorkout', 'firstMeal', 'firstWeighIn', 'appleHealth', 'strava'];

/** What a new account has still to do, Strava aside. */
export function remainingStarterSteps({ uid, sessions, meals, measurements, steps }: Logs, now: Date): StarterStep[] {
  const isDone: Record<StarterStep, boolean> = {
    firstWorkout: countedSessions(sessions, uid, now).length > 0,
    firstMeal: meals.length > 0,
    firstWeighIn: measurements.some(({ weightKg }) => weightKg !== undefined),
    appleHealth: steps.length > 0,
    strava: true,
  };
  return starterSteps.filter((step) => !isDone[step]);
}

/** The first names of the people followed who finished a workout today, in the order they did. */
export function trainedToday(following: readonly User[], sessions: readonly WorkoutSession[], now: Date): string[] {
  const finished = sessions
    .filter((session) => isFinishedWorkout(session) && isSameDay(session.endedAt!, now))
    .sort((a, b) => a.endedAt!.getTime() - b.endedAt!.getTime());
  return [...new Set(finished.map(({ authorId }) => authorId))].flatMap((authorId) => {
    const friend = following.find(({ userId }) => userId === authorId);
    return friend?.submittedFirstName || friend?.firstName || friend?.displayName || [];
  });
}
