/** What the user's body spends, from their logs (`expenditure_inputs.dart`). */
import { energyDensityKcalPerKg, estimateTDEE, expenditureHistory, expenditureOn, expenditureSamples, resolvedBMREquation } from '@maths';

import { addDays, dayKeyOf, startOfDay } from '@/day';
import type { MealLog, NutritionDayAnnotation, NutritionStrategySettings } from '@/models/nutrition';
import type { BodyMeasurement, Steps, User } from '@/models/user';

import { isOnBreak, mealMacros } from '../today/day';

export type ExpenditureLogs = {
  profile: User;
  meals: readonly MealLog[];
  /** Oldest first. */
  measurements: readonly BodyMeasurement[];
  steps: readonly Steps[];
  annotations: readonly NutritionDayAnnotation[];
  /** None while the user has changed nothing. */
  strategy?: NutritionStrategySettings;
  pause?: { startDate: Date; endDate?: Date };
};

/** How long a body fat reading says anything about the body now. */
const trustedBodyFatDays = 90;

export function expenditureOf({ profile, meals, measurements, steps, annotations, strategy, pause }: ExpenditureLogs, now: Date) {
  const isPaused = isOnBreak(pause, now);
  // The estimate stands still through a break.
  const today = dayKeyOf(isPaused && pause ? pause.startDate : now);
  const bodyFat = measurements.findLast(({ bodyFatPercentage }) => bodyFatPercentage !== undefined)?.bodyFatPercentage;
  const priorKcal = estimateTDEE(
    {
      gender: profile.submittedGender,
      weightKg: profile.submittedWeightKilograms,
      heightCm: profile.submittedHeightCentimeters,
      ageYears: profile.submittedDateOfBirth && Math.max(14, ageOn(profile.submittedDateOfBirth, now)),
      activity: profile.submittedDailyActivityLevel,
    },
    { equation: resolvedBMREquation(strategy && { bmr_equation: strategy.bmrEquation, estimation_method: strategy.estimationMethod }, bodyFat), bodyFatPercentage: bodyFat },
  );
  const trustedFrom = new Date(now);
  trustedFrom.setDate(trustedFrom.getDate() - trustedBodyFatDays);
  const recentBodyFat = measurements.findLast(({ date, bodyFatPercentage = 0 }) => date >= trustedFrom && bodyFatPercentage > 0)?.bodyFatPercentage;
  const weightKg = measurements.findLast(({ weightKg = 0 }) => weightKg > 0)?.weightKg ?? profile.submittedWeightKilograms;
  const kcalPerKg = energyDensityKcalPerKg(weightKg, recentBodyFat);
  const history = expenditureHistory({
    samples: expenditureSamples({
      today,
      meals: meals.map((meal) => ({ dayKey: validDay(meal.dayKey) ?? dayKeyOf(meal.date), calories: mealMacros(meal).calories })),
      measurements: measurements.map(({ date, weightKg: kg }) => ({ day: dayKeyOf(date), weightKg: kg, at: date.getTime() })),
      steps: steps.map(({ date, number }) => ({ day: dayKeyOf(date), number })),
      annotations: annotations.filter(({ dayKey }) => validDay(dayKey)),
      loggingBreak: pause && { startDay: firstWholeDay(pause.startDate), endDay: pause.endDate && dayKeyOf(pause.endDate) },
    }),
    priorKcal,
    today,
    settings: {
      calculationMode: strategy?.calculationMode,
      calculationStartDay: strategy?.calculationStartDate && dayKeyOf(strategy.calculationStartDate),
      stepInformedUpdates: strategy?.stepInformedUpdates,
    },
    kcalPerKg,
  });
  return { history, latest: history.at(-1), priorKcal, kcalPerKg, isPaused, on: expenditureOn(history, priorKcal) };
}

/** Whole years since a birth date. */
export function ageOn(birth: Date, now: Date): number {
  const hadBirthday = now.getMonth() > birth.getMonth() || (now.getMonth() === birth.getMonth() && now.getDate() >= birth.getDate());
  return now.getFullYear() - birth.getFullYear() - (hadBirthday ? 0 : 1);
}

const validDay = (day: string) => (/^\d{4}-\d{2}-\d{2}$/.test(day) && dayKeyOf(startOfDay(day)) === day ? day : undefined);

/** A break that starts part way through a day leaves that day counted. */
const firstWholeDay = (start: Date) => {
  const day = dayKeyOf(start);
  return startOfDay(day).getTime() === start.getTime() ? day : addDays(day, 1);
};
