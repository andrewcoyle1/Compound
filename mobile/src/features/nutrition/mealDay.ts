/** The Nutrition tab's day (`meal_day.dart`). Differences from the Flutter app are listed in docs/specs/react-native/parity.md. */
import { type Macros, planDayTarget, sumMacros } from '@maths';

import { dayKeyOf, startOfDay } from '@/day';
import { mealMacros } from '@/features/today/day';
import type { DietPlan, FoodLogSettings, MealItem, MealLog } from '@/models/nutrition';

export type Macro = 'calories' | 'fat' | 'protein' | 'carbs';
/** The order every row of macros keeps. */
export const macros: readonly Macro[] = ['calories', 'fat', 'protein', 'carbs'];
const fields = { calories: 'calories', fat: 'fatGrams', protein: 'proteinGrams', carbs: 'carbGrams' } as const;
export const macroOf = (macro: Macro, of: Macros) => of[fields[macro]];

export type FoodLog = Omit<FoodLogSettings, 'id' | 'authorId'>;
/** How the food log looks until it is customized. */
export const defaultFoodLog: FoodLog = {
  showOverages: false,
  showsFoodTimestamps: true,
  showHourlyMacroTotals: true,
  showCalendarWeekBanner: true,
  premove: false,
  timestampSide: 'left',
  showAddFoodsButton: true,
  startHour: 7,
  endHour: 23,
  hideFoodDetails: false,
  hideEmptyHours: false,
  showBrandedFoods: true,
  showOpenFoodFactsFoods: true,
  showFoodImageInTimeline: true,
  showCaloriesInTimeline: true,
  showMacrosInTimeline: true,
  showFoodImageInLogger: true,
  showCaloriesInLogger: true,
  showMacrosInLogger: true,
  showPortionInLogger: true,
  showCaloriesRing: true,
  showProteinRing: true,
  showFatRing: true,
  showCarbsRing: true,
  autoSetCurrentTime: false,
  favouriteMeasurements: ['g', 'oz', 'ml', 'cup', 'serving'],
  favouriteFoodIds: [],
  favouriteRecipeIds: [],
  quickAddEnabled: true,
};

export const totalsOf = (meals: readonly MealLog[]): Macros => sumMacros(meals.map(mealMacros));

export const mealsOnDay = (meals: readonly MealLog[], day: string) =>
  meals.filter(({ dayKey }) => dayKey === day).sort((a, b) => a.date.getTime() - b.date.getTime());

export type TimelineHour = { hour: Date; meals: MealLog[] };

/** The hours the settings show, and any other with a meal in it. */
export function timelineHours(day: string, meals: readonly MealLog[], { hideEmptyHours, startHour, endHour }: FoodLog): TimelineHour[] {
  const hours = new Map<number, MealLog[]>();
  if (!hideEmptyHours) {
    for (let hour = startHour; hour <= endHour; hour++) {
      const at = startOfDay(day);
      at.setHours(hour);
      hours.set(at.getTime(), []);
    }
  }
  for (const meal of mealsOnDay(meals, day)) {
    const at = new Date(meal.date);
    at.setMinutes(0, 0, 0);
    hours.set(at.getTime(), [...(hours.get(at.getTime()) ?? []), meal]);
  }
  return [...hours].sort(([a], [b]) => a - b).map(([hour, inHour]) => ({ hour: new Date(hour), meals: inHour }));
}

/** A day may pass its calorie goal by this much and still have met it. */
export const calorieGrace = 100;

export type CalorieDay = { day: string; fraction: number; state: 'logged' | 'progress' | 'met' | 'over' };

/** How each logged day stands against its calorie goal. */
export function calorieDays(meals: readonly MealLog[], plan: DietPlan | undefined): CalorieDay[] {
  const eaten = new Map<string, number>();
  for (const meal of meals) eaten.set(meal.dayKey, (eaten.get(meal.dayKey) ?? 0) + mealMacros(meal).calories);
  return [...eaten].map(([day, calories]) => {
    const goal = plan && planDayTarget(plan.days, day)?.calories;
    if (!goal || goal <= 0) return { day, fraction: 1, state: 'logged' };
    const state = calories > goal + calorieGrace ? 'over' : calories >= goal ? 'met' : 'progress';
    return { day, fraction: Math.min(Math.max(calories / goal, 0), 1), state };
  });
}

/** What is left of a target. Past it that is nothing, unless overages are shown. */
export const remaining = (eaten: number, target: number, showsOverages: boolean) => (showsOverages ? target - eaten : Math.max(target - eaten, 0));

export const itemMacros = (item: MealItem): Macros => ({
  calories: item.nutrients.calories ?? 0,
  proteinGrams: item.nutrients.protein ?? 0,
  carbGrams: item.nutrients.carbs ?? 0,
  fatGrams: item.nutrients.fat_total ?? 0,
});

export const isToday = (day: string, now: Date) => day === dayKeyOf(now);
