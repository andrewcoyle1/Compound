import * as Haptics from 'expo-haptics';
import { useEffect } from 'react';
import { AppState } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';

import { playChime } from '@/data/chime';
import { useSession } from '@/features/auth/SessionProvider';
import { idleWorkout, restOver } from '@/features/notifications/reminders';

import { activeWorkout } from './activeWorkout';
import { keptWorkout } from './keptWorkout';
import { settleFinished } from './useFinishWorkout';
import { lastLoggedAt } from './model';
import { nextSetText } from './text';
import { useLiveActivity } from './useLiveActivity';
import { useWorkout } from './useWorkout';

/** A rest found over by more than this ran out while the app was closed, and says nothing. */
const lateBy = 2000;

const reportReminder = (error: unknown) => reportError('Could not set a workout reminder', error);

/** Looks after the workout under way wherever the user is in the app: ends its rests, and keeps it on the device. It draws nothing. */
export function WorkoutKeeper() {
  const { uid, store } = useUserData();
  const { tracker, surroundings, dispatch } = useWorkout();
  const { health, notifier } = useSession();
  const { restTimerVibrate, restTimerPlaySound } = surroundings.settings;
  const restEndsAt = tracker?.restEndsAt;
  const { isShowing, restIsOver } = useLiveActivity(tracker, surroundings, dispatch);

  useEffect(() => {
    if (restEndsAt === undefined) return;
    const end = () => {
      if (Date.now() - restEndsAt < lateBy) {
        if (restTimerVibrate) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning);
        restIsOver(restTimerPlaySound);
        if (restTimerPlaySound) playChime().catch((error: unknown) => reportError('Could not play the end of a rest', error));
      }
      dispatch({ type: 'restEnded' });
    };
    const timer = setTimeout(end, Math.max(0, restEndsAt - Date.now()));
    return () => clearTimeout(timer);
  }, [restEndsAt, restTimerVibrate, restTimerPlaySound, dispatch, restIsOver]);

  // The same end for when the app is closed or behind another. With the Live Activity to say it, this comes a
  // moment late, in case the app wasn't running to.
  const next = tracker && restEndsAt !== undefined ? nextSetText(tracker, surroundings) : undefined;
  useEffect(() => {
    if (restEndsAt === undefined) return;
    notifier.set(restOver(new Date(restEndsAt + (isShowing ? lateBy : 0)), next, restTimerPlaySound)).catch(reportReminder);
    return () => void notifier.withdraw('restOver').catch(reportReminder);
  }, [restEndsAt, isShowing, next, restTimerPlaySound, notifier]);

  const lastSetAt = tracker && lastLoggedAt(tracker)?.getTime();
  useEffect(() => {
    if (lastSetAt === undefined) return;
    notifier.set(idleWorkout(new Date(lastSetAt))).catch(reportReminder);
    return () => void notifier.withdraw('idleWorkout').catch(reportReminder);
  }, [lastSetAt, notifier]);

  // Asked as a workout starts, so that it can be saved there when it ends.
  const isUnderWay = tracker !== undefined;
  useEffect(() => {
    if (isUnderWay && health.isAvailable()) health.ask('workouts').catch((error: unknown) => reportError('Could not ask for access to Apple Health', error));
  }, [isUnderWay, health]);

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
