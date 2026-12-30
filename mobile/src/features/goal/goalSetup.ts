/** Setting a weight goal (`goal_rules.dart`, `goal_setup_cubit.dart`): the targets and rates offered, what they mean, and what is saved. */
import { NUTRITION_TARGETS, calorieFloor, dailyKcalForWeeklyChange, goalTargetKcal } from '@maths';

import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { type Span, type Unit, weightSpan, wholes } from '@/features/body/logBody';
import { type User, type WeightGoal, user, weightGoal } from '@/models/user';

export type Objective = WeightGoal['objective'];
/** Toward a different weight, so with a target and a rate. */
export type Direction = Exclude<Objective, 'maintain'>;

export type Body = { weightKg: number; heightCm?: number };

const lowestHealthyBmi = 18.5;
const leanBmi = 25;

/** In kilograms a week. */
export const rateStep = 0.05;
const maximumRate = 1.5;

/** Rates, in percent of body weight a week. The sources are in the "weight-change-rate" method. */
const percents = {
  loseWeight: { minimum: 0.25, conservative: 0.5 },
  gainWeight: { minimum: 0.1, conservative: 0.25 },
  maximum: 1,
} as const;

/** The change in daily expenditure for each kilogram. The source is in the "goal-timeline" method. */
const expenditureKcalPerKg = 24;

const bmi = ({ weightKg, heightCm }: Body) => (heightCm && heightCm > 0 ? weightKg / (heightCm / 100) ** 2 : undefined);

/** The weight that is a BMI of 18.5. Unknown without a height. */
const lowestHealthyKg = ({ heightCm }: Body) => (heightCm && heightCm > 0 ? lowestHealthyBmi * (heightCm / 100) ** 2 : undefined);

/** Whole numbers in `unit` to aim for, on the objective's side of today's weight, and never into underweight. None for someone who is there already. */
export function targetsOffered(direction: Direction, body: Body, unit: Unit, span: Span = weightSpan): number[] {
  const current = body.weightKg * unit.perMetric;
  if (direction === 'gainWeight') return wholes(span, unit).filter((whole) => whole > current);
  const lowest = (lowestHealthyKg(body) ?? 0) * unit.perMetric;
  return wholes(span, unit).filter((whole) => whole < current && whole >= lowest);
}

/** The target offered that is nearest to `kilograms`. */
export const nearestTarget = (targets: readonly number[], kilograms: number, { perMetric }: Unit): number | undefined =>
  targets.length === 0 ? undefined : targets.reduce((best, whole) => (Math.abs(whole - kilograms * perMetric) < Math.abs(best - kilograms * perMetric) ? whole : best));

const onStep = (steps: number) => Math.round(steps * rateStep * 100) / 100;

/** The rates offered to `body`, in kilograms a week, and what is said about one. */
export function ratesFor(direction: Direction, body: Body) {
  const kilograms = (percent: number) => (body.weightKg * percent) / 100;
  // The nudges keep a figure that is on a step already from falling to the next one.
  const minimum = Math.max(Math.ceil(kilograms(percents[direction].minimum) / rateStep - 1e-9), 1);
  const maximum = Math.max(Math.floor(Math.min(kilograms(percents.maximum), maximumRate) / rateStep + 1e-9), minimum + 1);
  const snapped = (rateKg: number) => onStep(Math.min(Math.max(Math.round(rateKg / rateStep), minimum), maximum));
  const isLean = (bmi(body) ?? 0) < leanBmi;
  const standard = direction === 'gainWeight' ? 0.25 : isLean ? 0.5 : 0.75;
  const aggressive = direction === 'gainWeight' ? 0.5 : isLean ? 0.75 : percents.maximum;
  const percentOf = (rateKg: number) => (rateKg / body.weightKg) * 100;
  return {
    minimum: onStep(minimum),
    maximum: onStep(maximum),
    initial: snapped(kilograms(standard)),
    snapped,
    percentOf,
    paceOf(rateKg: number): 'conservative' | 'standard' | 'aggressive' {
      const percent = percentOf(rateKg);
      if (percent > aggressive + 1e-6) return 'aggressive';
      return percent < percents[direction].conservative - 1e-6 ? 'conservative' : 'standard';
    },
  };
}

