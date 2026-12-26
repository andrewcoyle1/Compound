import * as Haptics from 'expo-haptics';
import { createContext, type ReactNode, use, useCallback, useEffect, useMemo, useState } from 'react';

import { pullDay } from '@/sample/workout';

import { type Action, type Workout, findSet, isReady, reduce, startWorkout } from './model';

type WorkoutContextValue = {
  workout: Workout | undefined;
  start: () => void;
  end: () => void;
  dispatch: (action: Action) => void;
};

const WorkoutContext = createContext<WorkoutContextValue | undefined>(undefined);

/** The workout under way, held above the tabs so it carries on while its screen is minimized. */
export function WorkoutProvider({ children, initial }: { children: ReactNode; initial?: Workout }) {
  const [workout, setWorkout] = useState(initial);

  const start = useCallback(() => setWorkout((current) => current ?? startWorkout(pullDay, Date.now())), []);
  const end = useCallback(() => setWorkout(undefined), []);
  const dispatch = useCallback((action: Action) => setWorkout((current) => current && reduce(current, action)), []);

  const restEndsAt = workout?.rest && !workout.rest.isOver ? workout.rest.endsAt : undefined;
  useEffect(() => {
    if (restEndsAt === undefined) return;
    const timer = setTimeout(
      () => {
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
        dispatch({ type: 'restEnded', now: Date.now() });
      },
      Math.max(0, restEndsAt - Date.now()),
    );
    return () => clearTimeout(timer);
  }, [restEndsAt, dispatch]);

  const value = useMemo(() => ({ workout, start, end, dispatch }), [workout, start, end, dispatch]);
  return <WorkoutContext value={value}>{children}</WorkoutContext>;
}

export function useWorkout(): WorkoutContextValue {
  const value = use(WorkoutContext);
  if (!value) throw new Error('useWorkout needs a WorkoutProvider');
  return value;
}

/** Logs a set with its haptic, or buzzes when the set is not filled in. */
export function useLogSet() {
  const { workout, dispatch } = useWorkout();
  return (setId: string) => {
    const set = workout && findSet(workout, setId)?.set;
    if (!set) return;
    const ready = isReady(set);
    void Haptics.notificationAsync(ready ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Error);
    if (ready) dispatch({ type: 'log', setId, now: Date.now() });
  };
}
