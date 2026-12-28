import { mealItem } from '@/models/nutrition';
import { sampleEstimates, sampleLabel } from '@/sample/foodAnswers';

import { estimatedFood, estimatedItem, estimatesIn, labelFigures, labelFood } from './foodEstimates';
import { pickedItem } from './portions';
import { estimateDetail } from './text';

const now = new Date(2026, 11, 27, 9);
const ids = () => {
  let count = 0;
  return () => `new-${++count}`;
};

it('reads the foods the AI found, and refuses an answer that isn’t one', () => {
  const [eggs] = estimatesIn(sampleEstimates);
  expect(eggs).toMatchObject({ name: 'Scrambled Eggs', amountGrams: 120, calories: 178 });
  expect(estimatesIn({ items: [] })).toEqual([]);
  for (const wrong of [undefined, {}, { items: [{ name: 'Egg' }] }, { items: [{ name: 'Egg', amountGrams: '50' }] }]) expect(() => estimatesIn(wrong)).toThrow();
});

it('adds an estimate as it stands, without the figures it doesn’t have', () => {
  const [soup] = estimatesIn({ items: [{ name: 'Soup', amountGrams: 300, calories: 120, ingredientId: 'soup' }] });
  const item = estimatedItem(soup!, ids());
  expect(item).toEqual({ itemId: 'new-1', sourceType: 'ingredient', sourceId: 'soup', displayName: 'Soup', amount: 300, unit: 'g', resolvedGrams: 300, nutrients: { calories: 120 } });
  expect(mealItem.decode(mealItem.encode(item))).toMatchObject({ displayName: 'Soup' });
  expect(estimateDetail(soup!)).toBe('300\u00a0g\u00a0· 120\u00a0kcal');
});

it('opens at the same figures the estimate had', () => {
  const [eggs] = estimatesIn(sampleEstimates);
  const opened = pickedItem({ of: 'food', food: estimatedFood(eggs!, 'id', now) }, { value: eggs!.amountGrams }, 'item');
  expect(opened.nutrients.calories).toBeCloseTo(178);
  expect(opened.nutrients.protein).toBeCloseTo(12);
  expect(estimatedFood({ ...eggs!, amountGrams: 0 }, 'id', now).nutrients.calories).toBe(178);
});

it('makes a food of a label', () => {
  expect(labelFood(sampleLabel, { id: 'NEW', uid: 'me', now })).toEqual({
    ingredientId: 'NEW', authorId: 'me', name: 'Peanut Butter', measurementMethod: 'weight', dateCreated: now, dateModified: now,
    nutrients: { calories: 610, protein: 25, carbs: 13, fat_total: 50, fat_saturated: 8, fiber: 6, sugar: 6, sodium_mg: 350 },
  });
  expect(labelFood({ name: 'Milk', measurementMethod: 'volume' }, { id: 'NEW', uid: 'me', now }).measurementMethod).toBe('volume');
  expect(() => labelFood({ calories: 10 }, { id: 'NEW', uid: 'me', now })).toThrow();
});

it('knows a label by its figures, whatever order its lines come in', () => {
  const label = 'Energy 1523 kJ\n362 kcal\nProtein 12,0 g';
  expect(labelFigures(label)).toBe('12.0 1523 362');
  expect(labelFigures('Proteínas 12.0 g\nValor energético 362 kcal 1523 kJ')).toBe(labelFigures(label));
  expect(labelFigures('Best before 12 2027')).toBeUndefined();
  expect(labelFigures('Energy 100 kcal')).toBeUndefined();
});
