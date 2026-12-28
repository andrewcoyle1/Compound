/** How far a weight goal has come. */
import type { WeightGoal } from '@/models/user';

export const objectiveName = { loseWeight: 'objectiveLoseWeight', maintain: 'objectiveMaintain', gainWeight: 'objectiveGainWeight' } as const;

/** The share of the way from the start to the target, 0 when the weight has moved the wrong way. */
export function goalFraction({ startingWeightKg: start, targetWeightKg: target }: Pick<WeightGoal, 'startingWeightKg' | 'targetWeightKg'>, currentKg: number): number {
  if (target === start) return 0;
  return Math.min(Math.max((currentKg - start) / (target - start), 0), 1);
}
