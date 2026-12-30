import * as Haptics from 'expo-haptics';

import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { type DocumentStore, reportError } from '@/data/store';
import { firstWeekday } from '@/day';
import { useSession } from '@/features/auth/SessionProvider';
import { askForReviewAfter } from '@/features/review/askForReview';
import { useStrava } from '@/features/strava/useStrava';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

import { activeWorkout } from './activeWorkout';
import { finishing, savedWorkout, sessionPath, streakSettings } from './finish';
import { keptWorkout } from './keptWorkout';
import { activitySummary } from './liveActivity';
import { type Surroundings, type Tracker, finished } from './model';
import { finishedParameters } from './trackerEvents';

/**
 * Keeps a finished workout on the device until the server has it. One it refused is offered again as the
 * workout under way, unless another is by then; it then waits for the next launch.
 */
export async function settleFinished(uid: string, tracker: Tracker, store: DocumentStore): Promise<void> {
  const isThere = await store.settled(sessionPath(tracker.session));
  if (!isThere) {
    // The user deleted it meanwhile.
    if (!keptWorkout.finished(uid).some(({ session }) => session.id === tracker.session.id)) return;
    if (activeWorkout.read(uid)) return;
    activeWorkout.set(uid, { ...tracker, wasRefused: true });
    tellFailure(t('trackerSaveFailedTitle'), t('saveFailed'));
  }
  keptWorkout.removeFinished(uid, tracker.session.id);
}

/** Ends the workout under way: `finish` saves what was logged and answers its id, or nothing when it couldn't be. */
export function useFinishWorkout(surroundings: Surroundings) {
  const { uid, profile, store } = useUserData();
  const { health, companion } = useSession();
  const { account: strava } = useStrava();
  const sessions = useLive(sources.sessions(uid));
  const mesocycles = useLive(sources.mesocycles(uid));
  const macrocycles = useLive(sources.macrocycles(uid));
  const privateSettings = useLive(sources.privateSettings(uid));

  const finish = async (endedAt?: Date): Promise<string | undefined> => {
    const tracker = activeWorkout.read(uid);
    if (!tracker) return undefined;
    const now = new Date();
    const session = finished(tracker, surroundings, { now, newId }, endedAt);
    // Without all of them read, the streak and the program would be worked out from nothing.
    const isRead = statusOf(sessions, mesocycles, macrocycles, privateSettings) === 'ready';
    const changes = isRead
      ? finishing(session, {
          profile, now, newId, firstWeekday: firstWeekday(), sessions: valueOf(sessions) ?? [], mesocycles: valueOf(mesocycles) ?? [],
          macrocycles: valueOf(macrocycles) ?? [], privateSettings: valueOf(privateSettings),
        })
      : [savedWorkout(session)];

    keptWorkout.addFinished(uid, tracker);
    activeWorkout.set(uid, undefined);
    try {
      await applyChanges(store, changes);
    } catch (error) {
      reportError('Could not save a workout', error);
      activeWorkout.set(uid, tracker);
      keptWorkout.removeFinished(uid, tracker.session.id);
      tellFailure(t('trackerSaveFailedTitle'), t('saveFailed'));
      return undefined;
    }
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    track('Workout_Finished', finishedParameters(session));
    companion.endActivity(activitySummary(session)).catch((error: unknown) => reportError('Could not end the Live Activity', error));
    if (session.endedAt) {
      health.saveWorkout({ start: session.dateCreated, end: session.endedAt, name: session.name }).catch((error: unknown) => reportError('Could not save a workout to Apple Health', error));
    }
    void strava.enqueue([session.id]);
    settleFinished(uid, tracker, store).catch((error: unknown) => reportError('Could not follow a finished workout', error));
    if (isRead) {
      const { weekGoal, weekSessions } = streakSettings([...(valueOf(sessions) ?? []).filter(({ id }) => id !== session.id), session], { profile, now, firstWeekday: firstWeekday() });
      askForReviewAfter({ after: 'workout', sessionsThisWeek: weekSessions, weeklyGoal: weekGoal });
    }
    return session.id;
  };
  const discard = () => {
    track('WorkoutTrackerView_DiscardWorkout_Success');
    activeWorkout.set(uid, undefined);
  };
  return { finish, discard };
}
