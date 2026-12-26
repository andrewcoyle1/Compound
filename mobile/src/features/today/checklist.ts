/**
 * The day's checklist (`TodayChecklist.swift` at tag `swift-final`,
 * `app/lib/today/logic/today_checklist.dart`): what is done, and the line that says so.
 */
import { formatNumber as number, t } from '@/l10n';

export type ChecklistKind = 'training' | 'nutrition' | 'weighIn' | 'steps';
export type ChecklistItem = { kind: ChecklistKind; isDone: boolean; detail: string };

export type Day = {
  training: { kind: 'planned' | 'done'; name: string } | { kind: 'restDay' } | { kind: 'nothingPlanned' };
  nutrition: { calories: number; calorieTarget?: number; protein: number; proteinTarget?: number; mealsLogged: number };
  weighIn: { latestKg?: number; isToday: boolean; weekChangeKg?: number; goalWeeklyChangeKg?: number };
  steps?: { today: number; goal: number };
};

/** Calories count as on target within 10% either side: Compound's own choice, not a finding. */
const calorieTolerance = 0.1;

const grams = (value: number) => t('unitGrams', { value: number(value, Math.abs(value) >= 10 ? 0 : 1) });
const kilograms = (value: number) => t('unitKilogramsShort', { value: number(value, 1) });

function signedKilograms(value: number): string {
  const text = kilograms(Math.abs(value));
  if (value > 0.04) return `+${text}`;
  if (value < -0.04) return `−${text}`;
  return text;
}

export function buildChecklist(day: Day): ChecklistItem[] {
  return [trainingItem(day.training), nutritionItem(day.nutrition), weighInItem(day.weighIn), stepsItem(day.steps)].filter(
    (item) => item !== undefined,
  );
}

function trainingItem(training: Day['training']): ChecklistItem | undefined {
  switch (training.kind) {
    case 'done':
    case 'planned':
      return { kind: 'training', isDone: training.kind === 'done', detail: training.name };
    case 'restDay':
      return { kind: 'training', isDone: true, detail: t('todayRestDay') };
    case 'nothingPlanned':
      return undefined;
  }
}

function nutritionItem({ calories, calorieTarget = 0, protein, proteinTarget = 0, mealsLogged }: Day['nutrition']): ChecklistItem {
  if (calorieTarget <= 0) {
    const isDone = mealsLogged > 0;
    return { kind: 'nutrition', isDone, detail: isDone ? t('todayKcalLogged', { calories: number(calories) }) : t('todayNothingLogged') };
  }
  const isOnTarget = Math.abs(calories - calorieTarget) <= calorieTarget * calorieTolerance;
  const hasProtein = proteinTarget <= 0 || protein >= proteinTarget;
  const calorieText = t('calorieProgress', { eaten: number(calories), target: number(calorieTarget) });
  return {
    kind: 'nutrition',
    isDone: isOnTarget && hasProtein,
    detail: proteinTarget > 0 ? `${calorieText} · ${t('todayProteinOfTarget', { eaten: grams(protein), target: grams(proteinTarget) })}` : calorieText,
  };
}

function weighInItem({ latestKg, isToday, weekChangeKg, goalWeeklyChangeKg }: Day['weighIn']): ChecklistItem {
  if (latestKg === undefined) return { kind: 'weighIn', isDone: false, detail: t('todayNoWeighIns') };
  const parts = [kilograms(latestKg)];
  if (weekChangeKg !== undefined) parts.push(t('todayWeekChange', { change: signedKilograms(weekChangeKg) }));
  if (goalWeeklyChangeKg) parts.push(t('todayGoalPace', { change: signedKilograms(goalWeeklyChangeKg) }));
  return { kind: 'weighIn', isDone: isToday, detail: parts.join(' · ') };
}

function stepsItem(steps: Day['steps']): ChecklistItem | undefined {
  if (!steps) return undefined;
  return { kind: 'steps', isDone: steps.today >= steps.goal, detail: t('todayStepsOfGoal', { today: number(steps.today), goal: number(steps.goal) }) };
}

/** "Alice, Bob and 1 other trained today" */
export function socialPulse(names: string[]): string | undefined {
  const [first, second] = names;
  if (!first) return undefined;
  if (!second) return t('todayTrainedOne', { name: first });
  const others = names.length - 2;
  if (others === 0) return t('todayTrainedTwo', { first, second });
  return t('todayTrainedMany', { first, second, others: t('todayOthers', { count: others }) });
}
