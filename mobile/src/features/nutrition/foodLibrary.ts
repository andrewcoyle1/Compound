/** The user's foods and recipes (`recipe_logic.dart`, `recipe_meal_item.dart`). */
import type { Food, NutrientKey, NutrientMap, RecipeIngredient, RecipeTemplate } from '@/models/nutrition';
import { search } from '@/search';

const byName = <T extends { name: string }>(items: readonly T[]) => [...items].sort((a, b) => a.name.localeCompare(b.name));

/** Best match first; every food by name for a blank query. */
export function findFoods(foods: readonly Food[], query: string, showsBranded = true): Food[] {
  const sorted = byName(foods.filter(({ brandName }) => showsBranded || !brandName));
  return query.trim() ? search(sorted, query, ({ name, brandName, description }) => [[name], [brandName], [description]]) : sorted;
}

export function findRecipes(recipes: readonly RecipeTemplate[], query: string): RecipeTemplate[] {
  const sorted = byName(recipes);
  return query.trim()
    ? search(sorted, query, ({ name, ingredients, description }) => [[name], ingredients.map(({ ingredient }) => ingredient.name), [description]])
    : sorted;
}

export const servings = { fewest: 0.5, most: 100, step: 0.5 } as const;

/** How many servings the recipe makes as written. One saved as making none is a single serving. */
export const servingsMade = ({ servingQuantity }: RecipeTemplate) => (Number.isFinite(servingQuantity) ? Math.max(servingQuantity, 1) : 1);

/** Grams of the food. Milliliters count as grams, and a unit as 100 g, as the recipe builder assumes. */
const baseAmount = ({ amount, unit }: RecipeIngredient) => (unit === 'units' ? amount * 100 : amount);

/** What `count` servings hold. A nutrient no ingredient records stays absent. */
export function recipeNutrients(recipe: RecipeTemplate, count: number): NutrientMap {
  const share = count / servingsMade(recipe);
  const total: NutrientMap = {};
  for (const one of recipe.ingredients) {
    const factor = (baseAmount(one) / 100) * share;
    for (const [key, per100] of Object.entries(one.ingredient.nutrients) as [NutrientKey, number][]) total[key] = (total[key] ?? 0) + per100 * factor;
  }
  return total;
}

/** An ingredient's amount for `count` servings, to one decimal. */
export const ingredientAmount = (recipe: RecipeTemplate, { amount }: RecipeIngredient, count: number) =>
  Math.round(((amount * count) / servingsMade(recipe)) * 10) / 10;

/** A recipe's link to open and its site to show. One typed without a scheme is a web page's; anything else isn't opened. */
export function webLink(typed: string | undefined): { url: string; label: string } | undefined {
  const url = typed?.trim() ?? '';
  const parts = /^(https?:\/\/)?([^\s/:?#@]+\.[^\s/:?#@]+)([/?#:][^\s]*)?$/i.exec(url);
  return parts ? { url: parts[1] ? url : `https://${url}`, label: parts[2]!.replace(/^www\./i, '') } : undefined;
}
