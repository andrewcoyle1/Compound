/** The user's settings: what applies until they change something, and what each change writes. */
import { type WorkoutSettings as RuleSettings, DEFAULT_WORKOUT_SETTINGS } from '@maths';

import type { Source } from '@/data/live';
import { paths, sources } from '@/data/sources';
import { removed } from '@/data/store';
import { defaultFoodLog } from '@/features/nutrition/mealDay';
import type { Model, Stored } from '@/models/codec';
import { type FoodLogSettings, type NutritionStrategySettings, foodLogSettings, nutritionStrategySettings } from '@/models/nutrition';
import { type WorkoutSettings, workoutSettings } from '@/models/training';
import { type AnalyticsSettings, analyticsSettings } from '@/models/user';

/** One settings document. `defaults` are the SwiftUI app's, which apply while there is no document. */
export type SettingsDocument<T> = {
  model: Model<any, T>;
  path: (uid: string) => string;
  source: (uid: string) => Source<T | undefined>;
  defaults: Omit<T, 'authorId'>;
};

export const analytics: SettingsDocument<AnalyticsSettings> = {
  model: analyticsSettings,
  path: paths.analyticsSettings,
  source: sources.analyticsSettings,
  defaults: { id: 'analytics_settings', hiddenSectionIds: [] },
};

export const foodLog: SettingsDocument<FoodLogSettings> = {
  model: foodLogSettings,
  path: paths.foodLogSettings,
  source: sources.foodLogSettings,
  defaults: { id: 'food_log_settings', ...defaultFoodLog },
};

export const strategy: SettingsDocument<NutritionStrategySettings> = {
  model: nutritionStrategySettings,
  path: paths.strategySettings,
  source: sources.strategySettings,
  defaults: {
    id: 'nutrition_strategy_settings',
    checkInWeekday: 2,
    fastCheckIn: false,
    partialLoggingEnabled: true,
    weighInEnabled: true,
    fastingEnabled: true,
    loggingBreakEnabled: true,
    estimationMethod: 'standard',
    bmrEquation: 'mifflinStJeor',
    calculationMode: 'dynamic',
    algorithmVersion: 'v1',
    stepInformedUpdates: false,
    predictiveGoalAdjustments: true,
  },
};

/** The rules say null where a document leaves the field out. */
const withoutNulls = <T extends object>(value: T) =>
  Object.fromEntries(Object.entries(value).filter(([, field]) => field !== null)) as { [K in keyof T as null extends T[K] ? never : K]: T[K] };

export const workout: SettingsDocument<WorkoutSettings> = {
  model: workoutSettings,
  path: paths.workoutSettings,
  source: sources.workoutSettings,
  defaults: {
    id: 'workout_settings',
    previousWorkoutReference: 'anyWorkout',
    propagateChanges: true,
    rirTracking: false,
    keepAlive: true,
    showWorkoutTimer: true,
    showBodyweightContribution: false,
    addSmartWarmUps: true,
    smartProgressionApplyInSession: false,
    smartProgressionInitialLogFill: 'smartProgression',
    smartProgressionAdjustmentMode: 'weightFirst',
    restTimerPlaySound: true,
    restTimerVibrate: true,
    ...withoutNulls<RuleSettings>(DEFAULT_WORKOUT_SETTINGS),
  },
};

/**
 * What to merge into the document for `change`: the changed fields alone when it is there, so a change
 * made on another device at the same time is kept, or the whole of it when it isn't, because every
 * client needs the required fields to read it. A field changed to undefined is removed.
 */
export function settingsWrite<T extends object>({ model, defaults }: SettingsDocument<T>, uid: string, current: T | undefined, change: Partial<T>): Stored {
  const next = { ...defaults, authorId: uid, ...current, ...change } as T;
  const stored = model.encode(next);
  if (!current) return stored;
  const keys = model.keys as Record<string, string>;
  return Object.fromEntries(Object.keys(change).map((field) => [keys[field]!, stored[keys[field]!] ?? removed]));
}
