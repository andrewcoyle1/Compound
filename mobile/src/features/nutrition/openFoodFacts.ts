/** Foods from Open Food Facts (`open_food_facts_mapping.dart`, `meal_logging.dart`). One has no author until it is kept. */
import type { Food, NutrientKey, NutrientMap } from '@/models/nutrition';

type Values = Record<string, unknown>;
const isValues = (value: unknown): value is Values => typeof value === 'object' && value !== null && !Array.isArray(value);
const textOf = (value: unknown) => (typeof value === 'string' ? value : undefined);
const numberOf = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : undefined);

/** The same product always has the same id, so it is kept once however it is found. */
const productId = (barcode: string) => `off-${barcode}`;

/** "2 biscuits (37.5 g)" is 2 of "biscuits (37.5 g)". Text with no number in front is one of itself. */
export function servingSize(text: string): { portionSize: number; portionName: string } {
  const serving = text.trim();
  const [, count, name] = /^(\d+(?:\.\d+)?)\s*([^\d].*)$/.exec(serving) ?? [];
  return count && name?.trim() ? { portionSize: Number(count), portionName: name.trim() } : { portionSize: 1, portionName: serving };
}

/** Open Food Facts gives grams. A nutrient can be under more than one name, and the first found wins. */
const grams = { g: 1, mg: 1000, mcg: 1_000_000 } as const;
const productNutrients: [NutrientKey, names: string[], unit: keyof typeof grams][] = [
  ['protein', ['proteins'], 'g'],
  ['carbs', ['carbohydrates'], 'g'],
  ['fat_total', ['fat'], 'g'],
  ['fat_saturated', ['saturated-fat'], 'g'],
  ['fiber', ['fiber'], 'g'],
  ['sugar', ['sugars'], 'g'],
  ['sodium_mg', ['sodium'], 'mg'],
  ['potassium_mg', ['potassium'], 'mg'],
  ['calcium_mg', ['calcium'], 'mg'],
  ['iron_mg', ['iron'], 'mg'],
  ['magnesium_mg', ['magnesium'], 'mg'],
  ['zinc_mg', ['zinc'], 'mg'],
  ['phosphorus_mg', ['phosphorus'], 'mg'],
  ['manganese_mg', ['manganese'], 'mg'],
  ['copper_mg', ['copper'], 'mg'],
  ['chloride_mg', ['chloride'], 'mg'],
  ['cholesterol_mg', ['cholesterol'], 'mg'],
  ['caffeine_mg', ['caffeine'], 'mg'],
  ['vitamin_c_mg', ['vitamin-c'], 'mg'],
  ['vitamin_e_mg', ['vitamin-e'], 'mg'],
  ['vitamin_b6_mg', ['vitamin-b6'], 'mg'],
  ['thiamin_mg', ['vitamin-b1', 'thiamin'], 'mg'],
  ['riboflavin_mg', ['vitamin-b2', 'riboflavin'], 'mg'],
  ['niacin_mg', ['vitamin-pp', 'niacin'], 'mg'],
  ['pantothenic_acid_mg', ['pantothenic-acid'], 'mg'],
  ['vitamin_a_mcg', ['vitamin-a'], 'mcg'],
  ['vitamin_d_mcg', ['vitamin-d'], 'mcg'],
  ['vitamin_k_mcg', ['vitamin-k'], 'mcg'],
  ['vitamin_b12_mcg', ['vitamin-b12'], 'mcg'],
  ['biotin_mcg', ['biotin', 'vitamin-b7'], 'mcg'],
  ['folate_mcg', ['vitamin-b9', 'folates'], 'mcg'],
  ['iodine_mcg', ['iodine'], 'mcg'],
  ['selenium_mcg', ['selenium'], 'mcg'],
];
const kilojoulesPerKilocalorie = 4.184;

/** A product's `nutriments` per 100 g. Calories come from kilojoules when only those are given. */
export function nutrientsOf(nutriments: unknown): NutrientMap {
  const values = isValues(nutriments) ? nutriments : {};
  const per100 = (name: string) => numberOf(values[`${name}_100g`]);
  const kilojoules = per100('energy-kj') ?? per100('energy');
  const nutrients: NutrientMap = {};
  const calories = per100('energy-kcal') ?? (kilojoules === undefined ? undefined : kilojoules / kilojoulesPerKilocalorie);
  if (calories !== undefined) nutrients.calories = calories;
  for (const [key, names, unit] of productNutrients) {
    const amount = names.map(per100).find((value) => value !== undefined);
    if (amount !== undefined) nutrients[key] = amount * grams[unit];
  }
  return nutrients;
}

