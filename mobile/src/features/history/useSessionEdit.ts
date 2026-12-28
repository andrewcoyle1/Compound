import * as Haptics from 'expo-haptics';
import { useMemo, useRef, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { useStrava } from '@/features/strava/useStrava';
import { sessionPath } from '@/features/workout/finish';
import { lastTimes } from '@/features/workout/history';
import { type Tracker, insightKey } from '@/features/workout/model';
import { useSurroundings, useTracking } from '@/features/workout/useWorkout';
import { t } from '@/l10n';
import type { WorkoutExercise, WorkoutSession } from '@/models/training';
import { tellFailure } from '@/tellFailure';

import { editedFields, hasChanges, momentOf, opened, whileEditing } from './edit';

/** A finished workout being changed. Nothing is saved until `save`, which answers whether it was. */
export function useSessionEdit(session: WorkoutSession) {
  const { uid, store } = useUserData();
  const { account: strava } = useStrava();
  // As it was on opening, which is what closing goes back to.
  const [saved] = useState(session);
  const [tracker, setTracker] = useState(() => opened(saved));
  const latest = useRef(tracker);
  const isSaving = useRef(false);

  const surroundings = useSurroundings(saved.gymProfileId);
  const editing = useMemo(() => whileEditing(surroundings), [surroundings]);
  const tracking = useTracking(editing, {
    read: () => latest.current,
    write(next: Tracker) {
      latest.current = next;
      setTracker(next);
    },
    now: () => momentOf(saved),
  });

  const sessions = valueOf(useLive(sources.sessions(uid)));
  const { session: edited } = tracker;
  const lastByExercise = useMemo(
    () => lastTimes(edited, (sessions ?? []).filter(({ dateCreated }) => dateCreated < saved.dateCreated), editing.settings.previousWorkoutReference),
    [edited, sessions, saved, editing],
  );
  const lastOf = (exercise: WorkoutExercise) => lastByExercise[insightKey(exercise, edited)];

  const save = async (): Promise<boolean> => {
    if (isSaving.current) return false;
    isSaving.current = true;
    const { hold } = latest.current;
    if (hold) tracking.dispatch({ type: 'toggleHold', setId: hold.setId, at: Date.now() });
    try {
      const { session: current } = latest.current;
      if (hasChanges(current, saved)) {
        await store.update(sessionPath(saved), editedFields(current, new Date()));
        // The stored one: it can have gone to Strava since this opened.
        if (sessions?.some(({ id, stravaActivityId }) => id === saved.id && stravaActivityId !== undefined)) void strava.enqueue([saved.id]);
      }
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('WorkoutSessionDetailView_SaveChanges_Success');
      return true;
    } catch (error) {
      reportError('Could not save changes to a workout', error);
      tellFailure(t('sessionSaveChangesFailed'));
      return false;
    } finally {
      isSaving.current = false;
    }
  };
  return { work: { tracker, ...tracking }, lastOf, isChanged: tracker.hold !== undefined || hasChanges(edited, saved), save };
}
