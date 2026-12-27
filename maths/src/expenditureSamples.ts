import { addDays } from './dayKey.ts';

/** One calendar day as the engine reads it. */
export type DailySample = {
  day: string;
  intakeKcal?: number | null;
  weightKg?: number | null;
  steps?: number | null;
  isExcluded?: boolean;
  isFastingDay?: boolean;
};

/** `startDay` is the first whole day inside the break and `endDay` the last, or none while it is open. */
export type LoggingBreak = { startDay: string; endDay?: string | null };

export type ExpenditureLogs = {
  meals?: readonly { dayKey: string; calories?: number | null }[];
  /** `at` orders two weigh-ins on one day; a tie keeps the one listed first. */
  measurements?: readonly { day: string; weightKg?: number | null; deleted?: boolean; at?: number | null }[];
  steps?: readonly { day: string; number: number; deleted?: boolean }[];
  annotations?: readonly { dayKey: string; isPartiallyLogged?: boolean; isFastingDay?: boolean }[];
  loggingBreak?: LoggingBreak | null;
  today: string;
};

/**
 * One sample per day from the first day with any data to yesterday; today is never a sample. A day
 * with meals is logged even at zero calories, and a fasting day with none reads as zero. The first
 * weigh-in of a day is its reading, and the larger of two step records wins. A partly logged day, or
 * one inside the break, is excluded.
 */
export function expenditureSamples({
  meals = [], measurements = [], steps = [], annotations = [], loggingBreak = null, today,
}: ExpenditureLogs): Required<DailySample>[] {
  const intake = new Map<string, number>();
  for (const meal of meals) intake.set(meal.dayKey, (intake.get(meal.dayKey) ?? 0) + (meal.calories ?? 0));

  const weights = new Map<string, { at: number; weightKg: number }>();
  for (const { day, weightKg, deleted, at } of measurements) {
    if (deleted || weightKg == null || !Number.isFinite(weightKg) || !(weightKg > 0)) continue;
    const current = weights.get(day);
    if (!current || (at ?? 0) < current.at) weights.set(day, { at: at ?? 0, weightKg });
  }

  const stepCounts = new Map<string, number>();
  for (const { day, number, deleted } of steps) {
    if (!deleted) stepCounts.set(day, Math.max(stepCounts.get(day) ?? 0, number));
  }
  const annotationByDay = new Map(annotations.map((annotation) => [annotation.dayKey, annotation]));

  const first = [...intake.keys(), ...weights.keys(), ...stepCounts.keys()].filter((day) => day < today).sort()[0];
  if (first === undefined) return [];

  const inBreak = (day: string) =>
    loggingBreak != null && day >= loggingBreak.startDay && (loggingBreak.endDay == null || day <= loggingBreak.endDay);
  const result: Required<DailySample>[] = [];
  for (let day = first; day < today; day = addDays(day, 1)) {
    const annotation = annotationByDay.get(day);
    const isFastingDay = annotation?.isFastingDay ?? false;
    result.push({
      day,
      intakeKcal: intake.get(day) ?? (isFastingDay ? 0 : null),
      weightKg: weights.get(day)?.weightKg ?? null,
      steps: stepCounts.get(day) ?? null,
      isExcluded: (annotation?.isPartiallyLogged ?? false) || inBreak(day),
      isFastingDay,
    });
  }
  return result;
}
