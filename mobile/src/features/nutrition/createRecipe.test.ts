import { type Food, type RecipeIngredient, recipeTemplate } from '@/models/nutrition';

import { type RecipeForm, amountIn, createdRecipe, emptyRecipe, hasRecipeChanges, ingredientOf, isRecipeReady, moved, weighedTotal, withIngredient } from './createRecipe';
import { webLink } from './foodLibrary';
import { pickedItem, servingUnits } from './portions';

const now = new Date(2026, 11, 26, 18, 5);
const about = { id: 'NEW', uid: 'me', now };
const food = (id: string, more: Partial<Food> = {}): Food => ({ ingredientId: id, name: id, measurementMethod: 'weight', nutrients: {}, dateCreated: now, dateModified: now, ...more });
const grams = (id: string, amount: number): RecipeIngredient => ({ ingredient: food(id), amount, unit: 'grams' });
const form = (typed: Partial<RecipeForm> = {}): RecipeForm => ({ ...emptyRecipe('1'), name: ' BBQ ribs ', servings: '4', ...typed });

it('needs a name and servings', () => {
  expect(isRecipeReady(form())).toBe(true);
  expect(isRecipeReady(form({ name: ' ' }))).toBe(false);
  expect(isRecipeReady(form({ servings: '0' }))).toBe(false);
  expect(createdRecipe(emptyRecipe('1'), about)).toBeUndefined();
});

it('asks before closing when anything was entered, the method included', () => {
  expect(hasRecipeChanges(emptyRecipe('1'))).toBe(false);
  expect(hasRecipeChanges({ ...emptyRecipe('1'), photo: 'file:///oats.jpg' })).toBe(true);
  expect(hasRecipeChanges({ ...emptyRecipe('1'), steps: [{ id: '1', text: 'Stir' }] })).toBe(true);
  expect(hasRecipeChanges({ ...emptyRecipe('1'), ingredients: [grams('oats', 50)] })).toBe(true);
});

it('keeps an amount in grams or milliliters, whatever it was entered in', () => {
  const egg = food('egg', { servingWeight: 50, portionSize: 1, portionName: 'egg' });
  const [unit] = servingUnits(egg);
  expect(ingredientOf(egg, pickedItem({ of: 'food', food: egg }, { value: 3, unit }, ''))).toEqual({ ingredient: egg, amount: 150, unit: 'grams' });
  const milk = food('milk', { measurementMethod: 'volume' });
  expect(ingredientOf(milk, pickedItem({ of: 'food', food: milk }, { value: 200 }, ''))).toEqual({ ingredient: milk, amount: 200, unit: 'milliliters' });
});

it('changes the amount of a food that is in already', () => {
  const two = [grams('oats', 50), grams('rice', 80)];
  expect(withIngredient(two, grams('oats', 60)).map(({ amount }) => amount)).toEqual([60, 80]);
  expect(withIngredient(two, grams('salt', 2))).toHaveLength(3);
  expect(amountIn(two, 'rice')).toEqual({ value: 80 });
  expect(amountIn(two, 'salt')).toBeUndefined();
});

it('adds up what is weighed', () => {
  expect(weighedTotal([grams('oats', 50.5), grams('rice', 80), { ingredient: food('milk'), amount: 200, unit: 'milliliters' }])).toBe(130.5);
  expect(weighedTotal([])).toBeUndefined();
});

it('moves a step up or down', () => {
  const steps = ['a', 'b', 'c', 'd'];
  expect(moved(steps, [0], 3)).toEqual(['b', 'c', 'a', 'd']);
  expect(moved(steps, [3], 0)).toEqual(['d', 'a', 'b', 'c']);
  expect(moved(steps, [1], 4)).toEqual(['a', 'c', 'd', 'b']);
  expect(moved(steps, [1], 1)).toEqual(steps);
});

it('makes a recipe every client can read, with blanks left out', () => {
  const made = createdRecipe(
    form({ ingredients: [grams('ribs', 900)], totalWeight: '0', prepMinutes: '15', steps: [{ id: '1', text: ' Rub ' }, { id: '2', text: ' ' }, { id: '3', text: 'Bake' }] }),
    about,
  )!;
  const stored = recipeTemplate.encode(made);
  expect(stored).toMatchObject({ recipe_id: 'NEW', author_id: 'me', name: 'BBQ ribs', serving_quantity: 4, preparation_steps: ['Rub', 'Bake'], prep_time_mins: 15 });
  for (const absent of ['total_weight', 'cook_time_mins', 'source_url']) expect(stored).not.toHaveProperty(absent);
  expect(recipeTemplate.decode(stored)).toMatchObject({ name: 'BBQ ribs', ingredients: [{ amount: 900, unit: 'grams' }] });
});

it('opens only a link to a web page', () => {
  expect(webLink('www.example.com/ribs?a=1')).toEqual({ url: 'https://www.example.com/ribs?a=1', label: 'example.com' });
  expect(webLink(' http://cook.example.org ')).toEqual({ url: 'http://cook.example.org', label: 'cook.example.org' });
  for (const other of [undefined, '', 'Grandma', 'tel:123', 'javascript:alert(1)', 'https://user@evil.example']) expect(webLink(other)).toBeUndefined();
});
