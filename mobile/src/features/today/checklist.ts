/**
 * The day's checklist (`TodayChecklist.swift` at tag `swift-final`,
 * `app/lib/today/logic/today_checklist.dart`): what is done, and the line that says so.
 */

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

const number = (value: number, digits = 0) => value.toLocaleString('en-US', { maximumFractionDigits: digits });
const grams = (value: number) => `${number(value, Math.abs(value) >= 10 ? 0 : 1)} g`;
const kilograms = (value: number) => `${number(value, 1)} kg`;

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
      return { kind: 'training', isDone: true, detail: 'Rest day' };
    case 'nothingPlanned':
      return undefined;
  }
}

function nutritionItem({ calories, calorieTarget = 0, protein, proteinTarget = 0, mealsLogged }: Day['nutrition']): ChecklistItem {
  if (calorieTarget <= 0) {
    const isDone = mealsLogged > 0;
    return { kind: 'nutrition', isDone, detail: isDone ? `${number(calories)} kcal logged` : 'Nothing logged yet' };
  }
  const isOnTarget = Math.abs(calories - calorieTarget) <= calorieTarget * calorieTolerance;
  const hasProtein = proteinTarget <= 0 || protein >= proteinTarget;
  const calorieText = `${number(calories)} / ${number(calorieTarget)} kcal`;
  return {
    kind: 'nutrition',
    isDone: isOnTarget && hasProtein,
    detail: proteinTarget > 0 ? `${calorieText} · ${grams(protein)} / ${grams(proteinTarget)} protein` : calorieText,
  };
}

function weighInItem({ latestKg, isToday, weekChangeKg, goalWeeklyChangeKg }: Day['weighIn']): ChecklistItem {
  if (latestKg === undefined) return { kind: 'weighIn', isDone: false, detail: 'No weigh-ins yet' };
  const parts = [kilograms(latestKg)];
  if (weekChangeKg !== undefined) parts.push(`${signedKilograms(weekChangeKg)} this week`);
  if (goalWeeklyChangeKg) parts.push(`goal ${signedKilograms(goalWeeklyChangeKg)}/wk`);
  return { kind: 'weighIn', isDone: isToday, detail: parts.join(' · ') };
}

function stepsItem(steps: Day['steps']): ChecklistItem | undefined {
  if (!steps) return undefined;
  return { kind: 'steps', isDone: steps.today >= steps.goal, detail: `${number(steps.today)} / ${number(steps.goal)} steps` };
}

/** "Alice, Bob and 1 other trained today" */
export function socialPulse(names: string[]): string | undefined {
  const [first, second] = names;
  if (!first) return undefined;
  if (!second) return `${first} trained today`;
  const others = names.length - 2;
  if (others === 0) return `${first} and ${second} trained today`;
  return `${first}, ${second} and ${others} ${others === 1 ? 'other' : 'others'} trained today`;
}
