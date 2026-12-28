import { food, nutrientKey } from '@/models/nutrition';

import { type FoodForm, createdFood, emptyFood, hasFoodChanges, isStepDone, nutrientGroups, nutrientUnit } from './createFood';

const now = new Date(2026, 11, 26, 18, 5);
const about = { id: 'NEW', uid: 'me', now };
const form = (typed: Partial<FoodForm> = {}): FoodForm => ({ ...emptyFood('portion'), name: ' Rye bread ', energy: '90', ...typed });

it('goes on once a step has what it needs', () => {
  expect(isStepDone('name', form({ name: '  ' }))).toBe(false);
  expect(isStepDone('name', form())).toBe(true);
  expect(isStepDone('serving', form())).toBe(true);
  expect(isStepDone('serving', form({ portionSize: '0' }))).toBe(false);
  expect(isStepDone('serving', form({ portionName: ' ' }))).toBe(false);
  expect(isStepDone('facts', form({ energy: '' }))).toBe(false);
  expect(createdFood(form({ energy: '0' }), about)).toBeUndefined();
});

it('asks before closing only when something was typed', () => {
  expect(hasFoodChanges(emptyFood('portion'))).toBe(false);
  expect(hasFoodChanges({ ...emptyFood('portion'), barcode: '5000112633320' })).toBe(true);
  expect(hasFoodChanges({ ...emptyFood('portion'), photo: 'file:///oats.jpg' })).toBe(true);
  expect(createdFood(form({ photo: 'file:///oats.jpg' }), { ...about, imageUrl: 'https://oats' })?.imageUrl).toBe('https://oats');
});

it('stores a serving’s figures per 100 g', () => {
  const made = createdFood(
    form({ brand: 'Acme ', barcode: ' 5000112633320', servingWeight: '40', portionSize: '1', portionName: ' slice', nutrients: { protein: '3,4', sugar: '0', fiber: '', sodium_mg: 'x' } }),
    about,
  )!;
  expect(made).toMatchObject({ name: 'Rye bread', brandName: 'Acme', barcode: '5000112633320', servingWeight: 40, portionSize: 1, portionName: 'slice' });
  // A zero that was typed is kept; a blank isn't recorded.
  expect(Object.keys(made.nutrients).sort()).toEqual(['calories', 'protein', 'sugar']);
  expect(made.nutrients.calories).toBeCloseTo(225);
  expect(made.nutrients.protein).toBeCloseTo(8.5);
  expect(made.nutrients.sugar).toBe(0);
});

it('takes the figures as they are when the serving isn’t weighed, and energy in kilojoules', () => {
  const made = createdFood(form({ energy: '4.184', energyUnit: 'kJ' }), about)!;
  expect(made.nutrients).toEqual({ calories: 1 });
  expect(food.encode(made)).toEqual({
    ingredient_id: 'NEW', author_id: 'me', name: 'Rye bread', measurement_method: 'weight', nutrients: { calories: 1 },
    portion_size: 1, portion_name: 'portion', date_created: now, date_modified: now,
  });
});

it('asks for each nutrient once, in the unit it is stored in', () => {
  const keys = nutrientGroups.flatMap(({ fields }) => fields.map(({ key }) => key));
  expect(new Set(keys).size).toBe(keys.length);
  // These few are only read, from foods the app didn't make.
  expect(nutrientKey.values.filter((key) => !keys.includes(key))).toEqual(['calories', 'chloride_mg', 'chromium_mcg', 'molybdenum_mcg', 'biotin_mcg', 'iodine_mcg']);
  expect([nutrientUnit('sodium_mg'), nutrientUnit('vitamin_d_mcg'), nutrientUnit('omega_3')]).toEqual(['mg', 'mcg', 'g']);
});
