/** What the AI makes of a meal's photo or description, and of a nutrition label (`food_analysis_item.dart`, `ai_repository.dart`, `label_scanner_cubit.dart`). */
import { type Value, double, list, model, optional, string } from '@/models/codec';
import type { Food, MealItem, NutrientKey, NutrientMap } from '@/models/nutrition';

import { scaled } from './portions';

/** The figures are for `amountGrams`, not per 100 g. One the AI didn't give is absent, which isn't zero. */
const estimate = model(
  {
    name: string,
    amountGrams: double,
    calories: optional(double),
    proteinGrams: optional(double),
    carbGrams: optional(double),
    fatGrams: optional(double),
    /** The food the server filed it under. */
    ingredientId: optional(string),
  },
  { naming: 'camel' },
);
export type Estimate = Value<typeof estimate>;

const answer = model({ items: list(estimate) }, { naming: 'camel' });
/** Throws when the AI's answer isn't what was asked for. */
export const estimatesIn = (value: unknown): Estimate[] => answer.decode(value).items;

const estimatedNutrients = ({ calories, proteinGrams, carbGrams, fatGrams }: Estimate): NutrientMap =>
  Object.fromEntries(Object.entries({ calories, protein: proteinGrams, carbs: carbGrams, fat_total: fatGrams }).filter(([, value]) => value !== undefined));

/** The estimate as something eaten, as it stands. */
export const estimatedItem = (of: Estimate, newId: () => string): MealItem => ({
  itemId: newId(),
  sourceType: 'ingredient',
  sourceId: of.ingredientId ?? newId(),
  displayName: of.name,
  amount: of.amountGrams,
  unit: 'g',
  resolvedGrams: of.amountGrams,
  nutrients: estimatedNutrients(of),
});

/** The estimate as a food, so its amount can be changed. It is never kept in the library. */
export const estimatedFood = (of: Estimate, id: string, now: Date): Food => ({
  ingredientId: of.ingredientId ?? id,
  name: of.name,
  measurementMethod: 'weight',
  nutrients: scaled(estimatedNutrients(of), of.amountGrams > 0 ? 100 / of.amountGrams : 1),
  dateCreated: now,
  dateModified: now,
});

const label = model(
  {
    name: string,
    measurementMethod: optional(string),
    calories: optional(double),
    protein: optional(double),
    carbs: optional(double),
    fatTotal: optional(double),
    fatSaturated: optional(double),
    fiber: optional(double),
    sugar: optional(double),
    sodiumMg: optional(double),
    potassiumMg: optional(double),
    calciumMg: optional(double),
    ironMg: optional(double),
  },
  { naming: 'camel' },
);

/** The food on a nutrition label, per 100 g or 100 ml. Throws when the AI's answer isn't what was asked for. */
export function labelFood(value: unknown, { id, uid, now }: { id: string; uid: string; now: Date }): Food {
  const read = label.decode(value);
  const nutrients: Partial<Record<NutrientKey, number | undefined>> = {
    calories: read.calories, protein: read.protein, carbs: read.carbs, fat_total: read.fatTotal, fat_saturated: read.fatSaturated, fiber: read.fiber,
    sugar: read.sugar, sodium_mg: read.sodiumMg, potassium_mg: read.potassiumMg, calcium_mg: read.calciumMg, iron_mg: read.ironMg,
  };
  return {
    ingredientId: id,
    authorId: uid,
    name: read.name,
    measurementMethod: read.measurementMethod === 'volume' ? 'volume' : 'weight',
    nutrients: Object.fromEntries(Object.entries(nutrients).filter(([, amount]) => amount !== undefined)),
    dateCreated: now,
    dateModified: now,
  };
}

/**
 * What two readings of the camera must share for a label to count as read: its figures, in order of
 * size, since the lines come in any order. Undefined unless it looks like a nutrition label in English or Spanish.
 */
export function labelFigures(text: string): string | undefined {
  if (!/energ|calor|kcal/i.test(text) || !/prote[ií]n/i.test(text)) return undefined;
  return [...text.matchAll(/(\d+(?:[.,]\d+)?)\s*(?:kcal|kj|mg|µg|mcg|ml|g|%)/gi)]
    .map((match) => match[1]!.replaceAll(',', '.'))
    .sort()
    .join(' ');
}

/** The longest description of a meal that is sent. */
export const longestDescription = 500;
