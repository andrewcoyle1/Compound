import type { Macros } from '@maths';

import * as format from '@/format';
import { type MessageKey, formatNumber, locale, t } from '@/l10n';
import type { MealItem, NutrientMap, RecipeIngredient } from '@/models/nutrition';

import type { Estimate } from './foodEstimates';
import { type Macro, itemMacros } from './mealDay';

export const macroName: Record<Macro, MessageKey> = {
  calories: 'nutritionOverviewCalories',
  fat: 'nutritionMacroFat',
  protein: 'nutritionMacroProtein',
  carbs: 'nutritionMacroCarbs',
};

/** A line can break only after a dot, so a figure stays with its unit. */
const joined = (figures: string[]) => figures.map((figure) => figure.replaceAll(' ', '\u00a0')).join('\u00a0· ');

const macroFigures = ({ proteinGrams, fatGrams, carbGrams }: Macros) => [
  t('nutritionItemProtein', { grams: format.grams(proteinGrams) }),
  t('nutritionItemFat', { grams: format.grams(fatGrams) }),
  t('nutritionItemCarbs', { grams: format.grams(carbGrams) }),
];

/** "31 g P · 12 g F · 42 g C" */
export const macroLine = (macros: Macros) => joined(macroFigures(macros));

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
