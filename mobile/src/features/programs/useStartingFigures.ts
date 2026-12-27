import { useMemo } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { loadingOf } from '@/features/workout/model';
import { type Planning, plannedSession } from '@/features/workout/plan';
import { figures } from '@/features/workout/text';
import { programDay } from '@/features/workout/useStartWorkout';
import { useSurroundings } from '@/features/workout/useWorkout';
import type { WorkoutSession } from '@/models/training';

import type { Planned } from './todaysWorkout';

/** What the first `count` exercises of a planned workout would start on, "102.5 kg × 8": what the tracker fills in. One it leaves empty has none. */
export function useStartingFigures(planned: Planned, sessions: readonly WorkoutSession[], count: number): (string | undefined)[] {
  const { uid, profile } = useUserData();
  const gyms = valueOf(useLive(sources.gyms(uid)));
  const surroundings = useSurroundings(planned.plan.gymProfileId);
  return useMemo(() => {
    const { settings, unitsFor, library } = surroundings;
    const planning: Planning = { library: [...library.values()], sessions, settings, gyms: gyms ?? [], favoriteGymId: profile.submittedFavouriteGymProfileId, unitsFor };
    const { exercises } = plannedSession(planned.plan, planning, { uid, now: new Date(), newId }, programDay(planned));
    return exercises.slice(0, count).map((exercise) => {
      const first = exercise.sets.find(({ isWarmup }) => !isWarmup);
      return first && figures(first, exercise.trackingMode, loadingOf(exercise, surroundings).units);
    });
  }, [planned, sessions, count, uid, profile, gyms, surroundings]);
}
