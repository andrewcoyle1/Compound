/** Making a recipe (`create_recipe_cubit.dart`, `recipe_logic.dart`): what is typed, and the recipe it makes. */
import type { Food, MealItem, RecipeIngredient, RecipeTemplate } from '@/models/nutrition';

import { enteredAmount } from './logMeal';
import type { Amount } from './portions';

export type Step = { id: string; text: string };

/** Numbers are kept as typed. */
export type RecipeForm = {
  name: string;
  servings: string;
  /** Of the finished dish, in grams. */
  totalWeight: string;
  ingredients: RecipeIngredient[];
  prepMinutes: string;
  cookMinutes: string;
  link: string;
  /** On the device. */
  photo?: string;
  steps: Step[];
};

export const emptyRecipe = (stepId: string): RecipeForm => ({
  name: '', servings: '', totalWeight: '', ingredients: [], prepMinutes: '', cookMinutes: '', link: '', steps: [{ id: stepId, text: '' }],
});

export const isRecipeReady = ({ name, servings }: RecipeForm) => name.trim() !== '' && enteredAmount(servings) > 0;

/** Whether closing would lose anything. */
export const hasRecipeChanges = ({ name, servings, totalWeight, ingredients, prepMinutes, cookMinutes, link, photo, steps }: RecipeForm) =>
  photo !== undefined || ingredients.length > 0 || [name, servings, totalWeight, prepMinutes, cookMinutes, link, ...steps.map(({ text }) => text)].some((typed) => typed.trim() !== '');

/** A food as an ingredient. The amount is kept in grams or milliliters, whatever it was entered in. */
export const ingredientOf = (food: Food, { resolvedGrams, resolvedMilliliters }: MealItem): RecipeIngredient => ({
  ingredient: food,
  amount: resolvedGrams ?? resolvedMilliliters ?? 0,
  unit: food.measurementMethod === 'volume' ? 'milliliters' : 'grams',
});

/** How much of a food is in the recipe already, for changing it. */
export function amountIn(ingredients: readonly RecipeIngredient[], foodId: string): Amount | undefined {
  const found = ingredients.find(({ ingredient }) => ingredient.ingredientId === foodId);
  return found && { value: found.amount };
}

/** With the ingredient added, or in place of the one made from the same food. */
export function withIngredient(ingredients: readonly RecipeIngredient[], added: RecipeIngredient): RecipeIngredient[] {
  const isSame = ({ ingredient }: RecipeIngredient) => ingredient.ingredientId === added.ingredient.ingredientId;
  return ingredients.some(isSame) ? ingredients.map((one) => (isSame(one) ? added : one)) : [...ingredients, added];
}

/** Grams of the ingredients that are weighed; `undefined` when none is. */
export function weighedTotal(ingredients: readonly RecipeIngredient[]): number | undefined {
  const weighed = ingredients.filter(({ unit }) => unit === 'grams');
  return weighed.length > 0 ? weighed.reduce((sum, { amount }) => sum + amount, 0) : undefined;
}

/** `items` with those at `from` moved to `to`, which counts places before they are taken out. */
export function moved<T>(items: readonly T[], from: readonly number[], to: number): T[] {
  const where = (isIn: (index: number) => boolean) => items.filter((_, index) => isIn(index));
  const isMoved = (index: number) => from.includes(index);
  return [...where((index) => index < to && !isMoved(index)), ...where(isMoved), ...where((index) => index >= to && !isMoved(index))];
}

/** The recipe, or `undefined` until it has a name and servings. Blank steps are left out. */
export function createdRecipe(form: RecipeForm, { id, uid, now, imageUrl }: { id: string; uid: string; now: Date; imageUrl?: string }): RecipeTemplate | undefined {
  if (!isRecipeReady(form)) return undefined;
  const optional = (typed: string) => enteredAmount(typed) || undefined;
  return {
    recipeId: id,
    authorId: uid,
    name: form.name.trim(),
    dateCreated: now,
    dateModified: now,
    ingredients: form.ingredients,
    servingQuantity: enteredAmount(form.servings),
    totalWeight: optional(form.totalWeight),
    preparationSteps: form.steps.map(({ text }) => text.trim()).filter(Boolean),
    prepTimeMins: optional(form.prepMinutes),
    cookTimeMins: optional(form.cookMinutes),
    imageUrl,
    sourceUrl: form.link.trim() || undefined,
  };
}
