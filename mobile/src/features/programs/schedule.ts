import type { Macrocycle, Mesocycle, WorkoutSession, WorkoutTemplate } from '@/models/training';

import { isSameDay } from '@/day';

/**
 * Where the user is in a mesocycle (`mesocycle_schedule.dart`): a queue, not a calendar. Today's
 * workout is the next one not done since the block started, so a missed day pushes everything back.
 * Each finished session fills its own plan's slot in the lowest microcycle where that is still open.
 * A rest day is done once a rest session for it arrives, and skipped once a workout after it is done.
 */

/** The block being followed. Nothing is scheduled before the microcycle the user joined at. */
export type MesocycleRun = {
  mesocycle: Mesocycle;
  startedAt: Date;
  skips: Macrocycle['skips'];
  firstMicrocycleIndex: number;
};

/** One day of one microcycle, both counted from 0. A mesocycle may list the same plan twice. */
export type Slot = {
  cycleIndex: number;
  position: number;
  dayPlan: WorkoutTemplate;
  /** `beforeStart` is in a microcycle before the one the user joined at. */
  status: 'open' | 'done' | 'skipped' | 'beforeStart';
  completedSessionId?: string;
  completedAt?: Date;
  /** When what filled it began, which is the day it counts for. */
  beganAt?: Date;
};

export type Progress = {
  cycles: Slot[][];
  /** The next workout to do; none once the block is finished. */
  next?: Slot;
  /** The lowest microcycle with a workout open, or the last once the block is finished. */
  currentCycleIndex: number;
};

/** What today holds. `cycle` counts from 1, and is missing for a rest that has no place yet. */
export type ScheduledDay = { dayPlan: WorkoutTemplate; completedSessionId?: string; cycle?: number };

export const slotId = ({ cycleIndex, position, dayPlan }: Slot) => `${cycleIndex}-${position}-${dayPlan.workoutId}`;
export const isRest = (plan: WorkoutTemplate) => plan.exercises.length === 0;
export const isOpenWorkout = (slot: Slot) => slot.status === 'open' && !isRest(slot.dayPlan);

/** A block always has at least one microcycle. */
export const microcycleCount = (mesocycle: Mesocycle) => Math.max(1, mesocycle.numMicrocycles);

/** Whether the microcycle numbered `cycle`, from 1, is the deload. */
export function isDeload(cycle: number, { deload, numMicrocycles }: Mesocycle): boolean {
  if (deload === 'none') return false;
  return cycle === (deload === 'start' ? 1 : numMicrocycles);
}

export type Phase = 'hypertrophy' | 'strength' | 'power';

/** The phase of the microcycle numbered `cycle`, from 1: a third of the block each, at least one microcycle. */
export function phase(cycle: number, mesocycle: Mesocycle): Phase | undefined {
  if (!mesocycle.periodisation) return undefined;
  const third = Math.max(1, Math.floor(microcycleCount(mesocycle) / 3));
  if (cycle <= third) return 'hypertrophy';
  return cycle <= third * 2 ? 'strength' : 'power';
}

/** The macrocycle followed, or finished and waiting to be repeated: the newest that is either. */
export const runningMacrocycle = (macrocycles: readonly Macrocycle[]): Macrocycle | undefined =>
  macrocycles
    .filter(({ status }) => status === 'active' || status === 'completed')
    .reduce<Macrocycle | undefined>((newest, one) => (!newest || newest.dateModified < one.dateModified ? one : newest), undefined);

/** The block to schedule: the macrocycle's current one, or for an account from before macrocycles, `legacyRun`. */
export function runFor(mesocycle: Mesocycle, macrocycle: Macrocycle | undefined, sessions: readonly WorkoutSession[]): MesocycleRun {
  if (macrocycle?.mesocycleIds[macrocycle.mesocycleIndex] !== mesocycle.id) return legacyRun(mesocycle, sessions);
  return {
    mesocycle,
    startedAt: macrocycle.mesocycleStartedAt,
    skips: macrocycle.skips.filter((skip) => skip.mesocycleIndex === macrocycle.mesocycleIndex),
    firstMicrocycleIndex: macrocycle.startMicrocycleIndex ?? 0,
  };
}

/** Starts just after the last full pass through the block, counting every session the account ever had. */
export function legacyRun(mesocycle: Mesocycle, sessions: readonly WorkoutSession[]): MesocycleRun {
  let startedAt = new Date(0);
  for (;;) {
    const run = { mesocycle, startedAt, skips: [], firstMicrocycleIndex: 0 };
    const { cycles, next } = progress(run, sessions, startedAt);
    if (next) return run;
    const finished = cycles.flat().flatMap(({ dayPlan, completedAt }) => (completedAt && !isRest(dayPlan) ? [completedAt.getTime()] : []));
    if (finished.length === 0) return run;
    startedAt = new Date(Math.max(...finished) + 1);
  }
}

