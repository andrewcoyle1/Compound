import { type Codec, type Value, boolean, date, double, int, list, map, model, oneOf, optional, string, withDefault } from './codec';

/** Foods, meals, targets and check-ins (`meal_*.dart`, `food_*.dart`, `diet_plan.dart` and the rest in `compound_models`). */

export const mealItemSourceType = oneOf(['ingredient', 'recipe', 'quick_add']);
export const timestampSide = oneOf(['left', 'right']);
export const measurementMethod = oneOf(['weight', 'volume']);
export const ingredientAmountUnit = oneOf(['grams', 'milliliters', 'units']);
export const expenditureEstimationMethod = oneOf(['standard', 'bodyFatAware']);
/** `katchMcArdle` is the stored name of the Cunningham equation. */
export const bmrEquation = oneOf(['mifflinStJeor', 'harrisBenedict', 'katchMcArdle']);
export const expenditureCalculationMode = oneOf(['dynamic', 'fixed']);
export const expenditureAlgorithmVersion = oneOf(['v1']);
export const nutrientKey = oneOf([
  'calories', 'protein', 'carbs', 'fat_total', 'fat_saturated', 'fat_monounsaturated', 'fat_polyunsaturated', 'fat_trans', 'omega_3', 'omega_3_ala',
  'omega_3_dha', 'omega_3_epa', 'omega_6', 'fiber', 'sugar', 'added_sugars', 'starch', 'cysteine', 'histidine', 'isoleucine', 'leucine', 'lysine',
  'methionine', 'phenylalanine', 'threonine', 'tryptophan', 'tyrosine', 'valine', 'sodium_mg', 'potassium_mg', 'calcium_mg', 'iron_mg', 'magnesium_mg',
  'zinc_mg', 'copper_mg', 'manganese_mg', 'phosphorus_mg', 'selenium_mcg', 'chloride_mg', 'chromium_mcg', 'molybdenum_mcg', 'vitamin_a_mcg',
  'vitamin_b6_mg', 'vitamin_b12_mcg', 'vitamin_c_mg', 'vitamin_d_mcg', 'vitamin_e_mg', 'vitamin_k_mcg', 'biotin_mcg', 'folate_mcg', 'iodine_mcg',
  'niacin_mg', 'thiamin_mg', 'riboflavin_mg', 'pantothenic_acid_mg', 'caffeine_mg', 'cholesterol_mg', 'alcohol', 'water',
]);

export type NutrientKey = Value<typeof nutrientKey>;
/** Amounts by nutrient. One that is absent was not recorded, which is not the same as zero. */
export type NutrientMap = Partial<Record<NutrientKey, number>>;

/** Every value must be a number; a nutrient this build doesn't know, a NaN or an infinity is dropped. */
export const nutrientMap: Codec<NutrientMap> = {
  decode: (value) =>
    Object.fromEntries(
      Object.entries(map.decode(value))
        .map(([key, amount]) => [key, double.decode(amount)] as const)
        .filter(([key, amount]) => nutrientKey.values.some((known) => known === key) && Number.isFinite(amount)),
    ),
  encode: (value) => Object.fromEntries(Object.entries(value).filter(([, amount]) => Number.isFinite(amount))),
};

/** An unknown source is an ingredient. */
const storedSourceType: Codec<Value<typeof mealItemSourceType>> = {
  decode(value) {
    const raw = string.decode(value);
    return mealItemSourceType.values.find((known) => known === raw) ?? 'ingredient';
  },
  encode: (value) => value,
};

export const mealItem = model(
  {
    itemId: string,
    sourceType: storedSourceType,
    sourceId: string,
    displayName: string,
    /** In `unit`, as entered. */
    amount: double,
    unit: string,
    resolvedGrams: optional(double),
    resolvedMilliliters: optional(double),
    nutrients: nutrientMap,
    /** An AI judged its figures or its amount. Only the SwiftUI app writes it. */
    isEstimate: optional(boolean),
  },
  { naming: 'camel' },
);

/** `users/{uid}/meal_logs/{mealId}` */
export const mealLog = model({
  mealId: string,
  authorId: string,
  /** `yyyy-MM-dd` on the user's calendar. */
  dayKey: string,
  date,
  items: list(mealItem),
  notes: optional(string),
});

/** The id of the meal holding a day's totals imported from Apple Health, the same on every device. */
export const healthKitMealId = (dayKey: string) => `healthkit-nutrition-${dayKey}`;

export const food = model({
  ingredientId: string,
  authorId: optional(string),
  name: string,
  brandName: optional(string),
  description: optional(string),
  measurementMethod,
  nutrients: nutrientMap,
  barcode: optional(string),
  servingWeight: optional(double),
  portionSize: optional(double),
  portionName: optional(string),
  portionWeight: optional(double),
  weightPortionSize: optional(double),
  weightPortionName: optional(string),
  portionVolume: optional(double),
  volumePortionSize: optional(double),
  volumePortionName: optional(string),
  imageUrl: optional(string),
  /** The drawing picked for it in the SwiftUI app, kept as stored. */
  picture: optional(string),
  dateCreated: date,
  dateModified: date,
  clickCount: optional(int),
  bookmarkCount: optional(int),
  favouriteCount: optional(int),
});

