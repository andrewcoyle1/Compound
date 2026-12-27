import * as Haptics from 'expo-haptics';
import { useCallback, useMemo, useRef, useSyncExternalStore } from 'react';
import { AccessibilityInfo, Alert } from 'react-native';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { useWithEdits } from '@/features/gyms/useGyms';
import { exerciseLibrary } from '@/features/library/exercises';
import { workout as workoutSettings } from '@/features/settings/documents';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';

import { activeWorkout, chosenUnits, useTracker } from './activeWorkout';
import { defaultUnits } from './load';
import { type Action, type Insights, type Surroundings, type Tracker, findSet, insightsFor, loadingOf, problemWith, reduce } from './model';
import { gymFor } from './plan';
import { badge, figures, problemText } from './text';
import { trackerEvent } from './trackerEvents';

/** These must outlive the app being closed the moment after. */
const urgent: ReadonlySet<Action['type']> = new Set(['log', 'unlog', 'toggleHold', 'deleteSet', 'undo', 'skipRest', 'restEnded', 'togglePause', 'addExercises', 'swap', 'deleteExercise']);

/** What the workout under way is worked with: the user's settings, exercises, units and rests, and the gym it is in. */
export function useSurroundings(gymProfileId: string | undefined): Surroundings {
  const { uid, profile } = useUserData();
  const settings = valueOf(useLive(sources.workoutSettings(uid)));
  const own = valueOf(useLive(sources.exercises(uid)));
  const gyms = valueOf(useLive(sources.gyms(uid)));
  const kept = valueOf(useLive(sources.exerciseSettings(uid)));
  const unitsVersion = useSyncExternalStore(chosenUnits.subscribe, chosenUnits.version);
  const gym = useWithEdits(gyms && gymFor({ gymProfileId }, { gyms, favoriteGymId: profile.submittedFavouriteGymProfileId }));
  const library = useMemo(() => new Map(exerciseLibrary(own ?? []).map((exercise) => [exercise.id, exercise])), [own]);
  return useMemo(
    () => ({
      uid,
      settings: settings ?? { ...workoutSettings.defaults, authorId: uid },
      library,
      gym,
      unitsFor: (exerciseId) => chosenUnits.of(uid, exerciseId, defaultUnits(profile)),
      restOverrides: Object.fromEntries((kept ?? []).map(({ id, restDurationOverride }) => [id, restDurationOverride])),
    }),
    // A unit chosen changes what `unitsFor` answers.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [uid, profile, settings, library, gym, kept, unitsVersion],
  );
}

export type Work = ReturnType<typeof useTracking> & { tracker: Tracker };

/** What can be done to a workout kept by `keep`. A change that must outlive the app being closed the moment after is urgent. */
export function useTracking(surroundings: Surroundings, keep: { read: () => Tracker | undefined; write: (tracker: Tracker, isUrgent: boolean) => void; now: () => Date }) {
  const latest = useRef({ surroundings, keep });
  latest.current = { surroundings, keep };

  const dispatch = useCallback((action: Action) => {
    const { surroundings, keep } = latest.current;
    const current = keep.read();
    if (!current) return;
    const next = reduce(current, action, surroundings, { now: keep.now(), newId });
    if (next === current) return;
    keep.write(next, urgent.has(action.type));
    const event = trackerEvent(action, next);
    if (event) track(...event);
  }, []);
  /** Logs a set, or says what it is missing. */
  const log = useCallback(
    (setId: string) => {
      const { surroundings, keep } = latest.current;
      if (keep.read()?.hold?.setId === setId) dispatch({ type: 'toggleHold', setId, at: Date.now() });
      const current = keep.read();
      const problem = current && problemWith(current, setId, surroundings);
      if (problem) {
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
        return Alert.alert(t('trackerLogRefusedTitle'), problemText(problem));
      }
      const found = current && findSet(current.session, setId);
      if (!found) return;
      const { exercise, set } = found;
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      dispatch({ type: 'log', setId });
      const { units } = loadingOf(exercise, surroundings);
      AccessibilityInfo.announceForAccessibility(
        t('trackerSetLogged', { number: badge(set, exercise), figures: figures(set, exercise.trackingMode, units) ?? '' }),
      );
    },
    [dispatch],
  );
  return { surroundings, dispatch, log };
}

/** The workout under way, and what can be done to it. */
export function useWorkout() {
  const { uid } = useUserData();
  const tracker = useTracker();
  const surroundings = useSurroundings(tracker?.session.gymProfileId);
  const tracking = useTracking(surroundings, {
    read: () => activeWorkout.read(uid),
    write: (next, isUrgent) => activeWorkout.set(uid, next, isUrgent),
    now: () => new Date(),
  });
  return { tracker, ...tracking };
}

const noSessions: readonly WorkoutSession[] = [];

/** Last time and today's suggestions for each exercise. They change with the exercises and not with their sets. */
export function useInsights(session: WorkoutSession, surroundings: Surroundings): Insights {
  const sessions = valueOf(useLive(sources.sessions(surroundings.uid))) ?? noSessions;
  const exercises = session.exercises.map(({ id, templateId, chosenVariationId, weightUnit }) => [id, templateId, chosenVariationId, weightUnit].join()).join('|');
  // `exercises` stands for the session, which is new with every key typed.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  return useMemo(() => insightsFor(session, sessions, surroundings), [session.id, exercises, sessions, surroundings]);
}
