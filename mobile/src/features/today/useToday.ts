import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useState } from 'react';
import { Alert } from 'react-native';

import { weekStartOf } from '@maths';

import { deviceStore } from '@/data/deviceStore';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { paths, sources } from '@/data/sources';
import { reportError, emptyListIfMissing } from '@/data/store';
import { dayKeyOf, firstWeekday } from '@/day';
import { todaysWorkout } from '@/features/programs/todaysWorkout';
import { t } from '@/l10n';
import { checkInRecord } from '@/models/nutrition';
import { analyticsSettings } from '@/models/user';
import { useNow } from '@/useNow';

import { buildChecklist, socialPulse } from './checklist';
import { type Logs, dayOf, dueCheckIn, hasWeekToReview, proteinGap, remainingStarterSteps, streakOf, trainedToday } from './day';

/** Kept on this device under the Flutter app's names. */
const keys = {
  dayComplete: (uid: string) => `today_day_complete_${uid}`,
  reviewOpened: (uid: string) => `today_weekly_review_opened_${uid}`,
  starterDismissed: (uid: string) => `today_starter_dismissed_${uid}`,
};

/** A value kept on the device that the screen shows. */
function useKept(key: string): [string | undefined, (value: string) => void] {
  const [kept, setKept] = useState(() => ({ key, value: deviceStore.get(key) }));
  if (kept.key !== key) setKept({ key, value: deviceStore.get(key) });
  return [
    kept.value,
    (value) => {
      deviceStore.set(key, value);
      setKept({ key, value });
    },
  ];
}

/** Everything the Today screen shows, followed live. */
export function useToday() {
  const { uid, profile, store, live } = useUserData();
  const now = useNow();
  const sessions = useLive(sources.sessions(uid));
  const meals = useLive(sources.meals(uid));
  const measurements = useLive(sources.measurements(uid));
  const mesocycles = useLive(sources.mesocycles(uid));
  const macrocycles = useLive(sources.macrocycles(uid));
  const dietPlan = useLive(sources.dietPlan(uid));
  const steps = useLive(sources.steps(uid));
  const goal = useLive(sources.goal(uid, profile.submittedCurrentGoalId));
  const analytics = useLive(sources.analyticsSettings(uid));
  const strategy = useLive(sources.strategySettings(uid));
  const record = useLive(sources.checkInRecord(uid));
  const pause = useLive(sources.loggingBreak(uid));
  const following = useLive(sources.following(profile));
  const followingSessions = useLive(sources.followingSessions(profile));

  const [completedDay, setCompletedDay] = useKept(keys.dayComplete(uid));
  const [reviewedWeek, setReviewedWeek] = useKept(keys.reviewOpened(uid));
  const [starterDismissed, setStarterDismissed] = useKept(keys.starterDismissed(uid));

  // What the day can't be shown without. The rest are extras: without one, its part is left out.
  const needed = [sessions, meals, measurements, mesocycles, macrocycles];
  const extras = [dietPlan, steps, goal, analytics, strategy, record, pause];
  const hasFailed = needed.some(({ status }) => status === 'failed');
  // Waits for the extras too, so no item is ticked, or offered, only because something is on its way.
  const isLoading = [...needed, ...extras].some(({ status }) => status === 'loading');

  const today = dayKeyOf(now);
  const minute = Math.floor(now.getTime() / 60_000);
  const shown = useMemo(() => {
    if (hasFailed || isLoading) return undefined;
    const logs: Logs = {
      uid,
      profile,
      sessions: valueOf(sessions) ?? [],
      meals: valueOf(meals) ?? [],
      measurements: valueOf(measurements) ?? [],
      steps: valueOf(steps) ?? [],
      dietPlan: valueOf(dietPlan),
      goal: valueOf(goal),
      analyticsSettings: valueOf(analytics),
    };
    const workout = todaysWorkout(
      { sessions: logs.sessions, mesocycles: valueOf(mesocycles) ?? [], macrocycles: valueOf(macrocycles) ?? [], activeMesocycleId: profile.submittedActiveMesocycleId },
      now,
    );
    const day = dayOf(logs, workout, now);
    const weekday = firstWeekday();
    return {
      workout,
      sessions: logs.sessions,
      items: buildChecklist(day),
      stepGoal: day.steps?.goal,
      proteinGap: proteinGap(day.nutrition, now),
      streak: streakOf(logs, now, weekday),
      // A failed read must not offer a check-in that may be done already.
      checkInWeek:
        record.status === 'ready' ? dueCheckIn({ settings: valueOf(strategy), record: record.value, pause: valueOf(pause), dietPlan: logs.dietPlan }, now) : undefined,
      hasReview: hasWeekToReview(logs, now, weekday),
      starter: remainingStarterSteps(logs, now),
      thisWeek: weekStartOf(today, weekday),
    };
    // `minute` stands for `now`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [hasFailed, isLoading, uid, profile, sessions, meals, measurements, steps, dietPlan, goal, analytics, mesocycles, macrocycles, strategy, record, pause, minute]);

  const pulse = socialPulse(trainedToday(valueOf(following) ?? [], valueOf(followingSessions) ?? [], now));

  const isComplete = shown?.items.every((item) => item.isDone) ?? false;
  useEffect(() => {
    if (!isComplete || completedDay === today) return;
    setCompletedDay(today);
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  }, [isComplete, completedDay, today, setCompletedDay]);

  /** Shown at once: the store tells its listeners before the server knows. */
  const save = async (path: string, fields: Record<string, unknown>, failure: 'todayStepGoalFailed' | 'checkInSkipFailed') => {
    try {
      await store.merge(path, fields);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    } catch (error) {
      reportError(`Could not write ${path}`, error);
      Alert.alert(t(failure));
    }
  };

  return {
    status: hasFailed ? ('failed' as const) : shown ? ('ready' as const) : ('loading' as const),
    ...shown,
    today,
    pulse,
    showsReview: shown?.hasReview === true && reviewedWeek !== shown.thisWeek,
    showsStarter: (shown?.starter.length ?? 0) > 0 && starterDismissed !== 'true',
    retry: () => live.retry(),
    openReview: () => shown && setReviewedWeek(shown.thisWeek),
    dismissStarter: () => setStarterDismissed('true'),
    setStepGoal: (choice: number) => {
      const { keys: stored } = analyticsSettings;
      void save(
        paths.analyticsSettings(uid),
        // The list has to be there for the SwiftUI app to read the document.
        { [stored.id]: 'analytics_settings', [stored.authorId]: uid, [stored.dailyStepGoal]: choice, [stored.hiddenSectionIds]: emptyListIfMissing },
        'todayStepGoalFailed',
      );
    },
    skipCheckIn: () => {
      if (!shown?.checkInWeek) return;
      void save(paths.checkInRecord(uid), checkInRecord.encode({ id: 'check_in_record', authorId: uid, lastSkippedWeekStart: shown.checkInWeek }), 'checkInSkipFailed');
    },
  };
}
