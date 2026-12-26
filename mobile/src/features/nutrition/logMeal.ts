/** Logging a meal and changing one that was logged (`meal_logging.dart`, `nutrition_day_bloc.dart`, `timeline_day_cubit.dart`). */
import type { Macros } from '@maths';

import { paths } from '@/data/sources';
import { dayKeyOf, startOfDay } from '@/day';
import { locale } from '@/l10n';
import type { Stored } from '@/models/codec';
import { type MealItem, type MealLog, mealLog } from '@/models/nutrition';

import { mealsOnDay, totalsOf } from './mealDay';
import { type Amount, type ServingUnit, scaled } from './portions';

// When it was eaten

/** For a meal logged from a screen's +: now on today, else midday, so it lands on the day being looked at. */
export function timeOnDay(day: string, now: Date): Date {
  if (day === dayKeyOf(now)) return now;
  const midday = startOfDay(day);
  midday.setHours(12);
  return midday;
}

/** For a meal logged from an hour's +: that hour, or now when the settings ask for it and the hour is today. */
export const timeInHour = (hour: Date, now: Date, usesCurrentTime: boolean): Date => (usesCurrentTime && dayKeyOf(hour) === dayKeyOf(now) ? now : hour);

export const emptyMeal = (uid: string, mealId: string, date: Date): MealLog => ({ mealId, authorId: uid, dayKey: dayKeyOf(date), date, items: [] });

/** The meal at another time, on that time's day. */
export const movedTo = (meal: MealLog, date: Date): MealLog => ({ ...meal, date, dayKey: dayKeyOf(date) });

/** The same foods as a new meal. */
export const copied = (meal: MealLog, mealId: string, date: Date): MealLog => movedTo({ ...meal, mealId }, date);

/** A day's meals as new ones on another day, each at its own time. */
export const copiedDay = (meals: readonly MealLog[], day: string, newId: () => string): MealLog[] =>
  meals.map((meal) => {
    const date = startOfDay(day);
    date.setHours(meal.date.getHours(), meal.date.getMinutes());
    return copied(meal, newId(), date);
  });

// Amounts

/** Far above any portion, so an absurd figure can't take a nutrient to infinity. */
const mostEntered = 1_000_000;

/** A number typed in either decimal style; `undefined` for a blank or anything that isn't a usable one. */
export function enteredFigure(text: string): number | undefined {
  const typed = text.trim().replace(',', '.');
  const value = Number(typed);
  return typed !== '' && Number.isFinite(value) && value >= 0 ? Math.min(value, mostEntered) : undefined;
}

/** The same with nothing usable as 0. */
export const enteredAmount = (text: string): number => enteredFigure(text) ?? 0;

/** An amount as its field shows it: the locale's decimal mark and no thousands separators. */
export const amountText = (value: number) => value.toLocaleString(locale, { maximumFractionDigits: 2, useGrouping: false });

/** The amount counted in another unit: one of a serving unit, or the same quantity in grams or milliliters. */
export function inUnit({ value, unit }: Amount, next: ServingUnit | undefined): Amount {
  if (next?.name === unit?.name) return { value, unit };
  return next ? { value: 1, unit: next } : { value: Math.round(value * (unit?.size ?? 1) * 10) / 10 };
}

/** The item with its amount corrected, and everything it holds scaled to it. */
export function withAmount(item: MealItem, amount: number): MealItem {
  const factor = item.amount > 0 ? amount / item.amount : 0;
  return {
    ...item,
    amount,
    ...(item.resolvedGrams === undefined ? {} : { resolvedGrams: item.resolvedGrams * factor }),
    ...(item.resolvedMilliliters === undefined ? {} : { resolvedMilliliters: item.resolvedMilliliters * factor }),
    nutrients: scaled(item.nutrients, factor),
  };
}

// The plate

/** What the logger's totals cover: the plate, or its whole day. */
export type Scope = 'plate' | 'day';

