import { gymProfile } from '@/models/gym';
import {
  type MealLog, checkInRecord, dietPlan, food, foodLogSettings, healthKitMealId, loggingBreak, mealLog, nutritionDayAnnotation, nutritionStrategySettings,
  recipeTemplate,
} from '@/models/nutrition';
import { type WorkoutSession, exercise, exerciseSettings, macrocycle, mesocycle, stravaImportedActivity, workoutSession, workoutSettings, workoutTemplate } from '@/models/training';
import { type User, analyticsSettings, bodyMeasurement, privateUserSettings, steps, user, weightGoal } from '@/models/user';

import { documentSource, nothing, querySource } from './live';

/**
 * Where each thing the user keeps is stored, and how a screen follows it
 * (the `*_repository` packages of the Flutter app).
 */
export const paths = {
  sessions: (uid: string) => `users/${uid}/workout_sessions`,
  meals: (uid: string) => `users/${uid}/meal_logs`,
  measurements: (uid: string) => `users/${uid}/body_measurements`,
  steps: (uid: string) => `users/${uid}/steps`,
  foods: (uid: string) => `users/${uid}/foods`,
  recipes: (uid: string) => `users/${uid}/recipe_templates`,
  workouts: (uid: string) => `users/${uid}/workout_templates`,
  gyms: (uid: string) => `users/${uid}/gym_profiles`,
  mesocycles: (uid: string) => `users/${uid}/mesocycles`,
  macrocycles: (uid: string) => `users/${uid}/macrocycles`,
  dayAnnotations: (uid: string) => `users/${uid}/nutrition_day_annotations`,
  dietPlan: (uid: string) => `diet_plans/${uid}`,
  /** A goal saved before goals had ids is under the user's own. */
  goal: (uid: string, goalId?: string) => `users/${uid}/goals/${goalId || uid}`,
  analyticsSettings: (uid: string) => `users/${uid}/analytics_settings/analytics_settings`,
  foodLogSettings: (uid: string) => `users/${uid}/food_log_settings/food_log_settings`,
  workoutSettings: (uid: string) => `users/${uid}/workout_settings/workout_settings`,
  /** The users' own exercises, all in one collection. */
  exercises: 'exercise_templates',
  exerciseSettings: (uid: string) => `users/${uid}/exercise_settings`,
  /** What only the user and the functions read. */
  privateSettings: (uid: string) => `users/${uid}/private/settings`,
  strategySettings: (uid: string) => `users/${uid}/nutrition_strategy_settings/nutrition_strategy_settings`,
  checkInRecord: (uid: string) => `users/${uid}/check_in_record/check_in_record`,
  loggingBreak: (uid: string) => `users/${uid}/logging_break/logging_break`,
};

const mine = (collection: string, uid: string) => ({ collection, where: [['author_id', '==', uid]] as const });

const liveOldestFirst = <T extends { date: Date; deletedAt?: Date }>(entries: T[]) =>
  entries.filter((entry) => !entry.deletedAt).sort((a, b) => a.date.getTime() - b.date.getTime());

/**
 * Leaves out a day's Apple Health import when anything was logged in Compound that day, so the same
 * food isn't counted twice. A day with only the import keeps it.
 */
export function withoutDuplicateHealthImports(meals: MealLog[]): MealLog[] {
  const isImport = (meal: MealLog) => meal.mealId === healthKitMealId(meal.dayKey);
  const logged = new Set(meals.filter((meal) => !isImport(meal)).map((meal) => meal.dayKey));
  return meals.filter((meal) => !isImport(meal) || !logged.has(meal.dayKey));
}

