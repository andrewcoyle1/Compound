import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';

import { runningMacrocycle } from './schedule';

/** The user's mesocycles, macrocycles and workouts done, followed live. */
export function usePrograms() {
  const { uid, profile } = useUserData();
  const live = { sessions: useLive(sources.sessions(uid)), mesocycles: useLive(sources.mesocycles(uid)), macrocycles: useLive(sources.macrocycles(uid)) };
  const mesocycles = valueOf(live.mesocycles) ?? [];
  const macrocycles = valueOf(live.macrocycles) ?? [];
  const active = mesocycles.find(({ id }) => id === profile.submittedActiveMesocycleId);
  return {
    status: statusOf(live.sessions, live.mesocycles, live.macrocycles),
    sessions: valueOf(live.sessions) ?? [],
    mesocycles,
    macrocycles,
    active,
    saved: mesocycles.filter((mesocycle) => mesocycle !== active),
    /** The macrocycle followed, or finished and waiting to be repeated. */
    current: runningMacrocycle(macrocycles),
  };
}
