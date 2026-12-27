/** Whether the calorie target should move, and the plan made when the user agrees (`expenditure_snapshot.dart`). */
import { type TargetProposal, evaluateTarget, proposeTarget, signedWeeklyChangeKg } from '@maths';

import { dayKeyOf } from '@/day';
import { type PlanInput, buildPlan, choicesOf } from '@/features/nutrition/dietPlan';
import { type ExpenditureLogs, expenditureOf } from '@/features/progress/expenditure';
import type { DietPlan } from '@/models/nutrition';
import type { WeightGoal } from '@/models/user';

export type TargetLogs = ExpenditureLogs & { dietPlan?: DietPlan; goal?: WeightGoal };

/** Today's estimate, and a suggested target or a note on why it stays. During a break there is neither. */
export function targetOf(logs: TargetLogs, now: Date, dismissedKcal?: number) {
  const { latest, kcalPerKg, isPaused } = expenditureOf(logs, now);
  const { dietPlan: plan, goal, profile, strategy } = logs;
  if (!latest || isPaused) return { latest, isPaused, proposal: undefined, adherence: undefined };
  const input = {
    estimate: latest,
    plan: plan && { dayCalories: plan.days.map(({ calories }) => calories), createdDay: dayKeyOf(plan.createdAt) },
    goalWeeklyChangeKg: goal?.status === 'active' ? signedWeeklyChangeKg(goal) : null,
    calculationMode: strategy?.calculationMode,
    kcalPerKg,
    gender: profile.submittedGender,
  };
  const outcome = evaluateTarget(input);
  return {
    latest,
    isPaused,
    proposal: proposeTarget({ ...input, dismissedKcal }) ?? undefined,
    adherence: outcome?.kind === 'adherence' ? outcome : undefined,
  };
}

type Accepted = Omit<PlanInput, 'choices' | 'expenditureKcal' | 'targetKcal'> & { plan: DietPlan; proposal: TargetProposal };

/** `plan` at the suggested target, with the same diet, protein and spread of calories. */
export const acceptedPlan = ({ plan, proposal, ...input }: Accepted, now: Date): DietPlan => ({
  ...plan,
  ...buildPlan({ ...input, choices: choicesOf(plan), expenditureKcal: proposal.expenditureKcal, targetKcal: proposal.proposedTargetKcal }, now),
});
