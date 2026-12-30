/** The Nutrition tab's day (`meal_day.dart`). Differences from the Flutter app are listed in docs/specs/react-native/parity.md. */
import { type Macros, planDayTarget, sumMacros } from '@maths';

import { addDays, dayKeyOf, startOfDay } from '@/day';
import { mealMacros } from '@/features/today/day';
import { type MealName, lateMinutes, mealName } from '@/features/today/moments';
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
  quickAddEnabled: false,
};

export const totalsOf = (meals: readonly MealLog[]): Macros => sumMacros(meals.map(mealMacros));

export const totalsOfItems = (items: readonly MealItem[]): Macros => sumMacros(items.map(itemMacros));

export const mealsOnDay = (meals: readonly MealLog[], day: string) =>
  meals.filter(({ dayKey }) => dayKey === day).sort((a, b) => a.date.getTime() - b.date.getTime());

/** The macros a meal's card and the day's meters show, in their order there. */
export const plateMacros = ['protein', 'carbs', 'fat'] as const;
export type PlateMacro = (typeof plateMacros)[number];

/** Atwater's kilocalories in a gram. */
const kcalPerGram: Record<PlateMacro, number> = { protein: 4, carbs: 4, fat: 9 };
/** A macro's share of a meal's bar, by the energy in it. */
export const macroEnergy = (macro: PlateMacro, of: Macros) => Math.max(0, macroOf(macro, of)) * kcalPerGram[macro];

const rowsOnPlate = 3;

/** The foods a meal's card has room to name, and how many more there are. */
export function foodsOnPlate({ items }: MealLog): { shown: MealItem[]; more: number } {
  const shown = items.length > rowsOnPlate ? items.slice(0, rowsOnPlate - 1) : items;
  return { shown, more: items.length - shown.length };
}

export type DayFigure = { /** Nothing eaten is all still to eat; without a target there is only what was eaten. */ kind: 'left' | 'toEat' | 'over' | 'eaten'; calories: number };

/** The day's one big figure. */
export function dayFigure(eaten: Macros, target: Macros | undefined): DayFigure {
  if (!target || target.calories <= 0) return { kind: 'eaten', calories: eaten.calories };
  // Rounded as each is shown, so the two never disagree by one.
  const left = Math.round(target.calories - eaten.calories);
  return { kind: left < 0 ? 'over' : eaten.calories > 0 ? 'left' : 'toEat', calories: Math.abs(left) };
}

/** Whether a target is reached, by the figures as they are shown. */
export const isMet = (eaten: number, target: number) => target > 0 && Math.round(eaten) >= Math.round(target);

/**
 * The next meal of the same day last week that hasn't been eaten today, and when to log it: now, or its own time when now
 * would make it another meal. One whose time is long gone isn't offered.
 */
export function mealToRepeat(meals: readonly MealLog[], now: Date): { name: MealName; meal: MealLog; at: Date } | undefined {
  const today = dayKeyOf(now);
  const eaten = mealsOnDay(meals, today).map(({ date }) => mealName(date));
  for (const meal of mealsOnDay(meals, addDays(today, -7))) {
    const name = mealName(meal.date);
    const same = eaten.indexOf(name);
    if (same >= 0) {
      // Each meal today stands for one of last week's, so a second snack is still offered.
      eaten.splice(same, 1);
      continue;
    }
    const planned = startOfDay(today);
    planned.setHours(meal.date.getHours(), meal.date.getMinutes());
    if (meal.items.length === 0 || now.getTime() - planned.getTime() > lateMinutes * 60_000) continue;
    return { name, meal, at: mealName(now) === name ? now : planned };
  }
  return undefined;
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

export const itemMacros = (item: MealItem): Macros => ({
  calories: item.nutrients.calories ?? 0,
  proteinGrams: item.nutrients.protein ?? 0,
  carbGrams: item.nutrients.carbs ?? 0,
  fatGrams: item.nutrients.fat_total ?? 0,
});
