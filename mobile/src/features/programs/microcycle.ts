/** One microcycle of a mesocycle, as the Training tab lists it (`microcycle_view.dart`). */
import type { WorkoutSession } from '@/models/training';

import { type MesocycleRun, type Phase, type Slot, isDeload, isRest, phase, progress, scheduledToday, slotId } from './schedule';

export type Timing = 'past' | 'current' | 'future';

export type MicrocycleDay = {
  slot: Slot;
  isRest: boolean;
  isToday: boolean;
  /** A rest day is ticked by hand; a workout only by finishing it. */
  canTickRest: boolean;
  canSkip: boolean;
};

export type Microcycle = {
  days: MicrocycleDay[];
  /** Both counted from 0. */
  shown: number;
  current: number;
  count: number;
  timing: Timing;
  isDeload: boolean;
  phase?: Phase;
};

/** `viewed` is the microcycle picked to look at; nothing picked follows the one the user is on. */
export function microcycle(run: MesocycleRun, sessions: readonly WorkoutSession[], now: Date, viewed?: number): Microcycle {
  const { cycles, next, currentCycleIndex: current } = progress(run, sessions, now);
  const shown = Math.min(Math.max(viewed ?? current, 0), cycles.length - 1);
  const doneToday = scheduledToday(run, sessions, now)?.completedSessionId;
  const timing = shown < current ? 'past' : shown === current ? 'current' : 'future';
  return {
    shown,
    current,
    count: cycles.length,
    timing,
    isDeload: isDeload(shown + 1, run.mesocycle),
    phase: phase(shown + 1, run.mesocycle),
    days: (cycles[shown] ?? []).map((slot) => {
      const rest = isRest(slot.dayPlan);
      const canChange = timing === 'current' && slot.status !== 'skipped';
      return {
        slot,
        isRest: rest,
        // Once something is done today, that is today's; until then, the next workout is.
        isToday: doneToday ? slot.completedSessionId === doneToday : next !== undefined && slotId(slot) === slotId(next),
        canTickRest: rest && canChange && slot.status !== 'beforeStart',
        canSkip: !rest && canChange && slot.status !== 'done',
      };
    }),
  };
}
