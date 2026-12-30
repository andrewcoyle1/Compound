import { isoWeekday } from './dayKey.ts';

/** A day's calories (kcal) and macros (grams), whether a target or what was eaten. */
export type Macros = { calories: number; proteinGrams: number; carbGrams: number; fatGrams: number };

export const ZERO_MACROS: Macros = { calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0 };

/** The sum of a meal's items, or a day's meals. */
export function sumMacros(items: readonly Macros[]): Macros {
  return items.reduce(
    (a, b) => ({
      calories: a.calories + b.calories,
      proteinGrams: a.proteinGrams + b.proteinGrams,
      carbGrams: a.carbGrams + b.carbGrams,
      fatGrams: a.fatGrams + b.fatGrams,
    }),
    ZERO_MACROS,
  );
}

/** What is left of `target`, never below zero unless the user asked to see overages. */
export function macroRemaining({ total, target, showOverages }: { total: number; target: number; showOverages: boolean }): number {
  const left = target - total;
  return showOverages ? left : Math.max(left, 0);
}

/** `value` as a share of `target` for a progress bar, held to 0–1; 0 for a macro the plan does not set. */
export const macroProgress = (value: number, target: number): number => (target > 0 ? Math.min(Math.max(value / target, 0), 1) : 0);

/** `total` as a share of `target`, so 1.2 is 20% over; 0 without a target. */
export const macroShare = (total: number, target: number | null | undefined): number => (target != null && target > 0 ? total / target : 0);

/** The plan's target for `dayKey`: a plan holds seven days, Monday first. */
export const planDayTarget = (days: readonly Macros[], dayKey: string): Macros | undefined => days[isoWeekday(dayKey) - 1];
