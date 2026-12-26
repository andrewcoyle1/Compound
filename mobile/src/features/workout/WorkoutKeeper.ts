import * as Haptics from 'expo-haptics';
import { useEffect } from 'react';
import { AppState } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';

import { activeWorkout } from './activeWorkout';
import { keptWorkout } from './keptWorkout';
import { settleFinished } from './useFinishWorkout';
import { useWorkout } from './useWorkout';

/** A rest found over by more than this ran out while the app was closed, and says nothing. */
const lateBy = 2000;

/** Looks after the workout under way wherever the user is in the app: ends its rests, and keeps it on the device. It draws nothing. */
export function WorkoutKeeper() {
  const { uid, store } = useUserData();
  const { tracker, surroundings, dispatch } = useWorkout();
  const { restTimerVibrate } = surroundings.settings;
  const restEndsAt = tracker?.restEndsAt;

  useEffect(() => {
    if (restEndsAt === undefined) return;
    const end = () => {
      if (restTimerVibrate && Date.now() - restEndsAt < lateBy) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning);
      dispatch({ type: 'restEnded' });
    };
    const timer = setTimeout(end, Math.max(0, restEndsAt - Date.now()));
    return () => clearTimeout(timer);
  }, [restEndsAt, restTimerVibrate, dispatch]);

  useEffect(() => {
    const watching = AppState.addEventListener('change', (state) => state !== 'active' && activeWorkout.flush());
    return () => watching.remove();
  }, []);

  useEffect(() => {
    for (const finished of keptWorkout.finished(uid)) {
      settleFinished(uid, finished, store).catch((error: unknown) => reportError('Could not follow a finished workout', error));
    }
  }, [uid, store]);

  return null;
}
