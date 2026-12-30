import type { MessageKey } from '@/l10n';
import type { NutrientKey, NutrientMap } from '@/models/nutrition';

type Line = { key: NutrientKey; name: MessageKey; unit: string };

/** What a food's page lists, per 100 g (`food_detail_page.dart`). */
const sections: { title: MessageKey; lines: Line[] }[] = [
  {
    title: 'foodDetailNutrition',
    lines: [
      { key: 'calories', name: 'foodDetailCalories', unit: 'kcal' },
      { key: 'protein', name: 'foodDetailProtein', unit: 'g' },
      { key: 'carbs', name: 'foodDetailCarbohydrates', unit: 'g' },
      { key: 'fat_total', name: 'foodDetailTotalFat', unit: 'g' },
      { key: 'fat_saturated', name: 'foodDetailSaturatedFat', unit: 'g' },
      { key: 'fat_monounsaturated', name: 'foodDetailMonounsaturatedFat', unit: 'g' },
      { key: 'fat_polyunsaturated', name: 'foodDetailPolyunsaturatedFat', unit: 'g' },
      { key: 'fiber', name: 'foodDetailDietaryFiber', unit: 'g' },
      { key: 'sugar', name: 'foodDetailTotalSugars', unit: 'g' },
    ],
  },
  {
    title: 'foodDetailMacrominerals',
    lines: [
      { key: 'calcium_mg', name: 'foodDetailCalcium', unit: 'mg' },
      { key: 'phosphorus_mg', name: 'foodDetailPhosphorus', unit: 'mg' },
      { key: 'magnesium_mg', name: 'foodDetailMagnesium', unit: 'mg' },
      { key: 'sodium_mg', name: 'foodDetailSodium', unit: 'mg' },
      { key: 'potassium_mg', name: 'foodDetailPotassium', unit: 'mg' },
      { key: 'chloride_mg', name: 'foodDetailChloride', unit: 'mg' },
    ],
  },
  {
    title: 'foodDetailTraceMinerals',
    lines: [
      { key: 'iron_mg', name: 'foodDetailIron', unit: 'mg' },
      { key: 'zinc_mg', name: 'foodDetailZinc', unit: 'mg' },
      { key: 'copper_mg', name: 'foodDetailCopper', unit: 'mg' },
      { key: 'manganese_mg', name: 'foodDetailManganese', unit: 'mg' },
      { key: 'iodine_mcg', name: 'foodDetailIodine', unit: 'μg' },
      { key: 'selenium_mcg', name: 'foodDetailSelenium', unit: 'μg' },
      { key: 'molybdenum_mcg', name: 'foodDetailMolybdenum', unit: 'μg' },
      { key: 'chromium_mcg', name: 'foodDetailChromium', unit: 'μg' },
    ],
  },
  {
    title: 'foodDetailFatSoluble',
    lines: [
      { key: 'vitamin_a_mcg', name: 'foodDetailVitaminA', unit: 'mcg RAE' },
      { key: 'vitamin_d_mcg', name: 'foodDetailVitaminD', unit: 'mcg' },
      { key: 'vitamin_e_mg', name: 'foodDetailVitaminE', unit: 'mg α-tocopherol' },
      { key: 'vitamin_k_mcg', name: 'foodDetailVitaminK', unit: 'mcg' },
    ],
  },
  {
    title: 'foodDetailWaterSoluble',
    lines: [
      { key: 'thiamin_mg', name: 'foodDetailThiamin', unit: 'mg' },
      { key: 'riboflavin_mg', name: 'foodDetailRiboflavin', unit: 'mg' },
      { key: 'niacin_mg', name: 'foodDetailNiacin', unit: 'mg NE' },
      { key: 'pantothenic_acid_mg', name: 'foodDetailPantothenicAcid', unit: 'mg' },
      { key: 'vitamin_b6_mg', name: 'foodDetailVitaminB6', unit: 'mg' },
      { key: 'folate_mcg', name: 'foodDetailFolate', unit: 'mcg DFE' },
      { key: 'vitamin_b12_mcg', name: 'foodDetailVitaminB12', unit: 'mcg' },
      { key: 'biotin_mcg', name: 'foodDetailBiotin', unit: 'mcg' },
      { key: 'vitamin_c_mg', name: 'foodDetailVitaminC', unit: 'mg' },
    ],
  },
  {
    title: 'foodDetailBioactive',
    lines: [
      { key: 'cholesterol_mg', name: 'foodDetailCholesterol', unit: 'mg' },
      { key: 'caffeine_mg', name: 'foodDetailCaffeine', unit: 'mg' },
    ],
  },
];

/** Always listed, so a food that is missing one says so. */
const always: readonly NutrientKey[] = ['calories', 'protein', 'carbs', 'fat_total'];

/** The sections with anything recorded, and only those lines. */
export const foodNutrients = (nutrients: NutrientMap) =>
  sections
    .map(({ title, lines }) => ({ title, lines: lines.filter(({ key }) => nutrients[key] !== undefined || always.includes(key)) }))
    .filter(({ lines }) => lines.length > 0);
