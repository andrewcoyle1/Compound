import { router } from 'expo-router';
import { useRef } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { whenRead } from '@/data/live';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { exerciseLibrary } from '@/features/library/exercises';
import type { Planned } from '@/features/programs/todaysWorkout';
import { workout as workoutSettings } from '@/features/settings/documents';
import { t } from '@/l10n';
import type { WorkoutSession, WorkoutTemplate } from '@/models/training';
import { tellFailure } from '@/tellFailure';

import { activeWorkout, chosenUnits, useTracker } from './activeWorkout';
import { defaultUnits } from './load';
import { begun } from './model';
import { type Making, type Planning, type ProgramDay, emptySession, gymFor, plannedSession } from './plan';

/** Every client saves an empty workout under this name, whatever its language. */
const emptyName = 'Workout';

/** The day of a program a planned workout is. */
export const programDay = ({ mesocycle, slot, isDeload }: Omit<Planned, 'plan'>): ProgramDay => ({
  mesocycleId: mesocycle.id, microcycle: slot.cycleIndex + 1, isDeload,
});

/** Starts a workout and opens the tracker. With one under way it first asks which to keep. */
export function useStartWorkout() {
  const { uid, profile, live } = useUserData();
  const underWay = useTracker()?.session.workoutTemplateId;
  const isStarting = useRef(false);
  const open = () => router.push('/workout');

  const begin = async (make: (planning: Planning, making: Making) => WorkoutSession) => {
    if (isStarting.current) return;
    isStarting.current = true;
    try {
      const [own, sessions, settings, gyms] = await Promise.all([
        whenRead(live, sources.exercises(uid)),
        whenRead(live, sources.sessions(uid)),
        whenRead(live, sources.workoutSettings(uid)),
        whenRead(live, sources.gyms(uid)),
      ]);
      const planning: Planning = {
        library: exerciseLibrary(own), sessions, gyms, favoriteGymId: profile.submittedFavouriteGymProfileId,
        settings: settings ?? { ...workoutSettings.defaults, authorId: uid },
        unitsFor: (exerciseId) => chosenUnits.of(uid, exerciseId, defaultUnits(profile)),
      };
      const session = make(planning, { uid, now: new Date(), newId });
      activeWorkout.set(
        uid,
        begun(session, {
          uid, settings: planning.settings, unitsFor: planning.unitsFor, library: new Map(planning.library.map((exercise) => [exercise.id, exercise])),
          gym: gymFor(session, planning), restOverrides: {},
        }),
      );
      track('Workout_Started', { from_template: session.workoutTemplateId !== undefined, from_plan: session.mesocycleId !== undefined });
      open();
    } catch (error) {
      reportError('Could not start a workout', error);
      tellFailure(t('startFailedTitle'), t('startFailedMessage'));
    } finally {
      isStarting.current = false;
    }
  };

  const start = (make: (planning: Planning, making: Making) => WorkoutSession) => {
    if (!activeWorkout.read(uid)) return void begin(make);
    Alert.alert(t('trackerActiveTitle'), t('trackerActiveMessage'), [
      { text: t('trackerResumeButton'), onPress: open, isPreferred: true },
      { text: t('trackerReplaceButton'), style: 'destructive', onPress: () => void begin(make) },
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };

  return {
    /** Whether this is the workout under way, which starting it then goes back to. */
    isUnderWay: (plan: WorkoutTemplate) => underWay === plan.workoutId,
    startPlan(plan: WorkoutTemplate, day?: ProgramDay) {
      if (activeWorkout.read(uid)?.session.workoutTemplateId === plan.workoutId) return open();
      start((planning, making) => plannedSession(plan, planning, making, day));
    },
    startEmpty: () => start((_, making) => emptySession(emptyName, making)),
  };
}
