import { clamp } from './numbers.ts';

/** Sex as stored. */
export type Gender = 'male' | 'female' | 'prefer_not_to_say';
/** The daily activity answer as stored. */
export type ActivityLevel = 'sedentary' | 'light' | 'moderate' | 'active' | 'very_active';
/** The resting-rate equation as stored. "katchMcArdle" runs Cunningham 1980, which replaced it. */
export type BmrEquation = 'mifflinStJeor' | 'harrisBenedict' | 'katchMcArdle';

/** One PAL per activity answer, inside the FAO/WHO/UNU 2004 bands, with no term for training frequency. */
export const ACTIVITY_PAL: Readonly<Record<ActivityLevel, number>> = { sedentary: 1.4, light: 1.55, moderate: 1.7, active: 1.85, very_active: 2.0 };
/** Mifflin-St Jeor's sex term, the midpoint when not said. */
const MIFFLIN_SEX: Readonly<Record<Gender, number>> = { male: 5, female: -161, prefer_not_to_say: -78 };
/** No estimate below this: Compound's own safeguard. */
export const MINIMUM_TOTAL_KCAL = 1000;

export type ExpenditureProfile = {
  gender?: string | null;
  weightKg?: number | null;
  heightCm?: number | null;
  /** Whole years from the date of birth; the app never passes under 14. */
  ageYears?: number | null;
  activity?: string | null;
};

const usableBodyFat = (percentage: number | null | undefined): percentage is number =>
  percentage != null && percentage > 0 && percentage < 100;

type Equation = { equation?: string; bodyFatPercentage?: number | null };

/**
 * Resting rate. A missing or unknown answer reads as 70 kg, 175 cm, 30 years and the midpoint of the
 * sexes. Cunningham without a usable body fat percentage runs Mifflin-St Jeor.
 */
export function restingKcal(
  { gender, weightKg, heightCm, ageYears }: Omit<ExpenditureProfile, 'activity'>,
  { equation = 'mifflinStJeor', bodyFatPercentage = null }: Equation = {},
): number {
  const sex: Gender = gender === 'male' || gender === 'female' ? gender : 'prefer_not_to_say';
  const weight = clamp(weightKg ?? 70, 30, 500, 70);
  const height = clamp(heightCm ?? 175, 120, 260, 175);
  const age = ageYears ?? 30;

  if (equation === 'harrisBenedict') {
    const male = 88.362 + 13.397 * weight + 4.799 * height - 5.677 * age;
    const female = 447.593 + 9.247 * weight + 3.098 * height - 4.33 * age;
    return sex === 'male' ? male : sex === 'female' ? female : (male + female) / 2;
  }
  if (equation === 'katchMcArdle' && usableBodyFat(bodyFatPercentage)) return 500 + 22 * (weight * (1 - bodyFatPercentage / 100));
  return 10 * weight + 6.25 * height - 5 * age + MIFFLIN_SEX[sex];
}

/**
 * Formula expenditure, the prior the adaptive engine starts from: resting rate × PAL, never below
 * `MINIMUM_TOTAL_KCAL`. A missing or unknown activity answer reads as moderate.
 */
export function estimateTDEE(profile: ExpenditureProfile, equation?: Equation): number {
  const { activity } = profile;
  const pal = Object.hasOwn(ACTIVITY_PAL, activity ?? '') ? ACTIVITY_PAL[activity as ActivityLevel] : ACTIVITY_PAL.moderate;
  return Math.max(MINIMUM_TOTAL_KCAL, restingKcal(profile, equation) * pal);
}

/** The strategy settings that choose an equation, as Firestore stores them. */
export type EstimationSettings = { bmr_equation?: string | null; estimation_method?: string | null };

/** The equation an estimate runs: Cunningham when body-fat aware with a usable percentage, else the one chosen. */
export function resolvedBMREquation(settings: EstimationSettings | null | undefined, bodyFatPercentage?: number | null): string {
  const equation = settings?.bmr_equation ?? 'mifflinStJeor';
  return settings?.estimation_method === 'bodyFatAware' && usableBodyFat(bodyFatPercentage) ? 'katchMcArdle' : equation;
}
