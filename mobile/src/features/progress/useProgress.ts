import { useMemo } from 'react';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { dayKeyOf, firstWeekday } from '@/day';
import { useWeightUnits } from '@/features/workout/activeWorkout';
import { useNow } from '@/useNow';

import { progressOf } from './progress';

/** The figures every Progress screen is drawn from, followed live. */
export function useProgress() {
  const { uid, profile } = useUserData();
  const now = useNow();
  const sessions = useLive(sources.sessions(uid));
  const meals = useLive(sources.meals(uid));
  const measurements = useLive(sources.measurements(uid));
  const steps = useLive(sources.steps(uid));
  const dietPlan = useLive(sources.dietPlan(uid));
  const goal = useLive(sources.goal(uid, profile.submittedCurrentGoalId));
  const exercises = useLive(sources.exercises(uid));
  const mesocycles = useLive(sources.mesocycles(uid));
  const strategy = useLive(sources.strategySettings(uid));
  const annotations = useLive(sources.dayAnnotations(uid));
  const pause = useLive(sources.loggingBreak(uid));
  const settings = useLive(sources.analyticsSettings(uid));

  const unitOf = useWeightUnits();

  // What the tab can't be shown without. Without one of the others, its part is left out.
  const hasFailed = statusOf(sessions, meals, measurements) === 'failed';
  const isLoading = [sessions, meals, measurements, steps, dietPlan, goal, exercises, mesocycles, strategy, annotations, pause, settings].some(
    ({ status }) => status === 'loading',
  );

  // Every figure is by the day, except how recent a workout may be, so it is worked out once an hour.
  const hour = `${dayKeyOf(now)} ${now.getHours()}`;
  const progress = useMemo(() => {
    if (hasFailed || isLoading) return undefined;
    return progressOf(
      {
        uid,
        profile,
        sessions: valueOf(sessions) ?? [],
        meals: valueOf(meals) ?? [],
        measurements: valueOf(measurements) ?? [],
        steps: valueOf(steps) ?? [],
        dietPlan: valueOf(dietPlan),
        goal: valueOf(goal),
        exercises: valueOf(exercises) ?? [],
        mesocycle: valueOf(mesocycles)?.find(({ id }) => id === profile.submittedActiveMesocycleId),
        strategy: valueOf(strategy),
        annotations: valueOf(annotations) ?? [],
        pause: valueOf(pause),
        unitOf,
      },
      now,
      firstWeekday(),
    );
    // `hour` stands for `now`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [hasFailed, isLoading, uid, profile, sessions, meals, measurements, steps, dietPlan, goal, exercises, mesocycles, strategy, annotations, pause, unitOf, hour]);

  return { hasFailed, progress, settings: valueOf(settings) };
}
