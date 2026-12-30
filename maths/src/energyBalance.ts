import { EXPENDITURE, type ExpenditureEstimate } from './expenditureEngine.ts';
import { mean, roundHalfAway } from './numbers.ts';

/** The two-sided 80% normal quantile: an 80% interval is the estimate ± 1.28 SD. */
export const EIGHTY_PERCENT_Z = 1.28;

type Certainty = Pick<ExpenditureEstimate, 'kcal' | 'source' | 'sdKcal'>;

/** The estimate's 80% interval, rounded, once it is adaptive. */
export function likelyRange({ kcal, source, sdKcal }: Certainty): { low: number; high: number } | null {
  if (source !== 'adaptive' || sdKcal == null || !Number.isFinite(sdKcal) || !Number.isFinite(kcal)) return null;
  const half = EIGHTY_PERCENT_Z * sdKcal;
  return { low: roundHalfAway(kcal - half), high: roundHalfAway(kcal + half) };
}

/** How sure the estimate is, for a badge: high below 120 kcal SD, medium to 250. Compound's own cut-offs. */
export function expenditureConfidence({ source, sdKcal }: Certainty): 'calibrating' | 'low' | 'medium' | 'high' {
  if (source !== 'adaptive' || sdKcal == null) return 'calibrating';
  if (sdKcal < 120) return 'high';
  return sdKcal <= 250 ? 'medium' : 'low';
}

/**
 * Each day's expenditure: that day's estimate where `history` (in day order) has one, the last one
 * after it stops, and the formula before it starts.
 */
export function expenditureOn(history: readonly Pick<ExpenditureEstimate, 'day' | 'kcal'>[], formulaKcal: number): (day: string) => number {
  const byDay = new Map(history.map(({ day, kcal }) => [day, kcal]));
  const last = history.at(-1);
  return (day) => byDay.get(day) ?? (last && day > last.day ? last.kcal : formulaKcal);
}

/**
 * The mean intake and the mean comparison (an expenditure or a target) over the days something was
 * logged: an unlogged day is not a day of eating nothing. `null` with nothing to compare.
 */
export function comparedAverages(days: readonly { intake: number; comparison?: number | null }[]): { intake: number; comparison: number } | null {
  const logged = days.filter((day) => day.intake > 0);
  const compared = logged.flatMap((day) => day.comparison ?? []);
  if (compared.length === 0) return null;
  return { intake: mean(logged.map((day) => day.intake)), comparison: mean(compared) };
}

/** The mean of the days with any calories, and how many there were. */
export function loggedAverage(dailyCalories: readonly number[]): { meanKcal: number; days: number } | null {
  const logged = dailyCalories.filter((kcal) => kcal > 0);
  return logged.length === 0 ? null : { meanKcal: mean(logged), days: logged.length };
}

export interface BalanceDay {
  day: string;
  intake: number;
  burned: number;
  /** The user said it was a fast, with whatever was logged. */
  isFast?: boolean;
  /** The user said it isn't all there, or it is in a break from logging. */
  isLeftOut?: boolean;
}

/**
 * Whether a day says what was eaten: today never does, since it isn't over, nor one logged under half of what was burned.
 */
export function isFullDay({ day, intake, burned, isFast, isLeftOut }: BalanceDay, today: string): boolean {
  if (day >= today || isLeftOut) return false;
  return isFast === true || (intake > 0 && intake >= burned * EXPENDITURE.partialDayFraction);
}

/** A day's intake and expenditure on average over the full days, or `null` with none. Over is a positive gap. */
export function averageBalance(days: readonly BalanceDay[], today: string): { eaten: number; burned: number; gap: number; days: number } | null {
  const full = days.filter((day) => isFullDay(day, today));
  if (full.length === 0) return null;
  const eaten = mean(full.map((day) => day.intake));
  const burned = mean(full.map((day) => day.burned));
  return { eaten, burned, gap: eaten - burned, days: full.length };
}
