import { activeSeconds } from '@/features/workout/stats';
import type { Macrocycle, Mesocycle, WorkoutSession, WorkoutTemplate } from '@/models/training';

import { type MesocycleRun, type ScheduledDay, type Slot, isDeload, isRest, progress, runFor, runningMacrocycle, scheduledToday } from './schedule';

/** What Today's workout card shows (`todays_workout.dart`). */
export type TodaysWorkout =
  /** No mesocycle is followed. */
  | { kind: 'noMesocycle' }
  | { kind: 'nothingScheduled' }
  /** The macrocycle's last mesocycle is done. */
  | { kind: 'macrocycleComplete'; name: string }
  /** `next` is the workout that can be done instead. */
  | { kind: 'rest'; next?: Planned }
  /** `session` is missing until it has synced. */
  | { kind: 'done'; plan: WorkoutTemplate; session?: WorkoutSession }
  | ({ kind: 'planned' } & Planned);

export type Planned = {
  plan: WorkoutTemplate;
  mesocycle: Mesocycle;
  slot: Slot;
  isDeload: boolean;
  /** To the nearest five. */
  minutes?: number;
};

type Programs = { mesocycles: readonly Mesocycle[]; macrocycles: readonly Macrocycle[]; sessions: readonly WorkoutSession[]; activeMesocycleId?: string };

export function todaysWorkout({ mesocycles, macrocycles, sessions, activeMesocycleId }: Programs, now: Date): TodaysWorkout {
  const mesocycle = mesocycles.find(({ id }) => id === activeMesocycleId);
  const macrocycle = runningMacrocycle(macrocycles);
  const run = mesocycle && runFor(mesocycle, macrocycle, sessions);
  const today = run && run.mesocycle.workoutTemplates.length > 0 ? scheduledToday(run, sessions, now) : undefined;
  if (!run || !today) {
    if (macrocycle?.status === 'completed') return { kind: 'macrocycleComplete', name: macrocycle.name };
    return { kind: mesocycle ? 'nothingScheduled' : 'noMesocycle' };
  }
  return describe(run, today, sessions, now);
}

function describe(run: MesocycleRun, { dayPlan, completedSessionId }: ScheduledDay, sessions: readonly WorkoutSession[], now: Date): TodaysWorkout {
  const { next } = progress(run, sessions, now);
  const planned: Planned | undefined = next && {
    plan: next.dayPlan,
    mesocycle: run.mesocycle,
    slot: next,
    isDeload: isDeload(next.cycleIndex + 1, run.mesocycle),
    minutes: estimatedMinutes(next.dayPlan, sessions),
  };
  if (isRest(dayPlan)) return { kind: 'rest', next: planned };
  if (completedSessionId) return { kind: 'done', plan: dayPlan, session: sessions.find(({ id }) => id === completedSessionId) };
  return planned ? { kind: 'planned', ...planned } : { kind: 'nothingScheduled' };
}

/** Minutes for a working set with its rest, for a workout never done: Compound's own choice, not a finding. */
const minutesPerWorkingSet = 2.5;

/** The median of the last five times the workout was done, else what its sets should take. To the nearest five, and at least that. */
export function estimatedMinutes(plan: WorkoutTemplate, history: readonly WorkoutSession[]): number | undefined {
  const recent = history
    .filter(({ workoutTemplateId, deletedAt, isRestDay }) => workoutTemplateId === plan.workoutId && !deletedAt && !isRestDay)
    .sort((a, b) => b.dateCreated.getTime() - a.dateCreated.getTime())
    .slice(0, 5)
    .flatMap((session) => activeSeconds(session) || [])
    .sort((a, b) => a - b);
  const plannedSets = plan.exercises.reduce((sum, { setTargets }) => sum + Math.max(1, setTargets.length), 0);
  const seconds = recent[Math.floor(recent.length / 2)] ?? plannedSets * minutesPerWorkingSet * 60;
  return seconds > 0 ? Math.max(5, Math.round(seconds / 300) * 5) : undefined;
}