export const sources = {
  profile: (uid: string) => documentSource(`users/${uid}`, user),
  sessions: (uid: string) => querySource(mine(paths.sessions(uid), uid), workoutSession),
  meals: (uid: string) => querySource(mine(paths.meals(uid), uid), mealLog, withoutDuplicateHealthImports),
  /** Oldest first, without deleted ones. */
  measurements: (uid: string) => querySource(mine(paths.measurements(uid), uid), bodyMeasurement, liveOldestFirst),
  steps: (uid: string) => querySource(mine(paths.steps(uid), uid), steps, liveOldestFirst),
  foods: (uid: string) => querySource({ collection: paths.foods(uid) }, food),
  recipes: (uid: string) => querySource({ collection: paths.recipes(uid) }, recipeTemplate),
  gyms: (uid: string) => querySource({ collection: paths.gyms(uid) }, gymProfile, (gyms) => gyms.filter(({ deletedAt }) => !deletedAt)),
  /** The workouts the user has made. A mesocycle keeps its own days. */
  workouts: (uid: string) => querySource({ collection: paths.workouts(uid) }, workoutTemplate),
  mesocycles: (uid: string) => querySource({ collection: paths.mesocycles(uid) }, mesocycle),
  macrocycles: (uid: string) => querySource({ collection: paths.macrocycles(uid) }, macrocycle),
  dayAnnotations: (uid: string) => querySource({ collection: paths.dayAnnotations(uid) }, nutritionDayAnnotation),
  /** The user's own exercises. The ones that come with the app are in `features/library/exercises.ts`. */
  exercises: (uid: string) => querySource(mine(paths.exercises, uid), exercise),
  dietPlan: (uid: string) => documentSource(paths.dietPlan(uid), dietPlan),
  goal: (uid: string, goalId?: string) => documentSource(paths.goal(uid, goalId), weightGoal),
  analyticsSettings: (uid: string) => documentSource(paths.analyticsSettings(uid), analyticsSettings),
  foodLogSettings: (uid: string) => documentSource(paths.foodLogSettings(uid), foodLogSettings),
  workoutSettings: (uid: string) => documentSource(paths.workoutSettings(uid), workoutSettings),
  /** The note and rest the user keeps for an exercise, under the exercise's id. */
  exerciseSettings: (uid: string) => querySource({ collection: paths.exerciseSettings(uid) }, exerciseSettings),
  privateSettings: (uid: string) => documentSource(paths.privateSettings(uid), privateUserSettings),
  strategySettings: (uid: string) => documentSource(paths.strategySettings(uid), nutritionStrategySettings),
  checkInRecord: (uid: string) => documentSource(paths.checkInRecord(uid), checkInRecord),
  loggingBreak: (uid: string) => documentSource(paths.loggingBreak(uid), loggingBreak),
  /** Imported by the backend, and only ever shown to the user themselves. */
  stravaActivities: (uid: string) => querySource({ collection: `users/${uid}/strava_activities` }, stravaImportedActivity),
  /** Without anyone the user has blocked. */
  followers: ({ userId, blockedUserIds = [] }: User) =>
    querySource({ collection: 'users', where: [[user.keys.followingIds, 'array-contains', userId]], limit: 200 }, user, (people) =>
      people.filter((person) => !blockedUserIds.includes(person.userId)),
    ),
  /** The people the user follows. */
  following: (profile: User) => {
    const ids = followedIds(profile);
    return ids.length > 0 ? querySource({ collection: 'users', where: [['user_id', 'in', ids]] }, user) : nothing<User>('following');
  },
  /** The newest workouts of the people the user follows. */
  followingSessions: (profile: User) => {
    const ids = followedIds(profile);
    if (ids.length === 0) return nothing<WorkoutSession>('followingSessions');
    return querySource({ collection: 'workout_sessions', isGroup: true, where: [['author_id', 'in', ids]], newestFirstBy: 'date_created', limit: 200 }, workoutSession);
  },
};

/** Firestore's `in` takes 30 values at most, so only the first 30 people are followed live. Anyone blocked is left out first. */
function followedIds({ followingIds = [], blockedUserIds = [] }: User): string[] {
  return [...new Set(followingIds)].filter((id) => !blockedUserIds.includes(id)).slice(0, 30);
}