/** The plate and, for its day, the other meals logged then. */
export const mealsInScope = (plate: MealLog, logged: readonly MealLog[], scope: Scope): MealLog[] =>
  scope === 'plate' ? [plate] : [...mealsOnDay(logged, plate.dayKey).filter(({ mealId }) => mealId !== plate.mealId), plate];

export const totalsInScope = (plate: MealLog, logged: readonly MealLog[], scope: Scope): Macros => totalsOf(mealsInScope(plate, logged, scope));

// Quick add

export type QuickAdd = {
  name: string;
  energy: string;
  energyUnit: 'kcal' | 'kJ';
  protein: string;
  carbs: string;
  fat: string;
  alcohol: string;
  macroUnit: 'g' | 'oz';
};
export const emptyQuickAdd: QuickAdd = { name: '', energy: '', energyUnit: 'kcal', protein: '', carbs: '', fat: '', alcohol: '', macroUnit: 'g' };

export const kilojoulesPerKilocalorie = 4.184;
const gramsPerOunce = 28.349523125;

const gramsOf = (typed: string, { macroUnit }: QuickAdd) => enteredAmount(typed) * (macroUnit === 'oz' ? gramsPerOunce : 1);

/** What the macros add up to by the Atwater factors, in whole kilocalories. */
export const macroKilocalories = (form: QuickAdd) =>
  Math.round(gramsOf(form.protein, form) * 4 + gramsOf(form.carbs, form) * 4 + gramsOf(form.fat, form) * 9 + gramsOf(form.alcohol, form) * 7);

/** The same in the unit of the energy field. */
export const macroEnergy = (form: QuickAdd) =>
  form.energyUnit === 'kJ' ? Math.round(macroKilocalories(form) * kilojoulesPerKilocalorie) : macroKilocalories(form);

/**
 * What quick add logs, once there is a name and some energy: energy typed wins over the macros'.
 * A macro left blank is absent, not zero. Alcohol only counts toward the energy.
 */
export function quickAddItem(form: QuickAdd, newId: () => string): MealItem | undefined {
  const typed = enteredAmount(form.energy) / (form.energyUnit === 'kJ' ? kilojoulesPerKilocalorie : 1);
  const calories = typed || macroKilocalories(form);
  const displayName = form.name.trim();
  if (!displayName || calories <= 0) return undefined;
  const macros = { protein: gramsOf(form.protein, form), carbs: gramsOf(form.carbs, form), fat_total: gramsOf(form.fat, form) };
  return {
    itemId: newId(), sourceType: 'quick_add', sourceId: newId(), displayName, amount: 1, unit: 'serving',
    nutrients: { calories, ...Object.fromEntries(Object.entries(macros).filter(([, grams]) => grams > 0)) },
  };
}

// What is saved

/** A document to write, or without `stored` to delete. */
export type Change = { path: string; stored?: Stored };

const pathOf = (meal: MealLog) => `${paths.meals(meal.authorId)}/${meal.mealId}`;
export const mealSaved = (meal: MealLog): Change => ({ path: pathOf(meal), stored: mealLog.encode(meal) });
export const mealDeleted = (meal: MealLog): Change => ({ path: pathOf(meal) });

/** The meal without one of its foods; gone when it was the last. */
export function itemDeleted(meal: MealLog, itemId: string): Change {
  const items = meal.items.filter((item) => item.itemId !== itemId);
  return items.length > 0 ? mealSaved({ ...meal, items }) : mealDeleted(meal);
}

export const itemChanged = (meal: MealLog, changed: MealItem): Change =>
  mealSaved({ ...meal, items: meal.items.map((item) => (item.itemId === changed.itemId ? changed : item)) });

// The draft

/** A plate as kept on the device. */
export const encodeDraft = (meal: MealLog): string => JSON.stringify(mealLog.encode(meal));

/** `undefined` for one this build can't read, which is only a plate to fill again. */
export function decodeDraft(kept: string | undefined): MealLog | undefined {
  if (!kept) return undefined;
  try {
    const stored = JSON.parse(kept) as Stored;
    const { date } = mealLog.keys;
    return mealLog.decode({ ...stored, [date]: new Date(stored[date] as string) });
  } catch {
    return undefined;
  }
}
