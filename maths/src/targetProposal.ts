import { daysBetween } from './dayKey.ts';
import { ENERGY_DENSITY, dailyKcalForWeeklyChange } from './energyDensity.ts';
import type { ExpenditureEstimate } from './expenditureEngine.ts';
import type { Gender } from './formulaExpenditure.ts';
import { clamp, mean, roundHalfAway } from './numbers.ts';
import { calorieFloor } from './nutritionTargets.ts';

// Whether the calorie target should move: feedforward with a deadband, at most weekly. The target is the
// estimate plus the goal rate's daily share of the energy in a kilogram, floored by sex, and moves only
// when that differs from the current target by more than the estimate's uncertainty. Before lowering a
// target the user is eating well above, it says so instead. The user confirms every move.
// docs/specs/adaptive-expenditure.md §4.

/** Compound's own choices, tuned by replay. */
export const TARGET_PROPOSAL = {
  // The deadband is the larger of this and the estimate's SD.
  minimumMeaningfulDeltaKcal: 50,
  // The most one proposal moves the target.
  maximumStepKcal: 150,
  // A proposal waits until the plan is this many days old.
  minimumDaysBetweenChanges: 7,
  // Mean intake more than 10% over the target counts as eating above it.
  adherenceMargin: 0.1,
} as const;

export type TargetProposal = {
  kind: 'proposal';
  expenditureKcal: number;
  /** Mean of the current plan's days. */
  currentTargetKcal: number;
  proposedTargetKcal: number;
  weeklyTrendChangeKg: number | null;
  goalWeeklyChangeKg: number | null;
};

/** The user eats well above the target and the scale shows it, so the message is about the logging, not a lower number. */
export type AdherenceNote = {
  kind: 'adherence';
  targetKcal: number;
  /** Mean of the last week's complete logged days. */
  recentIntakeKcal: number;
  weeklyTrendChangeKg: number;
  goalWeeklyChangeKg: number | null;
};

export type TargetInput = {
  estimate: Pick<ExpenditureEstimate, 'day' | 'kcal' | 'source' | 'isProvisional' | 'sdKcal' | 'recentIntakeKcal' | 'weeklyTrendChangeKg'>;
  plan: { dayCalories: readonly number[]; createdDay: string } | null | undefined;
  /** The active goal's signed rate. */
  goalWeeklyChangeKg?: number | null;
  calculationMode?: 'dynamic' | 'fixed';
  kcalPerKg?: number;
  gender?: Gender | null;
};

/** The whole decision; `null` to stay quiet. */
export function evaluateTarget({
  estimate, plan, goalWeeklyChangeKg = null, calculationMode = 'dynamic', kcalPerKg = ENERGY_DENSITY.conventionalKcalPerKg, gender,
}: TargetInput): TargetProposal | AdherenceNote | null {
  if (!plan || plan.dayCalories.length === 0 || estimate.isProvisional || estimate.source !== 'adaptive' || calculationMode === 'fixed') {
    return null;
  }
  const current = mean(plan.dayCalories);
  const goalRate = goalWeeklyChangeKg ?? 0;
  const delta = Math.max(estimate.kcal + dailyKcalForWeeklyChange(goalRate, kcalPerKg), calorieFloor(gender)) - current;
  if (!(Math.abs(delta) > Math.max(estimate.sdKcal ?? 0, TARGET_PROPOSAL.minimumMeaningfulDeltaKcal))) return null;

  const { recentIntakeKcal, weeklyTrendChangeKg } = estimate;
  if (
    delta < 0 &&
    recentIntakeKcal != null &&
    recentIntakeKcal > current * (1 + TARGET_PROPOSAL.adherenceMargin) &&
    weeklyTrendChangeKg != null &&
    weeklyTrendChangeKg > goalRate
  ) {
    return { kind: 'adherence', targetKcal: current, recentIntakeKcal, weeklyTrendChangeKg, goalWeeklyChangeKg };
  }
  if (daysBetween(plan.createdDay, estimate.day) < TARGET_PROPOSAL.minimumDaysBetweenChanges) return null;

  const step = clamp(delta, -TARGET_PROPOSAL.maximumStepKcal, TARGET_PROPOSAL.maximumStepKcal, 0);
  return {
    kind: 'proposal',
    expenditureKcal: estimate.kcal,
    currentTargetKcal: current,
    proposedTargetKcal: roundHalfAway(current + step),
    weeklyTrendChangeKg,
    goalWeeklyChangeKg,
  };
}

/** The proposal to show, if any: `evaluateTarget`'s, unless it is within 50 kcal of the figure last dismissed. */
export function proposeTarget({ dismissedKcal, ...input }: TargetInput & { dismissedKcal?: number | null }): TargetProposal | null {
  const outcome = evaluateTarget(input);
  if (outcome?.kind !== 'proposal') return null;
  const isDismissed =
    dismissedKcal != null && Math.abs(outcome.proposedTargetKcal - dismissedKcal) < TARGET_PROPOSAL.minimumMeaningfulDeltaKcal;
  return isDismissed ? null : outcome;
}
