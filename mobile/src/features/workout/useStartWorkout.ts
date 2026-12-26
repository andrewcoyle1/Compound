import { router } from 'expo-router';

import type { WorkoutTemplate } from '@/models/training';
import { notBuilt } from '@/notBuilt';
import { canTrack } from '@/sample/workout';

import { useWorkout } from './WorkoutProvider';

/** Starts a planned workout, or goes back to the one under way. */
export function useStartWorkout() {
  const { workout, start } = useWorkout();
  return (plan: WorkoutTemplate) => {
    if (!workout && !canTrack(plan.workoutId)) return notBuilt();
    start();
    router.push('/workout');
  };
}
