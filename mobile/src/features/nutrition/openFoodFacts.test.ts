import { food } from '@/models/nutrition';
import { sampleProduct, sampleSearch } from '@/sample/foodAnswers';

import { countryTag, notYetKept, nutrientsOf, productFood, searchedFoods, servingSize, withBarcode } from './openFoodFacts';
import { defaultPortion } from './portions';

const now = new Date(2026, 9, 15, 8);
/** Trimmed from Open Food Facts' own answer, as in the Flutter app's test. */
const weetabix = {
  code: '5010029000061', product_name: 'Weetabix Original', brands: 'Weetabix Limited', serving_size: '2 biscuits (37.5 g)', serving_quantity: 37.5,
  nutriments: {
    'energy-kcal_100g': 362, proteins_100g: 12, carbohydrates_100g: 69, fat_100g: 2, sodium_100g: 0.112, iron_100g: 0.012, 'vitamin-b1_100g': 0.0012,
    'vitamin-pp_100g': 0.014, 'vitamin-d_100g': 0.0000025, energy_unit: 'kJ', fiber_100g: '',
  },
};

it('reads a product, with its nutrients in the units the app stores', () => {
  const found = productFood(weetabix, '5010029000061', now)!;
  expect(found).toMatchObject({
    ingredientId: 'off-5010029000061', name: 'Weetabix Original', brandName: 'Weetabix Limited', barcode: '5010029000061', measurementMethod: 'weight',
    servingWeight: 37.5, portionSize: 2, portionName: 'biscuits (37.5 g)', dateCreated: now,
  });
  expect(found.authorId).toBeUndefined();
  const { nutrients } = found;
  expect(nutrients).toMatchObject({ calories: 362, protein: 12 });
  expect(nutrients.iron_mg).toBeCloseTo(12);
  expect(nutrients.sodium_mg).toBeCloseTo(112);
  expect(nutrients.thiamin_mg).toBeCloseTo(1.2);
  expect(nutrients.niacin_mg).toBeCloseTo(14);
  expect(nutrients.vitamin_d_mcg).toBeCloseTo(2.5);
  expect(nutrients).not.toHaveProperty('fiber');
  expect(defaultPortion({ of: 'food', food: found })).toMatchObject({ value: 2 });
  // Every client must be able to read it once it is kept.
  expect(food.decode(food.encode({ ...found, authorId: 'me' }))).toMatchObject({ name: 'Weetabix Original', authorId: 'me' });
});

it('gives a product the same id however its barcode was read', () => {
  expect(productFood({ ...weetabix, code: '0012345678905' }, '012345678905', now)).toMatchObject({ ingredientId: 'off-0012345678905', barcode: '0012345678905' });
  expect(productFood({ product_name: 'X' }, '1', now)?.ingredientId).toBe('off-1');
});

it('reads loosely typed fields, and nothing without a name', () => {
  const loose = productFood({ product_name: 'X', brands: ['not', 'text'], serving_quantity: '30', image_url: 'https://example.com/large.jpg', nutriments: 'none' }, '1', now)!;
  expect(loose).toMatchObject({ servingWeight: 30, imageUrl: 'https://example.com/large.jpg', nutrients: {} });
  expect(loose.brandName).toBeUndefined();
  expect(loose.portionName).toBeUndefined();
  expect(productFood({ product_name: 'X', serving_quantity: true }, '1', now)?.servingWeight).toBeUndefined();
  expect(productFood({ product_name: 'X', serving_quantity: 'a few' }, '1', now)?.servingWeight).toBeUndefined();
  for (const nameless of [undefined, null, {}, { product_name: ' ' }]) expect(productFood(nameless, '1', now)).toBeUndefined();
});

it('takes energy in kilojoules when that is all there is, and the first name a nutrient is under', () => {
  expect(nutrientsOf({ 'energy-kj_100g': 418.4 }).calories).toBeCloseTo(100);
  expect(nutrientsOf({ energy_100g: 836.8 }).calories).toBeCloseTo(200);
  expect(nutrientsOf({ 'energy-kcal_100g': 50, 'energy-kj_100g': 1000 }).calories).toBe(50);
  expect(nutrientsOf({ thiamin_100g: 0.002, 'vitamin-b1_100g': 0.001 }).thiamin_mg).toBeCloseTo(1);
  expect(nutrientsOf(undefined)).toEqual({});
});

it('splits a serving into how many of what', () => {
  expect(servingSize('2 biscuits (37.5 g)')).toEqual({ portionSize: 2, portionName: 'biscuits (37.5 g)' });
  expect(servingSize(' 37.5g ')).toEqual({ portionSize: 37.5, portionName: 'g' });
  expect(servingSize('one bowl')).toEqual({ portionSize: 1, portionName: 'one bowl' });
  expect(servingSize('30')).toEqual({ portionSize: 1, portionName: '30' });
});

it('reads what a search found, leaving out rows with no name', () => {
  const found = searchedFoods([...sampleSearch, { code: '1' }, 'nonsense', { name: 'Loose oats', vitaminB12Mcg: 1.5, sodiumMg: '3' }], now, () => 'NEW');
  expect(found.map(({ ingredientId }) => ingredientId)).toEqual(['off-5000000000012', 'off-5000000000029', 'off-5000000000036', 'NEW']);
  expect(found[1]).toMatchObject({ name: 'Oat Milk', nutrients: { fat_total: 1.5, sodium_mg: 40 } });
  expect(found[3]).toMatchObject({ barcode: undefined, nutrients: { vitamin_b12_mcg: 1.5 } });
  const kept = productFood(sampleProduct, sampleProduct.code, now)!;
  expect(notYetKept(found, [kept]).map(({ name }) => name)).toEqual(['Rolled Oats', 'Oat Milk', 'Loose oats']);
});

it('finds the user’s own food by its barcode, with or without the zero in front', () => {
  const kept = productFood({ product_name: 'X' }, '012345678905', now)!;
  const other = { ...kept, barcode: undefined };
  expect(withBarcode([other, kept], '0012345678905')).toBe(kept);
  expect(withBarcode([kept], '12345678906')).toBeUndefined();
  expect(withBarcode([{ ...kept, barcode: '' }], '0')).toBeUndefined();
});

it('puts the user’s own country first when Open Food Facts has it', () => {
  expect([countryTag('gb'), countryTag('US'), countryTag('ZZ'), countryTag(null)]).toEqual(['en:united-kingdom', 'en:united-states', undefined, undefined]);
});
