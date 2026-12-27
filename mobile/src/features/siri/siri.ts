/** What Siri and Shortcuts are told (`app_intents_handler.dart`). */
import { Refusal } from '@/data/companion';
import { units } from '@/features/body/logBody';
import { type MesocycleRun, isDeload, isOpenWorkout, isRest, progress, scheduledToday } from '@/features/programs/schedule';
import type { ProgramDay } from '@/features/workout/plan';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession, WorkoutTemplate } from '@/models/training';

/** What can be started: the library, and the active mesocycle's days, which aren't always in it. The library's copy wins. */
export function startable(library: readonly WorkoutTemplate[], run: MesocycleRun | undefined): WorkoutTemplate[] {
  const days = run?.mesocycle.workoutTemplates.filter((plan) => !isRest(plan)) ?? [];
  const byId = new Map<string, WorkoutTemplate>();
  for (const plan of [...library, ...days]) if (!byId.has(plan.workoutId)) byId.set(plan.workoutId, plan);
  return [...byId.values()];
}

/** The day of the mesocycle a workout started now is: the first still to do, else one of the microcycle it is in. */
export function dayOf(workoutId: string, run: MesocycleRun | undefined, sessions: readonly WorkoutSession[], now: Date): ProgramDay | undefined {
  if (!run?.mesocycle.workoutTemplates.some((plan) => plan.workoutId === workoutId)) return undefined;
  const { cycles, currentCycleIndex } = progress(run, sessions, now);
  const open = cycles.flat().find((slot) => isOpenWorkout(slot) && slot.dayPlan.workoutId === workoutId);
  const microcycle = (open?.cycleIndex ?? currentCycleIndex) + 1;
  return { mesocycleId: run.mesocycle.id, microcycle, isDeload: isDeload(microcycle, run.mesocycle) };
}

/** Below or above these a number was misheard. */
const lightest = 20;
const heaviest = 400;

export type WeightUnit = 'kilograms' | 'pounds';
/** A weight said to Siri, in the app's unit unless it named one. */
export function weighIn({ value, unit }: Record<string, unknown>, preferred: WeightUnit | undefined): { kilograms: number; unit: WeightUnit; sentence: string } {
  const chosen = unit === 'pounds' || unit === 'kilograms' ? unit : (preferred ?? 'kilograms');
  const kilograms = Number(value) / units[chosen].perMetric;
  if (!(kilograms >= lightest && kilograms <= heaviest)) throw new Refusal(t('intentWeightOutOfRange'));
  return { kilograms, unit: chosen, sentence: t('intentLoggedWeight', { weight: `${formatNumber(Number(value), 1)} ${units[chosen].symbol}` }) };
}

export function weekSentence(count: number, goal: number): string {
  if (count === 0) return t('intentWorkoutsNone', { goal });
  return count >= goal ? t('intentWorkoutsMet', { count, goal }) : t('intentWorkoutsToGo', { count, remaining: goal - count, goal });
}

export function todayAnswer(run: MesocycleRun | undefined, sessions: readonly WorkoutSession[], now: Date) {
  const today = run && scheduledToday(run, sessions, now);
  if (!run || !today) return { sentence: t('intentNoMesocycle') };
  const { dayPlan: plan, completedSessionId } = today;
  if (isRest(plan)) return { sentence: t('intentRestDay', { mesocycle: run.mesocycle.name }) };
  return {
    workout: { id: plan.workoutId, name: plan.name },
    sentence: completedSessionId ? t('intentAlreadyDone', { name: plan.name }) : t('intentToday', { name: plan.name, count: plan.exercises.length }),
  };
}
