/** A day's nutrients beyond the macros (`nutrition_overview.dart`). */
import { type Macros, sumMacros } from '@maths';

import type { MessageKey } from '@/l10n';
import type { MealLog, NutrientKey } from '@/models/nutrition';

import { itemMacros, totalsOf } from './mealDay';

export type NutrientSection = 'carbs' | 'fats' | 'vitamins' | 'minerals' | 'other';
type Line = { key: NutrientKey | 'netCarbs'; name: MessageKey; unit: 'g' | 'mg' | 'mcg' };
export type NutrientLine = Line & { value: number };

export const nutrientSections: { section: NutrientSection; title: MessageKey; lines: Line[] }[] = [
  {
    section: 'carbs',
    title: 'nutritionOverviewCarbBreakdown',
    lines: [
      { key: 'fiber', name: 'nutrientFiber', unit: 'g' },
      { key: 'sugar', name: 'nutrientSugar', unit: 'g' },
      { key: 'netCarbs', name: 'nutrientNetCarbs', unit: 'g' },
    ],
  },
  {
    section: 'fats',
    title: 'nutritionOverviewFatBreakdown',
    lines: [
      { key: 'fat_saturated', name: 'nutrientSaturated', unit: 'g' },
      { key: 'fat_monounsaturated', name: 'nutrientMonounsaturated', unit: 'g' },
      { key: 'fat_polyunsaturated', name: 'nutrientPolyunsaturated', unit: 'g' },
    ],
  },
  {
    section: 'vitamins',
    title: 'nutritionOverviewVitamins',
    lines: [
      { key: 'vitamin_a_mcg', name: 'nutrientVitaminA', unit: 'mcg' },
      { key: 'vitamin_b6_mg', name: 'nutrientVitaminB6', unit: 'mg' },
      { key: 'vitamin_b12_mcg', name: 'nutrientVitaminB12', unit: 'mcg' },
      { key: 'vitamin_c_mg', name: 'nutrientVitaminC', unit: 'mg' },
      { key: 'vitamin_d_mcg', name: 'nutrientVitaminD', unit: 'mcg' },
      { key: 'vitamin_e_mg', name: 'nutrientVitaminE', unit: 'mg' },
      { key: 'vitamin_k_mcg', name: 'nutrientVitaminK', unit: 'mcg' },
      { key: 'thiamin_mg', name: 'nutrientThiamin', unit: 'mg' },
      { key: 'riboflavin_mg', name: 'nutrientRiboflavin', unit: 'mg' },
      { key: 'niacin_mg', name: 'nutrientNiacin', unit: 'mg' },
      { key: 'pantothenic_acid_mg', name: 'nutrientPantothenicAcid', unit: 'mg' },
      { key: 'folate_mcg', name: 'nutrientFolate', unit: 'mcg' },
    ],
  },
  {
    section: 'minerals',
    title: 'nutritionOverviewMinerals',
    lines: [
      { key: 'sodium_mg', name: 'nutrientSodium', unit: 'mg' },
      { key: 'potassium_mg', name: 'nutrientPotassium', unit: 'mg' },
      { key: 'calcium_mg', name: 'nutrientCalcium', unit: 'mg' },
      { key: 'iron_mg', name: 'nutrientIron', unit: 'mg' },
      { key: 'magnesium_mg', name: 'nutrientMagnesium', unit: 'mg' },
      { key: 'zinc_mg', name: 'nutrientZinc', unit: 'mg' },
      { key: 'copper_mg', name: 'nutrientCopper', unit: 'mg' },
      { key: 'manganese_mg', name: 'nutrientManganese', unit: 'mg' },
      { key: 'phosphorus_mg', name: 'nutrientPhosphorus', unit: 'mg' },
      { key: 'selenium_mcg', name: 'nutrientSelenium', unit: 'mcg' },
    ],
  },
  {
    section: 'other',
    title: 'nutritionOverviewOther',
    lines: [
      { key: 'cholesterol_mg', name: 'nutrientCholesterol', unit: 'mg' },
      { key: 'caffeine_mg', name: 'nutrientCaffeine', unit: 'mg' },
    ],
  },
];

