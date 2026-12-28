import { memoryDeviceStore } from '@/data/deviceStore';
import { type Change, applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { type Food, type MealItem, type MealLog, type RecipeTemplate, mealLog } from '@/models/nutrition';

import {
  amountText, copiedDay, decodeDraft, emptyMeal, emptyQuickAdd, enteredAmount, inUnit, itemChanged, itemDeleted, macroEnergy, mealSaved, movedTo, quickAddItem,
  timeInHour, timeOnDay, totalsInScope, withAmount,
} from './logMeal';
import { mealDrafts } from './mealDraft';
import { type Pick, addedCount, defaultPortion, favorites, pickedItem, recentPicks, servingUnits, usualAmounts } from './portions';

// Needs a device.
jest.mock('expo-sqlite/kv-store', () => ({}));

const now = new Date('2026-12-26T18:40:00');
const food = (more: Partial<Food> = {}): Food => ({
  ingredientId: 'bread', name: 'Bread', measurementMethod: 'weight', nutrients: { calories: 250, protein: 10 }, dateCreated: now, dateModified: now, ...more,
});
const sliced = food({ portionName: 'slice', portionSize: 2, servingWeight: 80 });
const recipe: RecipeTemplate = {
  recipeId: 'soup', name: 'Soup', servingQuantity: 2, preparationSteps: [], dateCreated: now, dateModified: now, ingredients: [{ ingredient: food(), amount: 100, unit: 'grams' }],
};
const bread: Pick = { of: 'food', food: sliced };
const soup: Pick = { of: 'recipe', recipe };
const meal = (date: string, items: MealItem[]): MealLog => ({ ...emptyMeal('me', date, new Date(date)), items });
let count = 0;
const newId = () => `id-${++count}`;

describe('when a meal was eaten', () => {
  it('is now on today, and midday on another day', () => {
    expect(timeOnDay('2026-12-26', now)).toBe(now);
    expect(timeOnDay('2026-12-20', now)).toEqual(new Date('2026-12-20T12:00:00'));
  });

  it('is the hour tapped, or now when the settings ask for it today', () => {
    const today = new Date('2026-12-26T09:00:00');
    const yesterday = new Date('2026-12-25T09:00:00');
    expect(timeInHour(today, now, false)).toBe(today);
    expect(timeInHour(today, now, true)).toBe(now);
    expect(timeInHour(yesterday, now, true)).toBe(yesterday);
  });

  it('moves the meal to the day of its new time', () => {
    expect(movedTo(emptyMeal('me', 'm', now), new Date('2026-12-24T08:00:00'))).toMatchObject({ mealId: 'm', dayKey: '2026-12-24' });
  });

  it("copies a day's meals to another at their own times", () => {
    const copies = copiedDay([meal('2026-12-26T08:15:30', [pickedItem(bread, { value: 50 }, 'a')])], '2026-12-27', newId);
    expect(copies).toEqual([expect.objectContaining({ dayKey: '2026-12-27', date: new Date('2026-12-27T08:15:00'), authorId: 'me' })]);
    expect(copies[0]!.mealId).toMatch(/^id-/);
  });
});

describe('portions', () => {
  it('makes a serving unit of a named portion, and skips names and totals it cannot use', () => {
    expect(servingUnits(sliced)).toEqual([{ name: 'slice', size: 40, portion: 2 }]);
    expect(servingUnits(food({ portionName: 'g', servingWeight: 30 }))).toEqual([]);
    expect(servingUnits(food({ portionName: ' ', servingWeight: 30, weightPortionName: 'loaf', portionWeight: 0 }))).toEqual([]);
    expect(servingUnits(food({ portionName: 'loaf', servingWeight: 800, weightPortionName: 'loaf', portionWeight: 400 }))).toEqual([{ name: 'loaf', size: 800, portion: 1 }]);
    expect(servingUnits(food({ measurementMethod: 'volume', portionName: 'slice', servingWeight: 4, volumePortionName: 'cup', portionVolume: 120, volumePortionSize: 0.5 }))).toEqual([
      { name: 'cup', size: 240, portion: 0.5 },
    ]);
  });

  it("opens on the food's own portion, else 100", () => {
    expect(defaultPortion(bread)).toMatchObject({ value: 2, unit: { name: 'slice' } });
    expect(defaultPortion({ of: 'food', food: food({ servingWeight: 45 }) })).toEqual({ value: 45 });
    expect(defaultPortion({ of: 'food', food: food({ measurementMethod: 'volume', servingWeight: 45 }) })).toEqual({ value: 100 });
    expect(defaultPortion(soup)).toEqual({ value: 1 });
  });

  it('scales a food from the 100 its nutrients are for', () => {
    expect(pickedItem(bread, defaultPortion(bread), 'a')).toEqual({
      itemId: 'a', sourceType: 'ingredient', sourceId: 'bread', displayName: 'Bread', amount: 2, unit: 'slice', resolvedGrams: 80, nutrients: { calories: 200, protein: 8 },
    });
    expect(pickedItem({ of: 'food', food: food({ measurementMethod: 'volume' }) }, { value: 200 }, 'a')).toMatchObject({ unit: 'ml', resolvedMilliliters: 200, nutrients: { calories: 500 } });
    expect(pickedItem(bread, { value: Number.NaN }, 'a')).toMatchObject({ amount: 0, nutrients: { calories: 0 } });
  });

  it('logs a recipe in servings', () => {
    expect(pickedItem(soup, { value: 1 }, 'a')).toMatchObject({ sourceType: 'recipe', unit: 'serving', nutrients: { calories: 125, protein: 5 } });
  });

  it('quick adds what was last logged', () => {
    const slices = pickedItem(bread, { value: 3, unit: servingUnits(sliced)[0] }, 'a');
    const grams = pickedItem(bread, { value: 55 }, 'b');
    const earlier = meal('2026-12-20T08:00:00', [grams]);
    const later = meal('2026-12-21T08:00:00', [slices]);
    expect(usualAmounts([later, earlier])(bread)).toMatchObject({ value: 3, unit: { name: 'slice' } });
    expect(usualAmounts([earlier])(bread)).toEqual({ value: 55 });
    expect(usualAmounts([])(bread)).toEqual(defaultPortion(bread));
    // The food lost its slices since: 3 of them are not 3 g.
    expect(usualAmounts([later])({ of: 'food', food: food() })).toEqual({ value: 100 });
    expect(usualAmounts([meal('2026-12-20T08:00:00', [pickedItem(soup, { value: 2 }, 'c')])])(soup)).toEqual({ value: 2 });
  });

  it('lists what was eaten lately once each, and nothing deleted', () => {
    const items = [pickedItem(bread, { value: 1 }, 'a'), pickedItem(soup, { value: 1 }, 'b')];
    const meals = [meal('2026-12-20T08:00:00', items), meal('2026-12-21T08:00:00', [items[0]!, { ...items[0]!, sourceId: 'gone' }])];
    expect(recentPicks(meals, [sliced], [recipe])).toEqual([bread, soup]);
    expect(recentPicks(meals, [sliced], [recipe], 1)).toEqual([bread]);
    expect(addedCount(items, soup)).toBe(1);
  });

  it('finds favorites by name', () => {
    expect(favorites([soup, bread], ['soup', 'bread', 'gone'], '')).toEqual([bread, soup]);
    expect(favorites([soup, bread], ['soup'], 'bre')).toEqual([]);
  });
});

describe('amounts', () => {
  it.each([['1,5', 1.5], ['1.5', 1.5], [' 2 ', 2], ['', 0], ['-3', 0], ['nan', 0], ['1e400', 0], ['9999999', 1_000_000]])('reads %j as %d', (text, value) => {
    expect(enteredAmount(text)).toBe(value);
  });

  it('writes one the field can read back', () => {
    expect(enteredAmount(amountText(1234.5))).toBe(1234.5);
  });

  it('keeps the quantity when going back to grams', () => {
    const [slice] = servingUnits(sliced);
    expect(inUnit({ value: 3, unit: slice }, undefined)).toEqual({ value: 120 });
    expect(inUnit({ value: 120 }, slice)).toEqual({ value: 1, unit: slice });
    expect(inUnit({ value: 3, unit: slice }, slice)).toEqual({ value: 3, unit: slice });
  });

  it('scales all an item holds to a corrected amount', () => {
    const item = pickedItem(bread, { value: 50 }, 'a');
    expect(withAmount(item, 100)).toEqual(pickedItem(bread, { value: 100 }, 'a'));
    expect(withAmount({ ...item, amount: 0 }, 10).nutrients).toEqual({ calories: 0, protein: 0 });
  });
});

it("adds the day's other meals to the plate, each once", () => {
  const plate = meal('2026-12-26T12:00:00', [pickedItem(bread, { value: 100 }, 'a')]);
  const breakfast = meal('2026-12-26T08:00:00', [pickedItem(bread, { value: 200 }, 'b')]);
  const yesterday = meal('2026-12-25T08:00:00', [pickedItem(bread, { value: 200 }, 'c')]);
  expect(totalsInScope(plate, [breakfast, yesterday, plate], 'plate').calories).toBe(250);
  expect(totalsInScope(plate, [breakfast, yesterday, plate], 'day').calories).toBe(750);
});

describe('quick add', () => {
  const form = { ...emptyQuickAdd, name: ' Lunch ' };

  it('needs some energy, and a name only if there is one to give', () => {
    expect(quickAddItem(form, newId)).toBeUndefined();
    expect(quickAddItem({ ...emptyQuickAdd, energy: '300' }, newId)).toMatchObject({ displayName: 'Quick Add', nutrients: { calories: 300 } });
  });

  it('takes the energy from the macros unless it is typed', () => {
    const macros = { ...form, protein: '20', carbs: '30', fat: '10', alcohol: '5' };
    expect(macroEnergy(macros)).toBe(325);
    expect(macroEnergy({ ...macros, energyUnit: 'kJ' })).toBe(1360);
    expect(quickAddItem(macros, newId)).toMatchObject({ displayName: 'Lunch', amount: 1, unit: 'serving', sourceType: 'quick_add', nutrients: { calories: 325, protein: 20, carbs: 30, fat_total: 10 } });
    expect(quickAddItem({ ...macros, energy: '400' }, newId)?.nutrients.calories).toBe(400);
    expect(quickAddItem({ ...form, energy: '418.4', energyUnit: 'kJ' }, newId)?.nutrients).toEqual({ calories: expect.closeTo(100) });
  });

  it('converts ounces', () => {
    expect(quickAddItem({ ...form, protein: '1', macroUnit: 'oz' }, newId)?.nutrients).toEqual({ calories: 113, protein: expect.closeTo(28.35) });
  });
});

describe('what is saved', () => {
  const [first, second] = [pickedItem(bread, { value: 50 }, 'a'), pickedItem(soup, { value: 1 }, 'b')];
  const logged = meal('2026-12-26T08:00:00', [first!, second!]);
  const apply = (store: ReturnType<typeof memoryStore>, change: Change) => applyChanges(store, [change]);
  const read = (store: ReturnType<typeof memoryStore>) => [...store.documents.values()].map((stored) => mealLog.decode(stored));

  it('changes and deletes foods, and the meal with its last one', async () => {
    const store = memoryStore();
    await apply(store, mealSaved(logged));
    expect(store.documents.has(`users/me/meal_logs/${logged.mealId}`)).toBe(true);
    expect(read(store)).toEqual([logged]);
    const changed = withAmount(first!, 75);
    await apply(store, itemChanged(logged, changed));
    expect(read(store)[0]!.items).toEqual([changed, second]);
    await apply(store, itemDeleted(logged, 'a'));
    expect(read(store)[0]!.items).toEqual([second]);
    await apply(store, itemDeleted({ ...logged, items: [second!] }, 'b'));
    expect(read(store)).toEqual([]);
  });

  it('keeps a plate on the device, for its account', () => {
    const device = memoryDeviceStore();
    const drafts = mealDrafts(device);
    const heard = jest.fn();
    const stop = drafts.subscribe(heard);
    drafts.keep(logged);
    // Read again as after a restart.
    expect(mealDrafts(device).read('me')).toEqual(logged);
    expect(mealDrafts(device).read('someone else')).toBeUndefined();
    drafts.keep({ ...logged, items: [] });
    expect(mealDrafts(device).read('me')).toBeUndefined();
    expect(heard).toHaveBeenCalledTimes(2);
    stop();
  });

  it('starts again from a draft it cannot read', () => {
    expect(decodeDraft('{"meal_id":1}')).toBeUndefined();
    expect(decodeDraft('not json')).toBeUndefined();
  });
});