export function progress(run: MesocycleRun, sessions: readonly WorkoutSession[], now: Date): Progress {
  const { mesocycle, skips, firstMicrocycleIndex } = run;
  const cycles = Array.from({ length: microcycleCount(mesocycle) }, (_, cycleIndex) =>
    mesocycle.workoutTemplates.map(
      (dayPlan, position): Slot => ({
        cycleIndex,
        position,
        dayPlan,
        status: cycleIndex < firstMicrocycleIndex && !isRest(dayPlan) ? 'beforeStart' : 'open',
      }),
    ),
  );
  const slots = cycles.flat();

  for (const { cycleIndex, position, templateId } of skips) {
    const slot = cycles[cycleIndex]?.[position];
    if (slot?.dayPlan.workoutId === templateId) slot.status = 'skipped';
  }

  for (const { session, endedAt } of finishedWorkouts(run, sessions)) {
    const slot = slots.find(
      (one) =>
        isOpenWorkout(one) &&
        (session.workoutTemplateId === undefined ? one.dayPlan.name === session.name : one.dayPlan.workoutId === session.workoutTemplateId),
    );
    if (slot) Object.assign(slot, { status: 'done', completedSessionId: session.id, completedAt: endedAt, beganAt: session.dateCreated });
  }
  fillRestDays(slots, run, sessions, now);

  const current = cycles.findIndex((cycle) => cycle.some(isOpenWorkout));
  return { cycles, next: slots.find(isOpenWorkout), currentCycleIndex: current < 0 ? cycles.length - 1 : current };
}

/** The block's workouts since it started, oldest first. One from before sessions named their mesocycle matches by the day's name. */
function finishedWorkouts({ mesocycle, startedAt }: MesocycleRun, sessions: readonly WorkoutSession[]) {
  const names = new Set(mesocycle.workoutTemplates.map((plan) => plan.name));
  return sessions
    .flatMap((session) => {
      const { endedAt, isRestDay, deletedAt, mesocycleId, name } = session;
      if (!endedAt || endedAt < startedAt || isRestDay || deletedAt) return [];
      return mesocycleId === mesocycle.id || (mesocycleId === undefined && names.has(name)) ? [{ session, endedAt }] : [];
    })
    .sort((a, b) => a.endedAt.getTime() - b.endedAt.getTime());
}

/** Each rest session fills the first open rest day with its plan after the workout done before it. */
function fillRestDays(slots: Slot[], { mesocycle, startedAt, firstMicrocycleIndex }: MesocycleRun, sessions: readonly WorkoutSession[], now: Date) {
  const rests = sessions
    .filter(
      ({ isRestDay, deletedAt, mesocycleId, dateCreated }) =>
        isRestDay && !deletedAt && mesocycleId === mesocycle.id && dateCreated >= startedAt && dateCreated <= now,
    )
    .sort((a, b) => a.dateCreated.getTime() - b.dateCreated.getTime());
  for (const { id, dateCreated, workoutTemplateId } of rests) {
    let before = -1;
    let latest = -Infinity;
    slots.forEach(({ dayPlan, beganAt }, index) => {
      if (!beganAt || isRest(dayPlan) || beganAt >= dateCreated || beganAt.getTime() <= latest) return;
      before = index;
      latest = beganAt.getTime();
    });
    const slot = slots.slice(before + 1).find(({ dayPlan, status }) => status === 'open' && isRest(dayPlan) && dayPlan.workoutId === workoutTemplateId);
    if (slot) Object.assign(slot, { status: 'done', completedSessionId: id, completedAt: dateCreated, beganAt: dateCreated });
  }

  // An open rest day with a workout done after it was trained through.
  const lastDone = slots.findLastIndex(({ dayPlan, status }) => status === 'done' && !isRest(dayPlan));
  slots.forEach((slot, index) => {
    if (index < lastDone && isRest(slot.dayPlan) && slot.status === 'open' && slot.cycleIndex >= firstMicrocycleIndex) slot.status = 'skipped';
  });
}

/** Today's entry: the finished workout that began today, also when it ended past midnight, a rest day logged for today, or else the next workout. */
export function scheduledToday(
  run: MesocycleRun,
  sessions: readonly WorkoutSession[],
  now: Date,
  sameDay: (a: Date, b: Date) => boolean = isSameDay,
): ScheduledDay | undefined {
  const { mesocycle } = run;
  const { cycles, next } = progress(run, sessions, now);
  const entry = ({ dayPlan, completedSessionId, cycleIndex }: Slot): ScheduledDay => ({ dayPlan, completedSessionId, cycle: cycleIndex + 1 });

  // A workout over a rest day ticked the same day: what was trained. Then the latest.
  const [doneToday] = cycles
    .flat()
    .filter(({ status, beganAt }) => status === 'done' && beganAt && sameDay(beganAt, now))
    .sort((a, b) => Number(isRest(a.dayPlan)) - Number(isRest(b.dayPlan)) || b.completedAt!.getTime() - a.completedAt!.getTime());
  if (doneToday) return entry(doneToday);

  const rest = sessions.find(
    ({ isRestDay, deletedAt, mesocycleId, dateCreated }) => isRestDay && !deletedAt && mesocycleId === mesocycle.id && sameDay(dateCreated, now),
  );
  const restPlan = rest && mesocycle.workoutTemplates.find((plan) => plan.workoutId === rest.workoutTemplateId);
  if (rest && restPlan) {
    // Logged for later today, so not ticked yet: its microcycle is where it will tick.
    const later = progress(run, sessions, rest.dateCreated > now ? rest.dateCreated : now);
    const ticked = later.cycles.flat().find((slot) => slot.completedSessionId === rest.id);
    return { dayPlan: restPlan, completedSessionId: rest.id, cycle: ticked && ticked.cycleIndex + 1 };
  }
  return next && entry(next);
}
