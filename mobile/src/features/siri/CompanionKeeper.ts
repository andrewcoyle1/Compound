import { useEffect, useRef } from 'react';
import { AppState } from 'react-native';

import { applyChanges } from '@/data/changes';
import { type Answers, Refusal } from '@/data/companion';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { firstWeekday } from '@/day';
import { useSession } from '@/features/auth/SessionProvider';
import { weighInWrites } from '@/features/body/logBody';
import { useSaveWeight } from '@/features/health/useHealth';
import { links } from '@/features/notifications/links';
import { runFor } from '@/features/programs/schedule';
import { usePrograms } from '@/features/programs/usePrograms';
import { widgetSnapshot } from '@/features/widgets/snapshot';
import { activeWorkout } from '@/features/workout/activeWorkout';
import { streakSettings } from '@/features/workout/finish';
import { useStartWorkout } from '@/features/workout/useStartWorkout';
import { t } from '@/l10n';

import { dayOf, startable, quickActions, todayAnswer, weekSentence, weighIn, workoutToDo } from './siri';

/** Keeps the Home Screen widgets up to date, and answers Siri and Shortcuts. It draws nothing. */
export function CompanionKeeper() {
  const { uid, profile, store } = useUserData();
  const { companion, health } = useSession();
  const { status, sessions, active, current } = usePrograms();
  const library = valueOf(useLive(sources.workouts(uid)));
  const entries = valueOf(useLive(sources.measurements(uid)));
  const { startPlan } = useStartWorkout();
  const saveWeight = useSaveWeight();

  const run = active && runFor(active, current, sessions);
  const latest = useRef({ profile, run, sessions, library, entries, startPlan, saveWeight });
  latest.current = { profile, run, sessions, library, entries, startPlan, saveWeight };

  // Reads from the server that failed would leave the widgets empty, and what they had is better.
  const isRead = status === 'ready';
  useEffect(() => {
    if (!isRead) return;
    const write = () =>
      void companion
        .writeWidgets(widgetSnapshot({ ...latest.current, now: new Date(), firstWeekday: firstWeekday() }))
        .catch((error: unknown) => reportError('Could not update the widgets', error));
    write();
    const watching = AppState.addEventListener('change', (state) => state === 'background' && write());
    return () => watching.remove();
  }, [isRead, companion, sessions, active, current, profile]);

  useEffect(() => {
    companion.offerQuickActions(quickActions()).catch((error: unknown) => reportError('Could not offer the quick actions', error));
  }, [companion]);

  const canAnswer = isRead && library !== undefined && entries !== undefined;
  useEffect(() => {
    if (!canAnswer) return;
    const workouts = () => startable(latest.current.library ?? [], latest.current.run);
    const answers: Answers = {
      workouts: async () => ({ workouts: workouts().map(({ workoutId, name }) => ({ id: workoutId, name })) }),
      startWorkout: async ({ id }) => {
        const underWay = activeWorkout.read(uid);
        if (underWay) {
          links.hold({ to: 'workout' });
          return { sentence: t('intentAlreadyInProgress', { name: underWay.session.name }) };
        }
        const plan = workouts().find(({ workoutId }) => workoutId === id);
        if (!plan) throw new Refusal(t('intentWorkoutNotFound'));
        const { startPlan, run, sessions } = latest.current;
        startPlan(plan, dayOf(plan.workoutId, run, sessions, new Date()));
        return { sentence: t('intentStarted', { name: plan.name }) };
      },
      logWeight: async (given) => {
        const { profile, entries, saveWeight } = latest.current;
        const { kilograms, unit, sentence } = weighIn(given, profile.submittedWeightUnitPreference);
        const now = new Date();
        // Asking for access needs the app on the screen, where Siri may be alone.
        const healthKitUuid = health.isAvailable() && (await health.wasAsked('body').catch(() => false)) ? await saveWeight(kilograms, now) : undefined;
        await applyChanges(store, weighInWrites({ id: newId(), uid, date: now, now, entries: entries ?? [], healthKitUuid }, kilograms, unit));
        return { sentence };
      },
      workoutsThisWeek: async () => {
        const { weekSessions, weekGoal } = streakSettings(latest.current.sessions, { profile: latest.current.profile, now: new Date(), firstWeekday: firstWeekday() });
        return { count: weekSessions, sentence: weekSentence(weekSessions, weekGoal) };
      },
      todaysWorkout: async () => todayAnswer(latest.current.run, latest.current.sessions, new Date()),
      quickAction: async ({ type }) => {
        if (type === 'logWeight' || type === 'logMeal') return links.hold({ to: type });
        const { run, sessions, startPlan } = latest.current;
        const now = new Date();
        const plan = activeWorkout.read(uid) ? undefined : workoutToDo(run, sessions, now);
        if (plan) startPlan(plan, dayOf(plan.workoutId, run, sessions, now));
        else links.hold({ to: 'workout' });
      },
      browseRecipes: async () => links.hold({ to: 'recipes' }),
    };
    return companion.answer(answers);
  }, [canAnswer, companion, uid, store, health]);

  return null;
}
