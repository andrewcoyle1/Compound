import type { Macros } from './dailyMacros.ts';
import { dailyKcalForWeeklyChange } from './energyDensity.ts';
import type { Gender } from './formulaExpenditure.ts';
import { clamp, roundHalfAway } from './numbers.ts';

// The arithmetic that turns a calorie target and the diet answers into a week of macro targets.
//
// Sources: the floors from Jensen 2014; protein from Morton 2018 and Helms 2014, on a reference weight
// in obesity (Weijs 2025, Dekker 2022), at least 1.2 g/kg from 65 (Bauer 2013); fat 20–35% of energy
// (IOM 2005) and at least 0.5 g/kg (Iraki 2019); keto's 30 g inside Feinman 2015's 20–50 g.

export type ProteinIntake = 'low' | 'moderate' | 'high' | 'veryHigh';
export type PreferredDiet = 'balanced' | 'lowFat' | 'lowCarb' | 'keto';
export type CalorieDistribution = 'even' | 'varied';

export const PROTEIN_GRAMS_PER_KG: Readonly<Record<ProteinIntake, number>> = { low: 1.6, moderate: 2, high: 2.2, veryHigh: 2.6 };

export const NUTRITION_TARGETS = {
  // The largest deficit a goal may set, as a share of expenditure. Compound's own.
  maximumDeficitShare: 0.25,
  // From this BMI up, protein is on a reference weight.
  referenceWeightBmi: 30,
  olderAdultMinimumGramsPerKg: 1.2,
  olderAdultAge: 65,
  // Fat is never below this many grams per kg of reference weight, nor this share of the day.
  fatFloorGramsPerKg: 0.5,
  fatFloorEnergyShare: 0.2,
  balancedFatShare: 0.3,
  lowFatShare: 0.2,
  ketoCarbGrams: 30,
  lowCarbEnergyShare: 0.2,
  // The share added to a high day, and the least any other day keeps. Compound's own.
  highDayBonus: 0.1,
  lowestDayShare: 0.85,
} as const;

/** The lowest daily target a plan writes: 1,200 kcal for women, 1,500 for men, 1,350 when not said. */
export function calorieFloor(gender: Gender | null | undefined): number {
  return gender === 'female' ? 1200 : gender === 'male' ? 1500 : 1350;
}

/** A goal's weekly change with its direction put back: negative to lose, positive to gain, 0 when the weights match. */
export function signedWeeklyChangeKg(goal: { startingWeightKg: number; targetWeightKg: number; weeklyChangeKg: number }): number {
  const magnitude = Math.abs(goal.weeklyChangeKg);
  if (goal.targetWeightKg < goal.startingWeightKg) return -magnitude;
  return goal.targetWeightKg > goal.startingWeightKg ? magnitude : 0;
}

/**
 * What to eat to move at the active goal's signed rate: expenditure plus the rate's daily share of
 * 7,700 kcal/kg, a deficit capped at a quarter of expenditure. Expenditure itself without a goal.
 */
export function goalTargetKcal(expenditureKcal: number, goalWeeklyChangeKg?: number | null): number {
  if (goalWeeklyChangeKg == null) return expenditureKcal;
  return expenditureKcal + Math.max(dailyKcalForWeeklyChange(goalWeeklyChangeKg), -NUTRITION_TARGETS.maximumDeficitShare * expenditureKcal);
}

type BodyWeights = { weightKg: number; heightCm?: number | null; goalWeightKg?: number | null };

/**
 * The weight protein and the fat floor are worked out on: total weight below a BMI of 30; from 30, the
 * weight at a BMI of 30 for the height, or the goal weight if higher, never more than they weigh.
 */
export function referenceWeightKg({ weightKg, heightCm, goalWeightKg }: BodyWeights): number {
  if (heightCm == null || !Number.isFinite(heightCm) || !(heightCm > 0)) return weightKg;
  const atThreshold = NUTRITION_TARGETS.referenceWeightBmi * (heightCm / 100) ** 2;
  if (!(weightKg > atThreshold)) return weightKg;
  const goal = goalWeightKg != null && Number.isFinite(goalWeightKg) ? goalWeightKg : 0;
  return Math.min(weightKg, Math.max(atThreshold, goal));
}

/** Grams of protein a day, at least 1.2 g/kg from 65. */
export function proteinGrams(intake: ProteinIntake, referenceKg: number, ageYears?: number | null): number {
  const perKg = PROTEIN_GRAMS_PER_KG[intake];
  const least = ageYears != null && ageYears >= NUTRITION_TARGETS.olderAdultAge ? NUTRITION_TARGETS.olderAdultMinimumGramsPerKg : 0;
  return Math.max(perKg, least) * referenceKg;
}

