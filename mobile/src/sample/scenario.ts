import { Settings } from 'react-native';

import { weekStartOf } from '@maths';

import { addDays, dayKeyOf, firstWeekday } from '@/day';
import { sampleUser } from '@/features/auth/auth';
import { emptyMeal } from '@/features/nutrition/logMeal';
import { type Workout, reduce, startWorkout } from '@/features/workout/model';
import type { MealLog } from '@/models/nutrition';
import type { Route, Sheet } from '@/routes';

import { meals } from './documents';
import { pullDay } from './workout';

const scenarios = [
  'today', 'workout', 'rest', 'keypad', 'minimized', 'methodInfo', 'signIn', 'checkIn', 'newAccount', 'weeklyReview', 'history', 'workoutDetail', 'training',
  'workouts', 'workoutPlan', 'customWorkout', 'mesocycles', 'prebuiltMesocycle', 'macrocycles',
  'exercises', 'exercise', 'exerciseCharts', 'exerciseRecords',
  'nutrition', 'meal', 'nutritionOverview', 'foods', 'food', 'recipe',
  'progress', 'nutritionAnalytics', 'expenditure', 'energyBalance', 'weightTrend', 'goalProgress', 'weighInHabit', 'muscle', 'muscleBalance', 'ratio',
  'profile', 'settings', 'units', 'foodLogSettings', 'expenditureSettings', 'workoutSettings', 'restTimer', 'timerDuration',
  'logWeight', 'logMeasurement', 'timelineActions', 'itemAmount', 'createFood', 'createRecipe', 'logMeal', 'addFood',
] as const;
export type Scenario = (typeof scenarios)[number];

const squat = 'system-barbell-squat';

/** The tab a scenario opens on, when it isn't Today. */
export const scenarioTab = (scenario: Scenario) => (scenario === 'training' || scenario === 'nutrition' || scenario === 'progress' ? scenario : undefined);

/** The screen a scenario opens on top of Today. */
export function scenarioRoute(scenario: Scenario): Route | undefined {
  switch (scenario) {
    case 'weeklyReview':
      return { screen: 'weeklyReview', week: addDays(weekStartOf(dayKeyOf(new Date()), firstWeekday()), -7) };
    case 'history':
      return { screen: 'workoutHistory' };
    case 'workoutDetail':
      return { screen: 'workoutDetail', sessionId: 'sample-session-1' };
    case 'workouts':
    case 'mesocycles':
    case 'macrocycles':
      return { screen: scenario };
    case 'workoutPlan':
      return { screen: 'workoutPlan', workoutId: 'sample-legs', mesocycleId: 'sample-mesocycle', microcycle: 6, isPreview: true };
    case 'customWorkout':
      return { screen: 'workoutPlan', workoutId: 'sample-quick-push' };
    case 'prebuiltMesocycle':
      return { screen: 'prebuiltMesocycle', mesocycleId: 'program-push-pull-legs' };
    case 'exercises':
      return { screen: 'exercises' };
    case 'exercise':
      return { screen: 'exerciseDetail', exerciseId: squat };
    case 'exerciseCharts':
      return { screen: 'exerciseDetail', exerciseId: squat, opensOn: 'charts' };
    case 'exerciseRecords':
      return { screen: 'exerciseDetail', exerciseId: squat, opensOn: 'records' };
    case 'meal':
      return { screen: 'mealDetail', mealId: `sample-meal-${dayKeyOf(new Date())}-1` };
    case 'itemAmount': {
      const mealId = `sample-meal-${dayKeyOf(new Date())}-1`;
      return { screen: 'mealItemAmount', mealId, itemId: `${mealId}-0` };
    }
    case 'nutritionOverview':
      return { screen: 'nutritionOverview', day: dayKeyOf(new Date()) };
    case 'foods':
      return { screen: 'foods' };
    case 'createFood':
      return { screen: 'foods', isCreating: true };
    case 'createRecipe':
      return { screen: 'recipes', isCreating: true };
    case 'food':
      return { screen: 'foodDetail', foodId: 'sample-food-rolled-oats' };
    case 'recipe':
      return { screen: 'recipeDetail', recipeId: 'sample-recipe-overnight-oats' };
    case 'nutritionAnalytics':
      return { screen: 'progressSection', section: 'nutrition' };
    case 'expenditure':
    case 'energyBalance':
    case 'weightTrend':
    case 'goalProgress':
    case 'weighInHabit':
      return { screen: 'metric', metric: { of: scenario } };
    case 'muscle':
      return { screen: 'metric', metric: { of: 'muscle', muscle: 'quads' } };
    case 'ratio':
      return { screen: 'metric', metric: { of: 'ratio', ratio: 'waistToHeight' } };
    case 'muscleBalance':
      return { screen: 'muscleBalance' };
    case 'profile':
    case 'settings':
      return { screen: scenario };
    case 'units':
    case 'restTimer':
    case 'timerDuration':
      return { screen: 'settings', page: scenario };
    case 'foodLogSettings':
      return { screen: 'settings', page: 'foodLog' };
    case 'expenditureSettings':
      return { screen: 'settings', page: 'expenditure' };
    case 'workoutSettings':
      return { screen: 'settings', page: 'workout' };
    default:
      return undefined;
  }
}

/** The plate a scenario opens the meal logger with. */
export function scenarioPlate(scenario: Scenario): MealLog | undefined {
  if (scenario !== 'logMeal' && scenario !== 'addFood') return undefined;
  const plate = emptyMeal(sampleUser.uid, 'sample-plate', new Date());
  const [breakfast] = scenario === 'logMeal' ? meals(new Date()) : [];
  return { ...plate, items: breakfast?.items ?? [] };
}

/** The sheet a scenario opens over Today. */
export function scenarioSheet(scenario: Scenario): Sheet | undefined {
  if (scenario === 'logWeight') return { sheet: 'logWeight' };
  if (scenario === 'timelineActions') return { sheet: 'timelineActions', day: dayKeyOf(new Date()) };
  return scenario === 'logMeasurement' ? { sheet: 'logMeasurement', site: 'waistCircumference' } : undefined;
}

/**
 * The state to open in, for screenshots: `xcrun simctl launch <udid> <bundle id> -scenario rest`.
 * Launch arguments reach the app as user defaults.
 */
export function launchScenario(): Scenario {
  const name: unknown = Settings.get('scenario');
  return scenarios.find((scenario) => scenario === name) ?? 'today';
}

export function scenarioWorkout(scenario: Scenario, now: number): Workout | undefined {
  if (!['workout', 'rest', 'keypad', 'minimized'].includes(scenario)) return undefined;
  const fresh = startWorkout(pullDay, now - 11 * 60 * 1000);
  if (scenario === 'workout') return fresh;
  const logged = (['t-bar-row-1', 't-bar-row-2'] as const).reduce(
    (workout, setId) => reduce(workout, { type: 'log', setId, now: now - 30 * 1000 }),
    reduce(fresh, { type: 'dismissNote' }),
  );
  if (scenario === 'keypad') {
    return reduce(reduce(logged, { type: 'skipRest' }), { type: 'openKeypad', setId: 't-bar-row-3', field: 'weight' });
  }
  return logged;
}