type Found = { id: string; name: string; brand?: string; barcode?: string; serving?: string; servingWeight?: number; image?: string; nutrients: NutrientMap };

const foodOf = ({ id, name, brand, barcode, serving, servingWeight, image, nutrients }: Found, now: Date): Food => ({
  ingredientId: id,
  name,
  brandName: brand || undefined,
  measurementMethod: 'weight',
  nutrients,
  barcode,
  servingWeight,
  ...(serving?.trim() ? servingSize(serving) : {}),
  imageUrl: image,
  dateCreated: now,
  dateModified: now,
});

/** A product looked up by its barcode. One with no name is no use, and reads as missing. */
export function productFood(product: unknown, barcode: string, now: Date): Food | undefined {
  if (!isValues(product)) return undefined;
  const name = textOf(product.product_name)?.trim();
  if (!name) return undefined;
  // Their own form of the code, which a search result for the same product also has.
  const code = textOf(product.code) || barcode;
  const weight = typeof product.serving_quantity === 'string' && product.serving_quantity.trim() ? Number(product.serving_quantity) : product.serving_quantity;
  return foodOf(
    {
      id: productId(code), name, barcode: code, brand: textOf(product.brands), serving: textOf(product.serving_size), servingWeight: numberOf(weight),
      image: textOf(product.image_front_small_url) ?? textOf(product.image_url), nutrients: nutrientsOf(product.nutriments),
    },
    now,
  );
}

/** A search row has each of these under its name in camel case. */
const searchedNutrients: readonly NutrientKey[] = ['calories', ...productNutrients.map(([key]) => key)];
const camel = (key: string) => key.replace(/_(\w)/g, (_, letter: string) => letter.toUpperCase());

/** What the `foodSearch` function found. A row that can't be read is left out. */
export function searchedFoods(products: readonly unknown[], now: Date, newId: () => string): Food[] {
  return products.flatMap((row) => {
    if (!isValues(row)) return [];
    const name = textOf(row.name)?.trim();
    if (!name) return [];
    const code = textOf(row.code);
    const nutrients: NutrientMap = {};
    for (const key of searchedNutrients) {
      const value = numberOf(row[camel(key)]);
      if (value !== undefined) nutrients[key] = value;
    }
    return foodOf(
      { id: code ? productId(code) : newId(), name, barcode: code, brand: textOf(row.brandName), serving: textOf(row.servingSize), servingWeight: numberOf(row.servingWeight), image: textOf(row.imageURL), nutrients },
      now,
    );
  });
}

/** Those not already among the user's own. */
export const notYetKept = (found: readonly Food[], library: readonly Food[]) => {
  const kept = new Set(library.map(({ ingredientId }) => ingredientId));
  return found.filter(({ ingredientId }) => !kept.has(ingredientId));
};

/** A 12-digit American code is the 13-digit one with a zero in front, and clients have saved both. */
const barcodeDigits = (barcode: string) => barcode.trim().replace(/^0+/, '');
export const withBarcode = (foods: readonly Food[], barcode: string) =>
  foods.find((food) => food.barcode !== undefined && barcodeDigits(food.barcode) !== '' && barcodeDigits(food.barcode) === barcodeDigits(barcode));

/** The regions whose own products come first; any other searches the world. */
const countries: Record<string, string> = {
  AR: 'argentina', AT: 'austria', AU: 'australia', BE: 'belgium', BR: 'brazil', CA: 'canada', CH: 'switzerland', CL: 'chile', CO: 'colombia', DE: 'germany',
  DK: 'denmark', ES: 'spain', FI: 'finland', FR: 'france', GB: 'united-kingdom', IE: 'ireland', IN: 'india', IT: 'italy', MX: 'mexico', NL: 'netherlands',
  NO: 'norway', NZ: 'new-zealand', PE: 'peru', PL: 'poland', PT: 'portugal', SE: 'sweden', US: 'united-states', ZA: 'south-africa',
};
/** The country's tag on Open Food Facts. */
export const countryTag = (region: string | null | undefined) => {
  const country = countries[region?.toUpperCase() ?? ''];
  return country && `en:${country}`;
};
