import { median } from './numbers.ts';

/** When a day of food looks short enough to ask about. Every number is Compound's own choice. */
export const SHORT_FOOD_DAY = {
  /** Under this share of the usual, whatever was logged. */
  farUnder: 0.6,
  /** Under this share, with a lunch or a dinner missing that is there most days. */
  under: 0.85,
  /** The usual is the middle of this many full days... */
  usualDays: 14,
  /** ...out of this many days before the one asked about... */
  windowDays: 28,
  /** ...and it takes this many before there is a usual. */
  leastDays: 7,
  /** The share of those days that is "most". */
  mostDays: 0.7,
  /** The same answer this many times running, or none, and the question rests... */
  running: 2,
  /** ...for this many days. */
  restDays: 14,
} as const;

/** Breakfast is skipped too often to miss, and a snack has no time of its own. */
export type MainMeal = 'lunch' | 'dinner';

const MAIN_MEALS: readonly MainMeal[] = ['lunch', 'dinner'];

export interface PastFoodDay {
  /** 1 is the day before the one asked about. */
  daysBefore: number;
  kcal: number;
  /** The main meals in it, or `null` where the log has no times. */
  meals: readonly MainMeal[] | null;
}

export interface FoodDayAskedAbout {
  kcal: number;
  /** That day's own target, or `null` without a plan: a low day that was planned isn't short. */
  target: number | null;
  meals: readonly MainMeal[] | null;
}

export interface ShortFoodDay {
  asks: boolean;
  /** What they usually log, or `null` until there are enough full days. */
  usual: number | null;
  /** The main meals that are there most days and weren't on this one. */
  missing: MainMeal[];
}

/** Whether a day looks short. `past` holds full days only, in any order. */
export function shortFoodDay(day: FoodDayAskedAbout, past: readonly PastFoodDay[]): ShortFoodDay {
  const recent = past
    .filter((d) => d.daysBefore >= 1 && d.daysBefore <= SHORT_FOOD_DAY.windowDays)
    .sort((a, b) => a.daysBefore - b.daysBefore)
    .slice(0, SHORT_FOOD_DAY.usualDays);
  if (recent.length < SHORT_FOOD_DAY.leastDays) return { asks: false, usual: null, missing: [] };
  const usual = median(recent.map((d) => d.kcal))!;
  const missing = missingMeals(day.meals, recent);
  const base = Math.min(usual, day.target ?? usual);
  const isShort =
    day.kcal < SHORT_FOOD_DAY.farUnder * base || (day.kcal < SHORT_FOOD_DAY.under * base && missing.length > 0);
  return { asks: day.kcal > 0 && isShort, usual, missing };
}

function missingMeals(meals: readonly MainMeal[] | null, recent: readonly PastFoodDay[]): MainMeal[] {
  const timed = recent.flatMap((d) => (d.meals === null ? [] : [d.meals]));
  if (meals === null || timed.length < SHORT_FOOD_DAY.leastDays) return [];
  return MAIN_MEALS.filter(
    (meal) =>
      !meals.includes(meal) && timed.filter((m) => m.includes(meal)).length >= SHORT_FOOD_DAY.mostDays * timed.length,
  );
}

export interface PastAnswer {
  /** How long ago it was asked, in days. */
  daysAgo: number;
  /** `ignored` is a question that was shown and left. */
  answer: 'yes' | 'missed' | 'ignored';
}

/** Whether the question rests: the last two answers were both yes, or both none, less than two weeks ago. */
export function shortFoodDayRests(answers: readonly PastAnswer[]): boolean {
  const last = [...answers].sort((a, b) => a.daysAgo - b.daysAgo).slice(0, SHORT_FOOD_DAY.running);
  const latest = last[0];
  return (
    latest !== undefined &&
    last.length === SHORT_FOOD_DAY.running &&
    latest.answer !== 'missed' &&
    last.every((a) => a.answer === latest.answer) &&
    latest.daysAgo <= SHORT_FOOD_DAY.restDays
  );
}

export interface MealFigures {
  kcal: number;
  protein: number;
  carbs: number;
  fat: number;
}

/** A usual lunch or dinner: the middle of the last fourteen, each figure on its own. `past` is newest first. */
export function usualMeal(past: readonly MealFigures[]): MealFigures | null {
  const last = past.slice(0, SHORT_FOOD_DAY.usualDays);
  if (last.length === 0) return null;
  return {
    kcal: median(last.map((m) => m.kcal))!,
    protein: median(last.map((m) => m.protein))!,
    carbs: median(last.map((m) => m.carbs))!,
    fat: median(last.map((m) => m.fat))!,
  };
}
