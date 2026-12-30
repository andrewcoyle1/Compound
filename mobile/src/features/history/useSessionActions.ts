import * as Haptics from 'expo-haptics';

import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { firstWeekday } from '@/day';
import { useStrava } from '@/features/strava/useStrava';
import { refreshedStreak, sessionPath } from '@/features/workout/finish';
import { keptWorkout } from '@/features/workout/keptWorkout';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import { tellFailure } from '@/tellFailure';

import { editedFields } from './edit';

/** Moving a finished workout in time, and deleting it. Either can change the streak. Each answers whether it was done. */
export function useSessionActions() {
  const { uid, profile, store } = useUserData();
  const { account: strava } = useStrava();
  const sessions = useLive(sources.sessions(uid));
  const privateSettings = useLive(sources.privateSettings(uid));

  const streakWith = (change: (all: readonly WorkoutSession[]) => WorkoutSession[], now: Date): Change[] =>
    // Without both read, it would be worked out from nothing.
    statusOf(sessions, privateSettings) === 'ready'
      ? refreshedStreak(change(valueOf(sessions) ?? []), { profile, now, firstWeekday: firstWeekday(), privateSettings: valueOf(privateSettings) })
      : [];
  const attempt = async (event: string, write: (now: Date) => Promise<unknown>, failure: () => void) => {
    try {
      await write(new Date());
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track(`WorkoutSessionDetailView_${event}_Success`);
      return true;
    } catch (error) {
      reportError('Could not change a workout', error);
      failure();
      return false;
    }
  };

  return {
    saveTiming: (session: WorkoutSession) =>
      attempt(
        'SaveTiming',
        async (now) => {
          await store.update(sessionPath(session), editedFields(session, now));
          await applyChanges(store, streakWith((all) => all.map((one) => (one.id === session.id ? session : one)), now));
        },
        () => tellFailure(t('sessionSaveTimingFailed')),
      ),
    remove: (session: WorkoutSession) =>
      attempt(
        'DeleteSession',
        async (now) => {
          await applyChanges(store, [{ path: sessionPath(session) }, ...streakWith((all) => all.filter(({ id }) => id !== session.id), now)]);
          // Just finished, it could still be waiting for the server, and would be offered again when it isn't there.
          keptWorkout.removeFinished(uid, session.id);
          // Takes it out of the queue, if it was waiting there.
          void strava.sync();
        },
        () => tellFailure(t('editorDeleteFailed'), t('editorTryAgain')),
      ),
  };
}
