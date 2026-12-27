/** Making a food of one's own (`create_food.dart`, `create_food_cubit.dart`): what is typed, and the food it makes. */
import type { MessageKey } from '@/l10n';
import type { Food, NutrientKey, NutrientMap } from '@/models/nutrition';

import { enteredAmount, enteredFigure, kilojoulesPerKilocalorie } from './logMeal';

/** The figures are for one serving, as on a packet. Each is kept as typed. */
export type FoodForm = {
  name: string;
  brand: string;
  barcode: string;
  /** On the device. */
  photo?: string;
  /** Of one serving, in grams. */
  servingWeight: string;
  /** How many of `portionName` a serving is. */
  portionSize: string;
  portionName: string;
  energy: string;
  energyUnit: 'kcal' | 'kJ';
  nutrients: Partial<Record<NutrientKey, string>>;
};

export const emptyFood = (portionName: string): FoodForm => ({
  name: '', brand: '', barcode: '', servingWeight: '', portionSize: '1', portionName, energy: '', energyUnit: 'kcal', nutrients: {},
});

type Field = { key: NutrientKey; name: MessageKey };
export type NutrientGroup = { title: MessageKey; fields: Field[] };

/** Every nutrient the form asks for, energy aside. Each is typed in the unit it is stored in. */
export const nutrientGroups: NutrientGroup[] = [
  {
    title: 'createFoodMacros',
    fields: [
      { key: 'protein', name: 'foodFieldProtein' },
      { key: 'carbs', name: 'foodFieldCarbs' },
      { key: 'fat_total', name: 'foodFieldFats' },
    ],
  },
  {
    title: 'createFoodCarbsBreakdown',
    fields: [
      { key: 'fiber', name: 'foodFieldFiber' },
      { key: 'starch', name: 'foodFieldStarch' },
      { key: 'sugar', name: 'foodFieldSugars' },
      { key: 'added_sugars', name: 'foodFieldAddedSugars' },
    ],
  },
  {
    title: 'createFoodFatsBreakdown',
    fields: [
      { key: 'fat_monounsaturated', name: 'foodFieldMonounsaturatedFat' },
      { key: 'fat_polyunsaturated', name: 'foodFieldPolyunsaturatedFat' },
      { key: 'omega_3', name: 'foodFieldOmega3' },
      { key: 'omega_3_ala', name: 'foodFieldOmega3Ala' },
      { key: 'omega_3_dha', name: 'foodFieldOmega3Dha' },
      { key: 'omega_3_epa', name: 'foodFieldOmega3Epa' },
      { key: 'omega_6', name: 'foodFieldOmega6' },
      { key: 'fat_saturated', name: 'foodFieldSaturatedFat' },
      { key: 'fat_trans', name: 'foodFieldTransFat' },
    ],
  },
  {
    title: 'createFoodProteinBreakdown',
    fields: [
      { key: 'cysteine', name: 'foodFieldCysteine' },
      { key: 'histidine', name: 'foodFieldHistidine' },
      { key: 'isoleucine', name: 'foodFieldIsoleucine' },
      { key: 'leucine', name: 'foodFieldLeucine' },
      { key: 'lysine', name: 'foodFieldLysine' },
      { key: 'methionine', name: 'foodFieldMethionine' },
      { key: 'phenylalanine', name: 'foodFieldPhenylalanine' },
      { key: 'threonine', name: 'foodFieldThreonine' },
      { key: 'tryptophan', name: 'foodFieldTryptophan' },
      { key: 'tyrosine', name: 'foodFieldTyrosine' },
      { key: 'valine', name: 'foodFieldValine' },
    ],
  },
  {
    title: 'createFoodVitaminsBreakdown',
    fields: [
      { key: 'thiamin_mg', name: 'foodFieldThiamine' },
      { key: 'riboflavin_mg', name: 'foodFieldRiboflavin' },
      { key: 'niacin_mg', name: 'foodFieldNiacin' },
      { key: 'pantothenic_acid_mg', name: 'foodFieldPantothenicAcid' },
      { key: 'vitamin_b6_mg', name: 'foodFieldPyridoxine' },
      { key: 'vitamin_b12_mcg', name: 'foodFieldCobalamin' },
      { key: 'folate_mcg', name: 'foodFieldFolate' },
      { key: 'vitamin_a_mcg', name: 'foodFieldVitaminA' },
      { key: 'vitamin_c_mg', name: 'foodFieldVitaminC' },
      { key: 'vitamin_d_mcg', name: 'foodFieldVitaminD' },
      { key: 'vitamin_e_mg', name: 'foodFieldVitaminE' },
      { key: 'vitamin_k_mcg', name: 'foodFieldVitaminK' },
    ],
  },
  {
    title: 'createFoodMineralsBreakdown',
    fields: [
      { key: 'calcium_mg', name: 'foodFieldCalcium' },
      { key: 'copper_mg', name: 'foodFieldCopper' },
      { key: 'iron_mg', name: 'foodFieldIron' },
      { key: 'magnesium_mg', name: 'foodFieldMagnesium' },
      { key: 'manganese_mg', name: 'foodFieldManganese' },
      { key: 'phosphorus_mg', name: 'foodFieldPhosphorus' },
      { key: 'potassium_mg', name: 'foodFieldPotassium' },
      { key: 'selenium_mcg', name: 'foodFieldSelenium' },
      { key: 'sodium_mg', name: 'foodFieldSodium' },
      { key: 'zinc_mg', name: 'foodFieldZinc' },
    ],
  },
  {
    title: 'createFoodOther',
    fields: [
      { key: 'alcohol', name: 'foodFieldAlcohol' },
      { key: 'caffeine_mg', name: 'foodFieldCaffeine' },
      { key: 'cholesterol_mg', name: 'foodFieldCholesterol' },
      { key: 'water', name: 'foodFieldWater' },
    ],
  },
];

