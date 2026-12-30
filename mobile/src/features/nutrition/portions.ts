/** A food or recipe as something eaten: its serving units, and the meal item an amount of it makes (`food_meal_item.dart`, `recipe_meal_item.dart`). */
import type { Food, MealItem, MealLog, NutrientMap, RecipeTemplate } from '@/models/nutrition';
import { search } from '@/search';

import { recipeNutrients } from './foodLibrary';

/** A household unit, such as a slice. `size` is grams, or milliliters for a food measured by volume; `portion` is how many make the food's portion. */
export type ServingUnit = { name: string; size: number; portion: number };
/** So many of a serving unit, or of grams or milliliters without one. */
export type Amount = { value: number; unit?: ServingUnit };
/** What the meal logger adds to a plate. */
export type Pick = { of: 'food'; food: Food } | { of: 'recipe'; recipe: RecipeTemplate };

const isPositive = (value: number | undefined): value is number => value !== undefined && Number.isFinite(value) && value > 0;

/** `value` times each nutrient. One that is absent stays absent. */
export const scaled = (nutrients: NutrientMap, factor: number): NutrientMap =>
  Object.fromEntries(Object.entries(nutrients).map(([key, value]) => [key, value * factor]));

export const baseUnit = ({ measurementMethod }: Food) => (measurementMethod === 'volume' ? 'ml' : 'g');

/** The units a food can be counted in besides grams or milliliters, each name once. */
export function servingUnits(food: Food): ServingUnit[] {
  const portions =
    food.measurementMethod === 'weight'
      ? [
          [food.portionName, food.servingWeight, food.portionSize],
          [food.weightPortionName, food.portionWeight, food.weightPortionSize],
        ]
      : [[food.volumePortionName, food.portionVolume, food.volumePortionSize]];
  const units = new Map<string, ServingUnit>();
  for (const [rawName, total, count] of portions as [string | undefined, number | undefined, number | undefined][]) {
    const name = rawName?.trim() ?? '';
    if (!name || ['g', 'ml'].includes(name.toLowerCase()) || !isPositive(total) || units.has(name)) continue;
    const portion = isPositive(count) ? count : 1;
    units.set(name, { name, size: total / portion, portion });
  }
  return [...units.values()];
}

/** One portion: the food's own if it has one, else the 100 its nutrients are given for. A recipe's is a serving. */
export function defaultPortion(pick: Pick): Amount {
  if (pick.of === 'recipe') return { value: 1 };
  const [unit] = servingUnits(pick.food);
  if (unit) return { value: unit.portion, unit };
  const { food } = pick;
  const declared = food.measurementMethod === 'weight' ? (food.servingWeight ?? food.portionWeight) : food.portionVolume;
  return { value: isPositive(declared) ? declared : 100 };
}

export const pickId = (pick: Pick) => (pick.of === 'food' ? pick.food.ingredientId : pick.recipe.recipeId);
export const pickKey = (pick: Pick) => foodKey({ sourceType: sourceType(pick), sourceId: pickId(pick) });
export const pickName = (pick: Pick) => (pick.of === 'food' ? pick.food.name : pick.recipe.name);
const sourceType = (pick: Pick) => (pick.of === 'food' ? 'ingredient' : 'recipe');
/** What tells one food or recipe from another, on a plate or in a list. */
export const foodKey = ({ sourceType: type, sourceId }: { sourceType: string; sourceId: string }) => `${type} ${sourceId}`;

/** `amount` of a food or recipe as a meal's item. An amount that isn't a usable number is none. */
export function pickedItem(pick: Pick, { value, unit }: Amount, itemId: string): MealItem {
  const amount = isPositive(value) ? value : 0;
  const shared = { itemId, sourceType: sourceType(pick), sourceId: pickId(pick), displayName: pickName(pick), amount } as const;
  if (pick.of === 'recipe') return { ...shared, unit: 'serving', nutrients: recipeNutrients(pick.recipe, amount) };
  const base = amount * (unit?.size ?? 1);
  return {
    ...shared,
    unit: unit?.name ?? baseUnit(pick.food),
    ...(pick.food.measurementMethod === 'volume' ? { resolvedMilliliters: base } : { resolvedGrams: base }),
    nutrients: scaled(pick.food.nutrients, base / 100),
  };
}

const newestFirst = (meals: readonly MealLog[]) => [...meals].sort((a, b) => b.date.getTime() - a.date.getTime());

/**
 * How much of each food and recipe is usually eaten: the amount last logged, or a portion. Also a portion when
 * the food no longer has the unit it was logged in: Flutter would log "2 slices" as 2 g.
 */
export function usualAmounts(meals: readonly MealLog[]): (pick: Pick) => Amount {
  const lastLogged = new Map<string, MealItem>();
  for (const { items } of newestFirst(meals)) {
    for (const item of [...items].reverse()) if (!lastLogged.has(foodKey(item))) lastLogged.set(foodKey(item), item);
  }
  return (pick) => {
    const last = lastLogged.get(pickKey(pick));
    if (!last || !isPositive(last.amount)) return defaultPortion(pick);
    if (pick.of === 'recipe' || last.unit === baseUnit(pick.food)) return { value: last.amount };
    const unit = servingUnits(pick.food).find(({ name }) => name === last.unit);
    return unit ? { value: last.amount, unit } : defaultPortion(pick);
  };
}

/** The foods and recipes eaten most recently, each once. Quick adds and anything since deleted are left out. */
export function recentPicks(meals: readonly MealLog[], foods: readonly Food[], recipes: readonly RecipeTemplate[], limit = 20): Pick[] {
  const picks = new Map<string, Pick>([
    ...foods.map((food) => [`ingredient ${food.ingredientId}`, { of: 'food', food }] as const),
    ...recipes.map((recipe) => [`recipe ${recipe.recipeId}`, { of: 'recipe', recipe }] as const),
  ]);
  const eaten = newestFirst(meals).flatMap(({ items }) => [...items].reverse().map(foodKey));
  return [...new Set(eaten)].flatMap((key) => picks.get(key) ?? []).slice(0, limit);
}

/** The favorites among `picks` whose name matches, by name for a blank query. */
export function favorites(picks: readonly Pick[], ids: readonly string[], query: string): Pick[] {
  const found = picks.filter((pick) => ids.includes(pickId(pick))).sort((a, b) => pickName(a).localeCompare(pickName(b)));
  return query.trim() ? search(found, query, (pick) => [[pickName(pick)]]) : found;
}

export const foodsIn = (picks: readonly Pick[]) => picks.flatMap((pick) => (pick.of === 'food' ? [pick.food] : []));
export const recipesIn = (picks: readonly Pick[]) => picks.flatMap((pick) => (pick.of === 'recipe' ? [pick.recipe] : []));
export const asFoods = (foods: readonly Food[]): Pick[] => foods.map((food) => ({ of: 'food', food }));
export const asRecipes = (recipes: readonly RecipeTemplate[]): Pick[] => recipes.map((recipe) => ({ of: 'recipe', recipe }));
