import { useMemo } from 'react';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';

/** Everything the calorie target rests on, once it has all arrived. `hasFailed` when the meals or weigh-ins can't be read. */
export function useTargetLogs() {
  const { uid, profile } = useUserData();
  const meals = useLive(sources.meals(uid));
  const measurements = useLive(sources.measurements(uid));
  const steps = useLive(sources.steps(uid));
  const annotations = useLive(sources.dayAnnotations(uid));
  const strategy = useLive(sources.strategySettings(uid));
  const pause = useLive(sources.loggingBreak(uid));
  const dietPlan = useLive(sources.dietPlan(uid));
  const goal = useLive(sources.goal(uid, profile.submittedCurrentGoalId));
  const mesocycles = useLive(sources.mesocycles(uid));

  const hasFailed = statusOf(meals, measurements) === 'failed';
  // The rest only cost their part, but nothing is worked out while one is still on its way.
  const isLoading = [meals, measurements, steps, annotations, strategy, pause, dietPlan, goal, mesocycles].some(({ status }) => status === 'loading');

  const logs = useMemo(
    () =>
      hasFailed || isLoading
        ? undefined
        : {
            profile,
            meals: valueOf(meals) ?? [],
            measurements: valueOf(measurements) ?? [],
            steps: valueOf(steps) ?? [],
            annotations: valueOf(annotations) ?? [],
            strategy: valueOf(strategy),
            pause: valueOf(pause),
            dietPlan: valueOf(dietPlan),
            goal: valueOf(goal),
            mesocycle: valueOf(mesocycles)?.find(({ id }) => id === profile.submittedActiveMesocycleId),
          },
    [hasFailed, isLoading, profile, meals, measurements, steps, annotations, strategy, pause, dietPlan, goal, mesocycles],
  );
  return { hasFailed, logs };
}
