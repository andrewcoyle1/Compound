/** A week of targets, from the user's answers about their diet and what they spend (`diet_plan_builder.dart`). */
import {
  type CalorieDistribution, type PreferredDiet, type ProteinIntake, dietPlanDays, restingKcal, signedWeeklyChangeKg,
} from '@maths';

import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { ageOn } from '@/features/progress/expenditure';
import { type DietPlan, dietPlan } from '@/models/nutrition';
import type { Mesocycle } from '@/models/training';
import type { User, WeightGoal } from '@/models/user';

export type DietChoices = { diet: PreferredDiet; distribution: CalorieDistribution; protein: ProteinIntake };

export const diets: readonly PreferredDiet[] = ['balanced', 'lowFat', 'lowCarb', 'keto'];
export const distributions: readonly CalorieDistribution[] = ['even', 'varied'];
export const proteins: readonly ProteinIntake[] = ['low', 'moderate', 'high', 'veryHigh'];

const known = <T extends string>(choices: readonly T[], stored: string, otherwise: T): T => choices.find((choice) => choice === stored) ?? otherwise;

/** The answers a plan was made from. */
export const choicesOf = (plan: DietPlan): DietChoices => ({
  diet: known(diets, plan.preferredDiet, 'balanced'),
  distribution: known(distributions, plan.calorieDistribution, 'even'),
  protein: known(proteins, plan.proteinIntake, 'moderate'),
});

/** The days of its week a mesocycle trains on. */
export const trainingDaysOf = (mesocycle?: Mesocycle): number => mesocycle?.workoutTemplates.filter(({ exercises }) => exercises.length > 0).length ?? 0;

/** Varying the calories by day is only worth it from four training days a week. */
export const recommendedChoices = (mesocycle?: Mesocycle): DietChoices => ({
  diet: 'balanced',
  distribution: trainingDaysOf(mesocycle) > 3 ? 'varied' : 'even',
  protein: 'moderate',
});

/** As the older apps name training without a mesocycle. */
const trainingFocus = { never: 'none', '1-2': 'light', '3-4': 'moderate', '5-6': 'frequent', daily: 'daily' } as const satisfies Record<NonNullable<User['submittedExerciseFrequency']>, string>;

const bodyOf = (profile: User, now: Date) => ({
  gender: profile.submittedGender,
  weightKg: profile.submittedWeightKilograms,
  heightCm: profile.submittedHeightCentimeters,
  ageYears: profile.submittedDateOfBirth && Math.max(14, ageOn(profile.submittedDateOfBirth, now)),
});

export type PlanInput = {
  profile: User;
  choices: DietChoices;
  expenditureKcal: number;
  /** Counted only while it is active. */
  goal?: WeightGoal;
  mesocycle?: Mesocycle;
  /** Instead of what the goal asks for. */
  targetKcal?: number;
};

/** The plan the answers make. At a high BMI protein is worked out on the goal's weight, also after a suggested target, where Flutter forgets it. */
export function buildPlan({ profile, choices, expenditureKcal, goal, mesocycle, targetKcal }: PlanInput, now: Date): DietPlan {
  const uid = profile.userId;
  const active = goal?.status === 'active' ? goal : undefined;
  return {
    // The plan is read from the user's own id, and the rules refuse any other.
    planId: uid,
    userId: uid,
    createdAt: now,
    tdeeEstimate: Math.round(expenditureKcal),
    preferredDiet: choices.diet,
    calorieFloor: 'standard',
    trainingType: mesocycle?.name ?? trainingFocus[profile.submittedExerciseFrequency ?? '3-4'],
    calorieDistribution: choices.distribution,
    proteinIntake: choices.protein,
    days: dietPlanDays({
      ...bodyOf(profile, now),
      ...choices,
      expenditureKcal,
      targetKcal,
      goalWeeklyChangeKg: active && signedWeeklyChangeKg(active),
      goalWeightKg: active?.targetWeightKg,
      trainingDaysPerWeek: trainingDaysOf(mesocycle),
    }),
  };
}

type Known = {
  latest?: { kcal: number; isProvisional: boolean };
  /** The formula's estimate. */
  priorKcal: number;
  plan?: DietPlan;
  /** The user keeps their expenditure where it is. */
  isFixed: boolean;
};

/** What a new plan is built on: what the logs say, once they say something, else what the last plan was built on, else the formula. */
export function planExpenditure({ latest, priorKcal, plan, isFixed }: Known): number {
  if (latest && !latest.isProvisional && !isFixed) return latest.kcal;
  return plan?.tdeeEstimate ?? priorKcal;
}

/** The resting rate, when a day of the plan is below it. */
export function restingAbove(plan: DietPlan, profile: User, now: Date): number | undefined {
  const resting = restingKcal(bodyOf(profile, now));
  return plan.days.some(({ calories }) => calories < resting) ? resting : undefined;
}

export const planSaved = (uid: string, plan: DietPlan): Change => ({ path: paths.dietPlan(uid), stored: dietPlan.encode(plan) });
