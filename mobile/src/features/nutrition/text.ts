import type { Macros } from '@maths';

import { addDays, startOfDay } from '@/day';
import * as format from '@/format';
import { type MessageKey, formatNumber, locale, t } from '@/l10n';
import type { MealItem, MealLog, NutrientMap, RecipeIngredient } from '@/models/nutrition';

import type { Estimate } from './foodEstimates';
import { type Macro, itemMacros } from './mealDay';

export const macroName: Record<Macro, MessageKey> = {
  calories: 'nutritionOverviewCalories',
  fat: 'nutritionMacroFat',
  protein: 'nutritionMacroProtein',
  carbs: 'nutritionMacroCarbs',
};

const joined = format.unbroken;

const macroFigures = ({ proteinGrams, fatGrams, carbGrams }: Macros) => [
  t('nutritionItemProtein', { grams: format.grams(proteinGrams) }),
  t('nutritionItemFat', { grams: format.grams(fatGrams) }),
  t('nutritionItemCarbs', { grams: format.grams(carbGrams) }),
];

/** "31 g P · 12 g F · 42 g C" */
export const macroLine = (macros: Macros) => joined(macroFigures(macros));

/** "31 P · 42 C · 12 F", in grams, where there is no room to say so. */
export const macroInitials = ({ proteinGrams, carbGrams, fatGrams }: Macros) =>
  t('nutritionMacroInitials', { protein: formatNumber(proteinGrams), carbs: formatNumber(carbGrams), fat: formatNumber(fatGrams) });

const weekday = (at: Date) => at.toLocaleDateString(locale, { weekday: 'long' });
const capitalized = (text: string) => text.charAt(0).toLocaleUpperCase(locale) + text.slice(1);

/** The day the screen is on: "Tuesday" today and through the week before, "Yesterday", then "Dec 14". */
export function dayTitle(day: string, today: string): string {
  if (day === addDays(today, -1)) return t('metricYesterday');
  return day <= today && day > addDays(today, -7) ? capitalized(weekday(startOfDay(day))) : format.dayMonth(startOfDay(day));
}

/** "Last Tuesday's Dinner" */
export const lastWeekTitle = (meal: string, at: Date) => t('nutritionLastWeekMeal', { meal, weekday: weekday(at) });

/** A meal's foods in a line: "Rice, Chicken, Avocado". */
export const foodNames = ({ items }: MealLog) => items.map(({ displayName }) => displayName).join(', ');

/** "150 g". A recipe is logged in servings, which are stored in English. */
export const itemAmount = ({ amount, unit }: MealItem) =>
  unit === 'serving' ? t('recipeDetailServingCount', { servings: formatNumber(amount, 2), count: amount }) : format.nutrient(amount, unit, 2);

export function itemDetail(item: MealItem, shows: { calories: boolean; macros: boolean; /** On unless said otherwise. */ amount?: boolean }): string {
  const eaten = itemMacros(item);
  return joined([
    ...(shows.calories ? [format.kcal(eaten.calories)] : []),
    ...(shows.macros ? macroFigures(eaten) : []),
    ...(shows.amount === false ? [] : [itemAmount(item)]),
  ]);
}

/** Only the figures there are: a missing one is not a zero. */
export const knownMacros = ({ calories, protein, fat_total: fat, carbs }: NutrientMap) =>
  joined([
    ...(calories === undefined ? [] : [format.kcal(calories)]),
    ...(protein === undefined ? [] : [t('nutritionItemProtein', { grams: format.grams(protein) })]),
    ...(fat === undefined ? [] : [t('nutritionItemFat', { grams: format.grams(fat) })]),
    ...(carbs === undefined ? [] : [t('nutritionItemCarbs', { grams: format.grams(carbs) })]),
  ]);

export const estimateDetail = ({ amountGrams, calories, proteinGrams, fatGrams, carbGrams }: Estimate) =>
  [joined([format.grams(amountGrams)]), knownMacros({ calories, protein: proteinGrams, fat_total: fatGrams, carbs: carbGrams })].filter(Boolean).join('\u00a0· ');

export function ingredientUnit(amount: number, unit: RecipeIngredient['unit']): string {
  const value = formatNumber(amount, 1);
  if (unit === 'units') return t('unitPieces', { value, count: amount });
  return unit === 'milliliters' ? t('unitMilliliters', { value }) : t('unitGrams', { value });
}

/** A unit beside an amount that is being typed. A recipe's is stored in English. */
export const unitName = (unit: string) => (unit === 'serving' ? t('recipeAmountServings').toLocaleLowerCase(locale) : unit);