/** One day's grams, rounded: protein fixed; fat by the diet, raised to the fat floor; carbohydrate takes the rest. */
export function dailyMacros({ calories, proteinGrams: protein, diet, referenceKg }: {
  calories: number;
  proteinGrams: number;
  diet: PreferredDiet;
  referenceKg: number;
}): Macros {
  const c = NUTRITION_TARGETS;
  const remaining = Math.max(calories - protein * 4, 0);
  const byDiet = {
    balanced: calories * c.balancedFatShare,
    lowFat: calories * c.lowFatShare,
    lowCarb: remaining - calories * c.lowCarbEnergyShare,
    keto: remaining - Math.min(c.ketoCarbGrams * 4, remaining),
  }[diet];
  const floor = Math.max(c.fatFloorGramsPerKg * referenceKg * 9, c.fatFloorEnergyShare * calories);
  const fat = Math.min(Math.max(byDiet, floor, 0), remaining);
  return {
    calories: roundHalfAway(calories),
    proteinGrams: roundHalfAway(protein),
    carbGrams: roundHalfAway(Math.max(remaining - fat, 0) / 4),
    fatGrams: roundHalfAway(fat / 9),
  };
}

/** `count` weekday indices (Monday = 0) spread through the week: 3 gives Monday, Wednesday and Friday. */
export function highDayIndices(count: number): number[] {
  return Array.from({ length: Math.min(count, 7) }, (_, i) => Math.floor((i * 7) / count));
}

type CalorieWeek = {
  target: number;
  floor: number;
  distribution: CalorieDistribution;
  trainingDaysPerWeek: number;
  /** The weekdays picked to be high (Monday = 0), in place of ones spread through the week. */
  highDays?: readonly number[] | null;
};

/**
 * Seven daily calorie targets, Monday first, that total seven times `target`: even, or one high day per
 * training day with the rest lowered, none under 85% of the target nor the floor.
 */
export function dailyCalories({ target, floor, distribution, trainingDaysPerWeek, highDays: picked }: CalorieWeek): number[] {
  const pickedDays = picked == null ? null : new Set(picked.filter((day) => Number.isInteger(day) && day >= 0 && day < 7));
  const highDays = pickedDays?.size ?? Math.min(Math.max(trainingDaysPerWeek, 0), 7);
  if (distribution !== 'varied' || highDays === 0 || highDays === 7) return Array<number>(7).fill(Math.max(target, floor));
  const restDays = 7 - highDays;
  const bonus = Math.min(NUTRITION_TARGETS.highDayBonus, ((1 - NUTRITION_TARGETS.lowestDayShare) * restDays) / highDays);
  const high = target * (1 + bonus);
  const low = target * (1 - (bonus * highDays) / restDays);
  const highIndices = pickedDays ?? new Set(highDayIndices(highDays));
  return Array.from({ length: 7 }, (_, i) => Math.max(highIndices.has(i) ? high : low, floor));
}

export type DietPlanInput = {
  expenditureKcal: number;
  diet: PreferredDiet;
  distribution: CalorieDistribution;
  protein: ProteinIntake;
  /** Replaces the target worked out from the goal; the floor holds either way. */
  targetKcal?: number | null;
  /** The active goal's signed rate and target weight. */
  goalWeeklyChangeKg?: number | null;
  goalWeightKg?: number | null;
  gender?: Gender | null;
  /** Read as 70 kg when missing. */
  weightKg?: number | null;
  heightCm?: number | null;
  /** Whole years from the date of birth. */
  ageYears?: number | null;
  trainingDaysPerWeek?: number;
  highDays?: readonly number[] | null;
};

/** A week of macro targets, Monday first. */
export function dietPlanDays(input: DietPlanInput): Macros[] {
  const floor = calorieFloor(input.gender);
  const target = Math.max(input.targetKcal ?? goalTargetKcal(input.expenditureKcal, input.goalWeeklyChangeKg), floor);
  const referenceKg = referenceWeightKg({ ...input, weightKg: clamp(input.weightKg ?? 70, 30, 500, 70) });
  const grams = proteinGrams(input.protein, referenceKg, input.ageYears);
  return dailyCalories({ target, floor, distribution: input.distribution, trainingDaysPerWeek: input.trainingDaysPerWeek ?? 0, highDays: input.highDays }).map(
    (calories) => dailyMacros({ calories, proteinGrams: grams, diet: input.diet, referenceKg }),
  );
}