/** The unit a nutrient is stored in, which its name ends with unless it is grams. */
export const nutrientUnit = (key: NutrientKey) => /_(mg|mcg)$/.exec(key)?.[1] ?? 'g';

export type FoodStep = 'name' | 'serving' | 'facts';

/** Whether a step has what the food can't do without. */
export function isStepDone(step: FoodStep, form: FoodForm): boolean {
  if (step === 'name') return form.name.trim() !== '';
  if (step === 'serving') return enteredAmount(form.portionSize) > 0 && form.portionName.trim() !== '';
  return enteredAmount(form.energy) > 0;
}

/** Whether closing would lose anything typed. The later steps are only reached with a name. */
export const hasFoodChanges = ({ name, brand, barcode, photo }: FoodForm) => photo !== undefined || [name, brand, barcode].some((typed) => typed.trim() !== '');

/**
 * The food, or `undefined` until every step is done. Foods are stored per 100 g, so a serving's
 * figures are scaled to that when its weight is known. A nutrient left blank is absent, not zero.
 */
export function createdFood(form: FoodForm, { id, uid, now, imageUrl }: { id: string; uid: string; now: Date; imageUrl?: string }): Food | undefined {
  if (!(['name', 'serving', 'facts'] as const).every((step) => isStepDone(step, form))) return undefined;
  const servingWeight = enteredAmount(form.servingWeight) || undefined;
  const per100 = servingWeight ? 100 / servingWeight : 1;
  const nutrients: NutrientMap = { calories: (enteredAmount(form.energy) / (form.energyUnit === 'kJ' ? kilojoulesPerKilocalorie : 1)) * per100 };
  for (const [key, typed] of Object.entries(form.nutrients) as [NutrientKey, string][]) {
    const figure = enteredFigure(typed);
    if (figure !== undefined) nutrients[key] = figure * per100;
  }
  return {
    ingredientId: id,
    authorId: uid,
    name: form.name.trim(),
    brandName: form.brand.trim() || undefined,
    barcode: form.barcode.trim() || undefined,
    measurementMethod: 'weight',
    nutrients,
    servingWeight,
    portionSize: enteredAmount(form.portionSize),
    portionName: form.portionName.trim(),
    imageUrl,
    dateCreated: now,
    dateModified: now,
  };
}
