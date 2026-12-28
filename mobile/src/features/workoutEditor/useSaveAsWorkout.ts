import * as Haptics from 'expo-haptics';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { whenRead } from '@/data/live';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { exerciseLibrary } from '@/features/library/exercises';
import { prebuiltWorkouts } from '@/features/library/prebuilt';
import { freeName } from '@/features/programs/writes';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import { tellFailure } from '@/tellFailure';

import { savingWorkout, workoutFromSession } from './fromSession';

/** Saves a logged workout, whoever did it, to the user's own workouts. */
export function useSaveAsWorkout() {
  const { uid, store, live } = useUserData();
  return async (session: WorkoutSession) => {
    try {
      const [exercises, workouts] = await Promise.all([whenRead(live, sources.exercises(uid)), whenRead(live, sources.workouts(uid))]);
      const name = freeName(session.name, [...prebuiltWorkouts(), ...workouts], (taken) => t('programCopyName', { name: taken }));
      const workout = workoutFromSession(session, exerciseLibrary(exercises), { uid, name, now: new Date(), newId });
      if (!workout) return tellFailure(t('saveAsTemplateFailed'), t('saveAsTemplateUnresolved'));
      await applyChanges(store, [savingWorkout(workout, uid)]);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('WorkoutSessionRow_SaveAsTemplate_Success');
      Alert.alert(t('programCopySaved', { name }));
    } catch (error) {
      reportError('Could not save a workout from a logged one', error);
      tellFailure(t('saveAsTemplateFailed'), t('socialTryAgain'));
    }
  };
}