/** The rest a food can record, which only the meal logger lists (`nutrient_breakdown.dart`). */
const more: Record<NutrientSection, Line[]> = {
  carbs: [
    { key: 'added_sugars', name: 'nutrientAddedSugars', unit: 'g' },
    { key: 'starch', name: 'foodFieldStarch', unit: 'g' },
  ],
  fats: [
    { key: 'fat_trans', name: 'foodFieldTransFat', unit: 'g' },
    { key: 'omega_3', name: 'foodFieldOmega3', unit: 'g' },
    { key: 'omega_3_ala', name: 'foodFieldOmega3Ala', unit: 'g' },
    { key: 'omega_3_dha', name: 'foodFieldOmega3Dha', unit: 'g' },
    { key: 'omega_3_epa', name: 'foodFieldOmega3Epa', unit: 'g' },
    { key: 'omega_6', name: 'foodFieldOmega6', unit: 'g' },
  ],
  vitamins: [{ key: 'biotin_mcg', name: 'nutrientBiotin', unit: 'mcg' }],
  minerals: [
    { key: 'iodine_mcg', name: 'foodDetailIodine', unit: 'mcg' },
    { key: 'chloride_mg', name: 'foodDetailChloride', unit: 'mg' },
    { key: 'chromium_mcg', name: 'foodDetailChromium', unit: 'mcg' },
    { key: 'molybdenum_mcg', name: 'foodDetailMolybdenum', unit: 'mcg' },
  ],
  other: [
    { key: 'alcohol', name: 'foodFieldAlcohol', unit: 'g' },
    { key: 'water', name: 'foodFieldWater', unit: 'g' },
  ],
};
const aminoAcids: Line[] = [
  { key: 'cysteine', name: 'foodFieldCysteine', unit: 'g' },
  { key: 'histidine', name: 'foodFieldHistidine', unit: 'g' },
  { key: 'isoleucine', name: 'foodFieldIsoleucine', unit: 'g' },
  { key: 'leucine', name: 'foodFieldLeucine', unit: 'g' },
  { key: 'lysine', name: 'foodFieldLysine', unit: 'g' },
  { key: 'methionine', name: 'foodFieldMethionine', unit: 'g' },
  { key: 'phenylalanine', name: 'foodFieldPhenylalanine', unit: 'g' },
  { key: 'threonine', name: 'foodFieldThreonine', unit: 'g' },
  { key: 'tryptophan', name: 'foodFieldTryptophan', unit: 'g' },
  { key: 'tyrosine', name: 'foodFieldTyrosine', unit: 'g' },
  { key: 'valine', name: 'foodFieldValine', unit: 'g' },
];

/** Every nutrient there is but the macros. */
export const allNutrientSections: Pick<(typeof nutrientSections)[number], 'title' | 'lines'>[] = [
  { title: 'nutrientCategoryProtein', lines: aminoAcids },
  ...nutrientSections.map(({ section, title, lines }) => ({ title, lines: [...lines, ...more[section]] })),
];

/** What the meals add up to in each nutrient recorded. Net carbs need the fiber to be known. */
export function nutrientTotals(meals: readonly MealLog[]): Partial<Record<Line['key'], number>> {
  const totals: Partial<Record<Line['key'], number>> = {};
  for (const { nutrients } of meals.flatMap(({ items }) => items)) {
    for (const [key, value] of Object.entries(nutrients) as [NutrientKey, number][]) {
      if (value > 0) totals[key] = (totals[key] ?? 0) + value;
    }
  }
  if (totals.fiber !== undefined) totals.netCarbs = Math.max(totalsOf(meals).carbGrams - totals.fiber, 0);
  return totals;
}

/** The sections with something recorded, and only those lines. */
export function nutrientBreakdown(meals: readonly MealLog[], sections: typeof allNutrientSections = nutrientSections) {
  const totals = nutrientTotals(meals);
  return sections
    .map(({ title, lines }) => ({
      title,
      lines: lines.flatMap((line): NutrientLine[] => (totals[line.key] === undefined ? [] : [{ ...line, value: totals[line.key]! }])),
    }))
    .filter(({ lines }) => lines.length > 0);
}

/** The day's foods by name, the most calories first. */
export function contributors(meals: readonly MealLog[]): { name: string; macros: Macros }[] {
  const byName = new Map<string, Macros[]>();
  for (const item of meals.flatMap(({ items }) => items)) byName.set(item.displayName, [...(byName.get(item.displayName) ?? []), itemMacros(item)]);
  return [...byName].map(([name, eaten]) => ({ name, macros: sumMacros(eaten) })).sort((a, b) => b.macros.calories - a.macros.calories);
}