/** `RecipeIngredientModel.maximumAmount` */
const maximumIngredientAmount = 1_000_000;
const ingredientAmount: Codec<number> = {
  decode(value) {
    const amount = double.decode(value);
    return Number.isFinite(amount) ? Math.min(Math.max(amount, 0), maximumIngredientAmount) : 0;
  },
  encode: (value) => value,
};

const recipeIngredient = model({ ingredient: food, amount: ingredientAmount, unit: ingredientAmountUnit });

export const recipeTemplate = model({
  recipeId: string,
  authorId: optional(string),
  name: string,
  description: optional(string),
  imageUrl: optional(string),
  /** The drawing picked for it in the SwiftUI app, kept as stored. */
  picture: optional(string),
  dateCreated: date,
  dateModified: date,
  ingredients: withDefault(list(recipeIngredient), []),
  clickCount: optional(int),
  bookmarkCount: optional(int),
  favouriteCount: optional(int),
  servingQuantity: withDefault(double, 1),
  totalWeight: optional(double),
  preparationSteps: withDefault(list(string), []),
  prepTimeMins: optional(double),
  cookTimeMins: optional(double),
  sourceUrl: optional(string),
});

export const dailyMacroTarget = model({ calories: double, proteinGrams: double, carbGrams: double, fatGrams: double }, { naming: 'camel' });

export const dietPlan = model(
  {
    planId: string,
    userId: optional(string),
    createdAt: date,
    tdeeEstimate: double,
    preferredDiet: string,
    calorieFloor: string,
    trainingType: string,
    calorieDistribution: string,
    proteinIntake: string,
    days: list(dailyMacroTarget),
    /** Written by the SwiftUI app: the weekdays picked for more, when `days` begins, and the targets before it. */
    highDays: optional(list(int)),
    startsOn: optional(string),
    earlier: optional(list(model({ startsOn: optional(string), days: list(dailyMacroTarget) }, { naming: 'camel' }))),
    /** Also the SwiftUI app's: days that are different and end by themselves, and numbers the person set. */
    spells: optional(
      list(model({ kind: string, startsOn: string, endsOn: string, days: list(dailyMacroTarget) }, { naming: 'camel' })),
    ),
    isOwn: optional(boolean),
  },
  { naming: 'camel' },
);

export const foodLogSettings = model({
  id: string,
  authorId: string,
  showOverages: boolean,
  showsFoodTimestamps: boolean,
  showHourlyMacroTotals: boolean,
  showCalendarWeekBanner: boolean,
  premove: boolean,
  timestampSide,
  showAddFoodsButton: boolean,
  startHour: int,
  endHour: int,
  hideFoodDetails: boolean,
  hideEmptyHours: boolean,
  showBrandedFoods: boolean,
  showOpenFoodFactsFoods: boolean,
  showFoodImageInTimeline: boolean,
  showCaloriesInTimeline: boolean,
  showMacrosInTimeline: boolean,
  showFoodImageInLogger: boolean,
  showCaloriesInLogger: boolean,
  showMacrosInLogger: boolean,
  showPortionInLogger: boolean,
  showCaloriesRing: boolean,
  showProteinRing: boolean,
  showFatRing: boolean,
  showCarbsRing: boolean,
  autoSetCurrentTime: boolean,
  favouriteMeasurements: list(string),
  favouriteFoodIds: list(string),
  favouriteRecipeIds: list(string),
  quickAddEnabled: boolean,
});

export const nutritionStrategySettings = model({
  id: string,
  authorId: string,
  /** 1 is Sunday, as in Swift's Calendar. */
  checkInWeekday: int,
  fastCheckIn: boolean,
  partialLoggingEnabled: boolean,
  weighInEnabled: boolean,
  fastingEnabled: boolean,
  loggingBreakEnabled: boolean,
  estimationMethod: expenditureEstimationMethod,
  calculationStartDate: optional(date),
  bmrEquation,
  calculationMode: expenditureCalculationMode,
  algorithmVersion: expenditureAlgorithmVersion,
  stepInformedUpdates: boolean,
  predictiveGoalAdjustments: boolean,
});

export const checkInRecord = model({
  id: string,
  authorId: string,
  lastCompletedWeekStart: optional(date),
  lastSkippedWeekStart: optional(date),
});

export const loggingBreak = model({ id: string, authorId: string, startDate: date, endDate: optional(date) });

export const nutritionDayAnnotation = model({
  dayKey: string,
  authorId: string,
  isPartiallyLogged: boolean,
  isFastingDay: boolean,
  dateModified: date,
});

export type MealItem = Value<typeof mealItem>;
export type MealLog = Value<typeof mealLog>;
export type Food = Value<typeof food>;
export type RecipeIngredient = Value<typeof recipeIngredient>;
export type RecipeTemplate = Value<typeof recipeTemplate>;
export type DailyMacroTarget = Value<typeof dailyMacroTarget>;
export type DietPlan = Value<typeof dietPlan>;
export type FoodLogSettings = Value<typeof foodLogSettings>;
export type NutritionStrategySettings = Value<typeof nutritionStrategySettings>;
export type NutritionDayAnnotation = Value<typeof nutritionDayAnnotation>;
