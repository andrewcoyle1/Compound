/** What the meal logger offers for a meal, and what a tap does to the plate. The Flutter app only listed what was eaten last. */
import { addDays } from '@/day';
import { type MealName, mealName } from '@/features/today/moments';
import type { MealItem, MealLog } from '@/models/nutrition';

import { withAmount } from './logMeal';
import { itemMacros } from './mealDay';
import { foodKey } from './portions';

// What follows is Compound's own choice, not a finding.

/** How far back what is usual is looked for, so a habit that has ended drops out. */
const usualDays = 56;
/** A meal of one food is that food, which has a tile of its own. */
const fewestFoods = 2;
export const mostUsualMeals = 4;
export const mostUsualFoods = 6;

/** The meals of a name in the weeks before a day, newest first. */
const usualTimes = (meals: readonly MealLog[], name: MealName, day: string) =>
  meals
    .filter(({ dayKey, date }) => dayKey < day && dayKey >= addDays(day, -usualDays) && mealName(date) === name)
    .sort((a, b) => b.date.getTime() - a.date.getTime());

export type UsualMeal = { /** The same foods are the same meal, whatever their amounts. */ key: string; /** As it was last eaten, each food once. */ items: MealItem[]; times: number };

/** The meals of these foods eaten most often under a name. The one from the same day last week is first. */
export function usualMeals(meals: readonly MealLog[], name: MealName, day: string): UsualMeal[] {
  const usual = new Map<string, UsualMeal>();
  const before = usualTimes(meals, name, day);
  const keyOf = (items: readonly MealItem[]) => items.map(foodKey).sort().join('\n');
  for (const meal of before) {
    const items = onceEach(meal.items);
    if (items.length < fewestFoods) continue;
    const key = keyOf(items);
    const known = usual.get(key);
    if (known) known.times++;
    else usual.set(key, { key, items, times: 1 });
  }
  const lastWeek = before.find(({ dayKey }) => dayKey === addDays(day, -7));
  const first = lastWeek && keyOf(onceEach(lastWeek.items));
  // A stable sort: those eaten as often stay newest first.
  return [...usual.values()].sort((a, b) => Number(b.key === first) - Number(a.key === first) || b.times - a.times).slice(0, mostUsualMeals);
}

/** The keys of the foods eaten most often in the meals of a name, those eaten as often newest first. */
export function usualFoods(meals: readonly MealLog[], name: MealName, day: string): string[] {
  const times = new Map<string, number>();
  for (const { items } of usualTimes(meals, name, day)) {
    for (const key of new Set(items.map(foodKey))) times.set(key, (times.get(key) ?? 0) + 1);
  }
  return [...times].sort(([, a], [, b]) => b - a).map(([key]) => key);
}

/** The two foods a meal is named by, those with the most energy, and the names of the rest. */
export function mealFoods(items: readonly MealItem[]): { first: string; second?: string; rest: string[] } {
  const [first, second, ...rest] = [...items].sort((a, b) => itemMacros(b).calories - itemMacros(a).calories).map(({ displayName }) => displayName);
  return { first: first ?? '', second, rest };
}

// The plate

/** Each food once, with all of it that was there: the logger has one tile for a food. */
export function onceEach(items: readonly MealItem[]): MealItem[] {
  const once = new Map<string, MealItem>();
  for (const item of items) {
    const key = foodKey(item);
    const known = once.get(key);
    once.set(key, known ? together(known, item) : item);
  }
  return [...once.values()];
}

/** In the first one's unit. */
function together(item: MealItem, other: MealItem): MealItem {
  if (item.amount <= 0) return other;
  const size = (of: MealItem) => of.resolvedGrams ?? of.resolvedMilliliters;
  const [base, more] = [size(item), size(other)];
  const added = item.unit === other.unit ? other.amount / item.amount : base && more ? more / base : 0;
  return withAmount(item, item.amount * (1 + added));
}

export const onPlate = (plate: readonly MealItem[], key: string) => plate.find((item) => foodKey(item) === key);

/** With a food in place of what was there of it, or after the rest. */
export const put = (plate: readonly MealItem[], item: MealItem): MealItem[] =>
  onPlate(plate, foodKey(item)) ? plate.map((one) => (foodKey(one) === foodKey(item) ? item : one)) : [...plate, item];

export const without = (plate: readonly MealItem[], key: string) => plate.filter((item) => foodKey(item) !== key);

export const isTaken = (plate: readonly MealItem[], { items }: UsualMeal) => items.every((item) => onPlate(plate, foodKey(item)));

/** With a usual meal's foods on it, or off it when they were all there. Another usual meal makes way, but foods picked by themselves stay. */
export function taken(plate: readonly MealItem[], meal: UsualMeal, others: readonly UsualMeal[], newId: () => string): MealItem[] {
  const off = (from: readonly MealItem[], { items }: UsualMeal) => items.reduce<readonly MealItem[]>((left, item) => without(left, foodKey(item)), from);
  if (isTaken(plate, meal)) return [...off(plate, meal)];
  const kept = others.filter((one) => one.key !== meal.key && isTaken(plate, one)).reduce(off, plate);
  // A food picked by itself keeps the amount it has.
  return meal.items.reduce<MealItem[]>((left, item) => (onPlate(left, foodKey(item)) ? left : [...left, { ...item, itemId: newId() }]), [...kept]);
}

/** The next amount up or down: big enough steps to get there in a few taps, small enough to be right. */
export function nudged(value: number, unit: string, by: 1 | -1): number {
  // Down from 100 is a step of the amounts under it.
  const from = by > 0 ? value : value - Number.EPSILON * 1000;
  const step = unit === 'g' || unit === 'ml' ? (from >= 100 ? 25 : from >= 20 ? 10 : 1) : unit === 'serving' ? 0.5 : 1;
  return Math.max(0, Math.round((value + by * step) * 100) / 100);
}

