import { type Food, type MealLog, type RecipeTemplate, nutrientKey } from '@/models/nutrition';

import { findFoods, findRecipes, ingredientAmount, recipeNutrients, servingsMade } from './foodLibrary';
import { calorieDays, defaultFoodLog, mealsOnDay, timelineHours } from './mealDay';
import { allNutrientSections, contributors, nutrientBreakdown, nutrientTotals } from './nutrients';
import { ingredientUnit, itemAmount, itemDetail } from './text';

const day = '2026-12-26';
let count = 0;
const meal = (hour: number, foods: Record<string, MealLog['items'][number]['nutrients']>, dayKey = day): MealLog => ({
  mealId: `meal-${++count}`, authorId: 'me', dayKey, date: new Date(`${dayKey}T${`${hour}`.padStart(2, '0')}:20:00`),
  items: Object.entries(foods).map(([displayName, nutrients], index) => ({
    itemId: `${index}`, sourceType: 'ingredient', sourceId: displayName, displayName, amount: 150, unit: 'g', nutrients,
  })),
});
const plan = (calories: number) => ({ days: Array.from({ length: 7 }, () => ({ calories, proteinGrams: 1, carbGrams: 1, fatGrams: 1 })) }) as Parameters<typeof calorieDays>[1];

describe('timelineHours', () => {
  const late = meal(5, { Oats: {} });
  const lunch = meal(12, { Rice: {} });

  it('shows the hours set, and any other with a meal', () => {
    const hours = timelineHours(day, [lunch, late], defaultFoodLog);
    expect(hours.map(({ hour }) => hour.getHours())).toEqual([5, ...Array.from({ length: 17 }, (_, index) => index + 7)]);
    expect(hours.find(({ hour }) => hour.getHours() === 12)?.meals).toEqual([lunch]);
  });

  it('shows only the hours with a meal when the rest are hidden', () => {
    const settings = { ...defaultFoodLog, hideEmptyHours: true };
    expect(timelineHours(day, [lunch, late], settings).map(({ meals }) => meals)).toEqual([[late], [lunch]]);
    expect(timelineHours('2026-12-25', [lunch], settings)).toEqual([]);
  });

  it('puts the meals of an hour in order', () => {
    const second = { ...meal(12, { Fish: {} }), date: new Date(`${day}T12:50:00`) };
    expect(mealsOnDay([second, lunch], day)).toEqual([lunch, second]);
    expect(timelineHours(day, [second, lunch], defaultFoodLog).find(({ meals }) => meals.length > 0)?.meals).toEqual([lunch, second]);
  });
});

describe('calorieDays', () => {
  it.each([
    [1000, 'progress', 0.5],
    [2000, 'met', 1],
    [2100, 'met', 1],
    [2101, 'over', 1],
  ] as const)('marks %i of 2,000 kcal as %s', (calories, state, fraction) => {
    expect(calorieDays([meal(8, { Oats: { calories } })], plan(2000))).toEqual([{ day, state, fraction }]);
  });

  it('only marks a day as logged without a goal', () => {
    const logged = [meal(8, { Oats: { calories: 300 } })];
    expect(calorieDays(logged, undefined)).toEqual([{ day, state: 'logged', fraction: 1 }]);
    expect(calorieDays(logged, plan(0))).toEqual([{ day, state: 'logged', fraction: 1 }]);
  });
});

describe('nutrients', () => {
  const meals = [meal(8, { Oats: { calories: 380, carbs: 60, fiber: 10, iron_mg: 4 }, Milk: { calories: 100, carbs: 10, sugar: 0 } }), meal(9, { Oats: { calories: 38, carbs: 6 } })];

  it('adds up what was recorded, and net carbs from every carb of the day', () => {
    expect(nutrientTotals(meals)).toMatchObject({ fiber: 10, netCarbs: 66, iron_mg: 4 });
    expect(nutrientTotals([meals[1]!]).netCarbs).toBeUndefined();
  });

  it('lists only what was recorded', () => {
    expect(nutrientBreakdown(meals).map(({ title, lines }) => [title, lines.map(({ key }) => key)])).toEqual([
      ['nutritionOverviewCarbBreakdown', ['fiber', 'netCarbs']],
      ['nutritionOverviewMinerals', ['iron_mg']],
    ]);
  });

  it('has a line for every nutrient but the macros in the meal logger, each once', () => {
    const listed = allNutrientSections.flatMap(({ lines }) => lines.map(({ key }) => key));
    const macros = ['calories', 'protein', 'carbs', 'fat_total'];
    expect([...listed].sort()).toEqual([...nutrientKey.values.filter((key) => !macros.includes(key)), 'netCarbs'].sort());
  });

  it('puts the food with the most calories first, adding up one eaten twice', () => {
    expect(contributors(meals).map(({ name, macros }) => [name, macros.calories])).toEqual([['Oats', 418], ['Milk', 100]]);
  });
});

describe('the library', () => {
  const food = (name: string, more: Partial<Food> = {}): Food => ({
    ingredientId: name, name, measurementMethod: 'weight', nutrients: { calories: 100, protein: 10 }, dateCreated: new Date(0), dateModified: new Date(0), ...more,
  });
  const recipe: RecipeTemplate = {
    recipeId: 'r', name: 'Porridge', servingQuantity: 2, preparationSteps: [], dateCreated: new Date(0), dateModified: new Date(0),
    ingredients: [
      { ingredient: food('Oats'), amount: 120, unit: 'grams' },
      { ingredient: food('Egg', { nutrients: { calories: 150 } }), amount: 1, unit: 'units' },
    ],
  };

  it('sorts foods by name and leaves out branded ones when told to', () => {
    const foods = [food('oats'), food('Bar', { brandName: 'Acme' }), food('Apple')];
    expect(findFoods(foods, '').map(({ name }) => name)).toEqual(['Apple', 'Bar', 'oats']);
    expect(findFoods(foods, ' ', false).map(({ name }) => name)).toEqual(['Apple', 'oats']);
    expect(findFoods(foods, 'acme').map(({ name }) => name)).toEqual(['Bar']);
  });

  it('finds a recipe by an ingredient', () => {
    expect(findRecipes([recipe], 'oats')).toEqual([recipe]);
  });

  it('scales a recipe to the servings, counting a unit as 100 g', () => {
    expect(recipeNutrients(recipe, 2)).toEqual({ calories: 270, protein: 12 });
    expect(recipeNutrients(recipe, 1).calories).toBeCloseTo(135);
    expect(ingredientAmount(recipe, recipe.ingredients[0]!, 1.5)).toBe(90);
  });

  it('treats a recipe that makes no servings as one', () => {
    expect(servingsMade({ ...recipe, servingQuantity: 0 })).toBe(1);
  });
});

/** Without the non-breaking spaces before units. */
const plain = (text: string) => text.replaceAll('\u00A0', ' ');

describe('text', () => {
  const [item] = meal(8, { Oats: { calories: 380, protein: 13.2, fat_total: 6.5, carbs: 67.7 } }).items;

  it('describes a food by what the settings show', () => {
    expect(plain(itemDetail(item!, { calories: true, macros: true }))).toBe('380 kcal · 13 g P · 6.5 g F · 68 g C · 150 g');
    expect(plain(itemDetail(item!, { calories: false, macros: false }))).toBe('150 g');
  });

  it('names servings and units', () => {
    expect(plain(itemAmount({ ...item!, amount: 1.5, unit: 'serving' }))).toBe('1.5 servings');
    expect(plain(ingredientUnit(1, 'units'))).toBe('1 unit');
    expect(plain(ingredientUnit(250, 'milliliters'))).toBe('250 ml');
  });
});
