import type { MealItem, MealLog } from '@/models/nutrition';

import { isTaken, mealFoods, nudged, onceEach, put, taken, usualFoods, usualMeals, without } from './tray';

const day = '2026-12-29';
const item = (name: string, amount = 100, unit = 'g', calories = amount): MealItem => ({
  itemId: `${name}-${amount}`, sourceType: 'ingredient', sourceId: name, displayName: name, amount, unit, ...(unit === 'g' ? { resolvedGrams: amount } : {}), nutrients: { calories },
});
const meal = (dayKey: string, hour: number, ...items: MealItem[]): MealLog => ({
  mealId: `${dayKey}-${hour}`, authorId: 'me', dayKey, date: new Date(`${dayKey}T${`${hour}`.padStart(2, '0')}:00:00`), items,
});
const names = (items: readonly MealItem[]) => items.map(({ displayName }) => displayName);

describe('usual meals', () => {
  const logged = [
    meal('2026-12-28', 19, item('Rice', 300), item('Chicken')),
    meal('2026-12-27', 19, item('Chicken'), item('Rice', 250)),
    meal('2026-12-26', 19, item('Pasta'), item('Beef')),
    meal('2026-12-22', 19, item('Salmon'), item('Potato')),
    meal('2026-12-21', 19, item('Soup')),
    meal('2026-12-28', 8, item('Oats'), item('Milk')),
    meal('2026-10-01', 19, item('Pizza'), item('Salad')),
    meal(day, 18, item('Eggs'), item('Toast')),
  ];

  it('opens on last week\'s, then the most often, then the newest', () => {
    expect(usualMeals(logged, 'dinner', day).map(({ items, times }) => [names(items), times])).toEqual([
      [['Salmon', 'Potato'], 1],
      [['Rice', 'Chicken'], 2],
      [['Pasta', 'Beef'], 1],
    ]);
  });

  it('has the amounts last eaten', () => {
    expect(usualMeals(logged, 'dinner', day)[1]?.items[0]?.amount).toBe(300);
  });

  it('leaves out another meal of the day, one long ago, one of the day itself and one of a single food', () => {
    const all = usualMeals(logged, 'dinner', day).flatMap(({ items }) => names(items));
    for (const name of ['Oats', 'Pizza', 'Eggs', 'Soup']) expect(all).not.toContain(name);
  });

  it('ranks foods by how many meals they were in', () => {
    expect(usualFoods([...logged, meal('2026-12-20', 19, item('Rice'), item('Rice'), item('Rice'))], 'dinner', day).slice(0, 2)).toEqual(['ingredient Rice', 'ingredient Chicken']);
  });

  it('is named by the two with the most energy', () => {
    expect(mealFoods([item('Avocado', 60), item('Rice', 300), item('Chicken', 200)])).toEqual({ first: 'Rice', second: 'Chicken', rest: ['Avocado'] });
    expect(mealFoods([])).toEqual({ first: '', second: undefined, rest: [] });
  });
});

describe('the plate', () => {
  it('has each food once', () => {
    const [rice, milk] = onceEach([item('Rice', 100), item('Milk'), item('Rice', 50)]);
    expect([rice?.amount, rice?.resolvedGrams, rice?.nutrients.calories, milk?.amount]).toEqual([150, 150, 150, 100]);
  });

  it('adds another unit by its weight, and takes the other for one of nothing', () => {
    const slice = { ...item('Bread', 2, 'slice', 160), resolvedGrams: 80 };
    expect(onceEach([slice, item('Bread', 40, 'g', 80)])[0]).toMatchObject({ amount: 3, unit: 'slice', resolvedGrams: 120, nutrients: { calories: 240 } });
    expect(onceEach([item('Bread', 0), slice])).toEqual([slice]);
    // Nothing says how they compare, so none is made up.
    expect(onceEach([item('Bread', 1, 'loaf', 900), item('Bread', 40)])[0]?.amount).toBe(1);
  });

  it('changes a food in its place', () => {
    const plate = put(put([item('Rice'), item('Milk')], item('Rice', 250)), item('Eggs'));
    expect(plate.map(({ displayName, amount }) => [displayName, amount])).toEqual([['Rice', 250], ['Milk', 100], ['Eggs', 100]]);
    expect(names(without(plate, 'ingredient Milk'))).toEqual(['Rice', 'Eggs']);
  });

  const usual = (...items: MealItem[]) => ({ key: names(items).join(), items, times: 1 });
  const chicken = usual(item('Rice', 300), item('Chicken', 200));
  const salmon = usual(item('Rice', 200), item('Salmon', 180));
  const id = () => 'new';

  it('takes a usual meal, and puts it back', () => {
    const plate = taken([item('Milk')], chicken, [chicken, salmon], id);
    expect(plate.map(({ displayName, itemId }) => [displayName, itemId])).toEqual([['Milk', 'Milk-100'], ['Rice', 'new'], ['Chicken', 'new']]);
    expect(isTaken(plate, chicken)).toBe(true);
    expect(names(taken(plate, chicken, [chicken, salmon], id))).toEqual(['Milk']);
  });

  it('swaps one for another, in the amounts of the new one', () => {
    const plate = put(taken([item('Milk')], chicken, [chicken, salmon], id), item('Rice', 350));
    expect(taken(plate, salmon, [chicken, salmon], id).map(({ displayName, amount }) => [displayName, amount])).toEqual([['Milk', 100], ['Rice', 200], ['Salmon', 180]]);
  });

  it('keeps the amount of a food picked by itself', () => {
    expect(taken([item('Rice', 50)], chicken, [chicken, salmon], id).map(({ amount }) => amount)).toEqual([50, 200]);
  });
});

it.each([
  [200, 'g', 1, 225], [100, 'g', 1, 125], [100, 'g', -1, 90], [60, 'ml', 1, 70], [20, 'g', -1, 19], [5, 'g', 1, 6], [1, 'g', -1, 0], [0.4, 'g', -1, 0],
  [1, 'serving', 1, 1.5], [0.5, 'serving', -1, 0], [2, 'slice', 1, 3],
] as const)('nudges %f %s by %i to %f', (value, unit, by, next) => expect(nudged(value, unit, by)).toBe(next));
