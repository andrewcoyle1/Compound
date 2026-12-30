import type { CoachContextKind, CoachFailure } from '@/data/coach';
import * as format from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';

import type { CoachAction, CoachStat, CoachUnit } from './blocks';

/** The questions offered before the first. */
export const suggestions: Record<CoachContextKind, readonly MessageKey[]> = {
  today: ['coachAskToday1', 'coachAskToday2', 'coachAskToday3'],
  weight_trend: ['coachAskWeightTrend1', 'coachAskWeightTrend2', 'coachAskWeightTrend3'],
  exercise: ['coachAskExercise1', 'coachAskExercise2', 'coachAskExercise3'],
  session: ['coachAskSession1', 'coachAskSession2', 'coachAskSession3'],
  check_in: ['coachAskCheckIn1', 'coachAskCheckIn2', 'coachAskCheckIn3'],
  nutrition_day: ['coachAskNutritionDay1', 'coachAskNutritionDay2', 'coachAskNutritionDay3'],
  weekly_review: ['coachAskWeeklyReview1', 'coachAskWeeklyReview2', 'coachAskWeeklyReview3'],
  mesocycle: ['coachAskMesocycle1', 'coachAskMesocycle2', 'coachAskMesocycle3'],
  expenditure: ['coachAskExpenditure1', 'coachAskExpenditure2', 'coachAskExpenditure3'],
  muscle_group: ['coachAskMuscleGroup1', 'coachAskMuscleGroup2', 'coachAskMuscleGroup3'],
};

export const failureText: Record<CoachFailure | 'stopped', MessageKey> = {
  consent: 'coachErrorConsent',
  premium: 'coachErrorPremium',
  dailyLimit: 'coachErrorDailyLimit',
  tooManyAtOnce: 'coachErrorTooManyAtOnce',
  pastDay: 'coachErrorPastDay',
  unavailable: 'coachErrorUnavailable',
  failed: 'coachErrorFailed',
  stopped: 'coachStopped',
};

const reading: Record<string, MessageKey> = {
  get_profile_and_targets: 'coachReadingProfile',
  get_workout_history: 'coachReadingWorkouts',
  get_exercise_progress: 'coachReadingExercise',
  get_training_volume: 'coachReadingVolume',
  get_nutrition: 'coachReadingNutrition',
  get_body_metrics: 'coachReadingBody',
  get_expenditure: 'coachReadingExpenditure',
  get_steps: 'coachReadingSteps',
  get_plan: 'coachReadingPlan',
  get_check_ins: 'coachReadingCheckIns',
  show_block: 'coachAddingCard',
};
/** What it is doing while it runs `tool`. */
export const readingText = (tool?: string) => t((tool && reading[tool]) || 'coachThinking');

/** A figure and its unit, apart, for a card. Weights come in the unit named. */
export function figure(value: number | undefined, unit: CoachUnit): { value: string; unit?: string } {
  if (value === undefined) return { value: format.placeholder };
  switch (unit) {
    case 'kg':
    case 'lb':
      return { value: formatNumber(value, 1), unit };
    case 'kg_per_week':
      return { value: formatNumber(value, 2), unit: t('coachBlockPerWeek', { value: 'kg' }) };
    case 'lb_per_week':
      return { value: formatNumber(value, 2), unit: t('coachBlockPerWeek', { value: 'lb' }) };
    case 'kcal':
      return { value: formatNumber(value), unit };
    case 'g':
      return { value: formatNumber(value, Math.abs(value) >= 10 ? 0 : 1), unit };
    case 'steps':
      return { value: formatNumber(value), unit: t('progressStepsUnit') };
  }
}

const stats = {
  weight_trend: 'coachStatWeightTrend',
  weight_rate_per_week: 'coachStatWeightRate',
  goal_weight: 'coachStatGoalWeight',
  expenditure: 'coachStatExpenditure',
  calorie_target: 'coachStatCalorieTarget',
  protein_target: 'coachStatProteinTarget',
  today_calories: 'coachStatTodayCalories',
  today_protein: 'coachStatTodayProtein',
  steps_average: 'coachStatStepsAverage',
} as const;
export const statTitle = ({ key, exerciseName }: CoachStat) =>
  key !== 'exercise_e1rm' ? t(stats[key]) : exerciseName ? t('coachStatExerciseOneRepMax', { exercise: exerciseName }) : t('coachStatOneRepMax');

const actions = {
  log_weight: 'coachActionLogWeight',
  log_meal: 'coachActionLogMeal',
  start_workout: 'coachActionStartWorkout',
  open_check_in: 'coachActionOpenCheckIn',
  open_diet_plan: 'coachActionOpenDietPlan',
} as const;
const metrics = { weight: 'coachActionOpenWeight', expenditure: 'coachActionOpenExpenditure', steps: 'coachActionOpenSteps' } as const;
export function actionTitle(action: CoachAction): string {
  if (action.kind === 'open_metric') return t(metrics[action.metric]);
  if (action.kind === 'open_exercise') return action.exerciseName ? t('coachActionOpenNamedExercise', { exercise: action.exerciseName }) : t('coachActionOpenExercise');
  return t(actions[action.kind]);
}