export type Aim = { objective: Objective; targetKg: number; rateKg: number };

/** The rate with its direction: below zero to lose. */
const signedRate = ({ objective, rateKg }: Aim) => (objective === 'maintain' ? 0 : objective === 'loseWeight' ? -rateKg : rateKg);

/** The daily calories an aim starts from. A deficit stops at a quarter of what is burned, and `isCapped` says it did. */
export function startingTarget(aim: Aim, expenditureKcal: number, gender: User['submittedGender']) {
  const rate = signedRate(aim);
  return {
    kcal: Math.max(goalTargetKcal(expenditureKcal, rate), calorieFloor(gender)),
    isCapped: -dailyKcalForWeeklyChange(rate) > NUTRITION_TARGETS.maximumDeficitShare * expenditureKcal,
  };
}

/** Whole weeks to the target, and how far the daily calories will have moved by then, to the nearest ten. */
export function timelineOf({ targetKg, rateKg }: Aim, currentKg: number) {
  const distance = Math.abs(targetKg - currentKg);
  return {
    weeks: rateKg > 0 ? Math.ceil(distance / rateKg - 1e-9) : 0,
    stepKcal: Math.round((distance * expenditureKcalPerKg) / 10) * 10,
  };
}

/** Whole months, once there are at least two: Flutter rounds up, so that one week reads as a month. */
export const monthsIn = (weeks: number): number | undefined => (weeks < 9 ? undefined : Math.round((weeks * 7) / (365.25 / 12)));

type Setting = { id: string; uid: string; now: Date; currentKg: number; aim: Aim; previous?: WeightGoal; isEditing: boolean };

/**
 * The goal as it will stand. Editing keeps where it began, unless the new target is on the other side
 * of that: the goal's direction is read from its two weights, so Flutter's edit would turn a goal to
 * gain into a deficit. Then, as without editing, a new goal begins today.
 */
export function goalSet({ id, uid, now, currentKg, aim: { objective, targetKg, rateKg }, previous, isEditing }: Setting): WeightGoal {
  const aim = { objective, targetWeightKg: targetKg, weeklyChangeKg: rateKg };
  if (isEditing && previous?.status === 'active') {
    const change = targetKg - previous.startingWeightKg;
    if (objective === 'maintain' || (objective === 'loseWeight' ? change < 0 : change > 0)) return { ...previous, ...aim };
  }
  return { goalId: id, userId: uid, ...aim, startingWeightKg: currentKg, createdAt: now, status: 'active' };
}

/** Saves `goal`: over `previous` when it is that goal edited, else beside it, with `previous` marked as given up. */
export function goalChanges(uid: string, goal: WeightGoal, previous?: WeightGoal): Change[] {
  const stored = weightGoal.encode(goal);
  const { keys } = weightGoal;
  const only = (...fields: (keyof WeightGoal)[]) => Object.fromEntries(fields.map((field) => [keys[field], stored[keys[field]]]));
  // Updates, because merging would leave the old objective beside the new one, which no app can read.
  if (goal.goalId === previous?.goalId) return [{ path: paths.goal(uid, goal.goalId), stored: only('objective', 'targetWeightKg', 'weeklyChangeKg'), isUpdate: true }];
  return [
    { path: paths.goal(uid, goal.goalId), stored },
    ...(previous?.status === 'active' ? [{ path: paths.goal(uid, previous.goalId), stored: { [keys.status]: 'abandoned' }, isUpdate: true }] : []),
    { path: `users/${uid}`, stored: { [user.keys.submittedCurrentGoalId]: goal.goalId } },
  ];
}
