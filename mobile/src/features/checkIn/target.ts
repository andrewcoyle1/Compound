/** Whether the calorie target should move, and the plan made when the user agrees (`expenditure_snapshot.dart`, `diet_plan_builder.dart`). */
import {
  type CalorieDistribution, type PreferredDiet, type ProteinIntake, dietPlanDays, evaluateTarget, proposeTarget, signedWeeklyChangeKg, type TargetProposal,
} from '@maths';

import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { dayKeyOf } from '@/day';
import { type ExpenditureLogs, ageOn, expenditureOf } from '@/features/progress/expenditure';
import { type DietPlan, dietPlan } from '@/models/nutrition';
import type { Mesocycle } from '@/models/training';
import type { User, WeightGoal } from '@/models/user';

type TargetLogs = ExpenditureLogs & { dietPlan?: DietPlan; goal?: WeightGoal };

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

const known = <T extends string>(choices: readonly T[], stored: string, otherwise: T): T => choices.find((choice) => choice === stored) ?? otherwise;
const diets: readonly PreferredDiet[] = ['balanced', 'lowFat', 'lowCarb', 'keto'];
const distributions: readonly CalorieDistribution[] = ['even', 'varied'];
const proteins: readonly ProteinIntake[] = ['low', 'moderate', 'high', 'veryHigh'];

/** As the older apps name training without a mesocycle. */
const trainingFocus = { never: 'none', '1-2': 'light', '3-4': 'moderate', '5-6': 'frequent', daily: 'daily' } as const satisfies Record<NonNullable<User['submittedExerciseFrequency']>, string>;

type Accepted = { plan: DietPlan; profile: User; proposal: TargetProposal; goal?: WeightGoal; mesocycle?: Mesocycle };

/**
 * `plan` at the suggested target, with the same diet, protein and spread of calories. The goal's
 * weight is still what protein is worked out on at a high BMI, which Flutter forgets here.
 */
export function acceptedPlan({ plan, profile, proposal, goal, mesocycle }: Accepted, now: Date): DietPlan {
  const uid = profile.userId;
  return {
    ...plan,
    planId: uid,
    userId: uid,
    createdAt: now,
    tdeeEstimate: Math.round(proposal.expenditureKcal),
    trainingType: mesocycle?.name ?? trainingFocus[profile.submittedExerciseFrequency ?? '3-4'],
    days: dietPlanDays({
      expenditureKcal: proposal.expenditureKcal,
      targetKcal: proposal.proposedTargetKcal,
      diet: known(diets, plan.preferredDiet, 'balanced'),
      distribution: known(distributions, plan.calorieDistribution, 'even'),
      protein: known(proteins, plan.proteinIntake, 'moderate'),
      goalWeightKg: goal?.status === 'active' ? goal.targetWeightKg : undefined,
      gender: profile.submittedGender,
      weightKg: profile.submittedWeightKilograms,
      heightCm: profile.submittedHeightCentimeters,
      ageYears: profile.submittedDateOfBirth && Math.max(14, ageOn(profile.submittedDateOfBirth, now)),
      trainingDaysPerWeek: mesocycle?.workoutTemplates.filter(({ exercises }) => exercises.length > 0).length ?? 0,
    }),
  };
}

export const planSaved = (uid: string, plan: DietPlan): Change => ({ path: paths.dietPlan(uid), stored: dietPlan.encode(plan) });
