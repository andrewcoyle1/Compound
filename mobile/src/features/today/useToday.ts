import * as Haptics from 'expo-haptics';
import { useEffect, useMemo } from 'react';

import { planDayTarget, sumMacros, weekStartOf } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { paths, sources } from '@/data/sources';
import { reportError, emptyListIfMissing } from '@/data/store';
import { useKept } from '@/data/useKept';
import { dayKeyOf, firstWeekday } from '@/day';
import { scenarioTime } from '@/sample/scenario';
import { todaysWorkout } from '@/features/programs/todaysWorkout';
import { t } from '@/l10n';
import { analyticsSettings } from '@/models/user';
import { useStrava } from '@/features/strava/useStrava';
import { tellFailure } from '@/tellFailure';
import { useNow } from '@/useNow';

import { buildChecklist, socialPulse } from './checklist';
import { type Logs, dayOf, dueCheckIn, hasWeekToReview, isOnBreak, mealMacros, proteinGap, remainingStarterSteps, streakOf, trainedToday } from './day';
import { momentsOf, todaysSession } from './moments';

/** Kept on this device under the Flutter app's names. */
const keys = {
  dayComplete: (uid: string) => `today_day_complete_${uid}`,
  reviewOpened: (uid: string) => `today_weekly_review_opened_${uid}`,
  starterDismissed: (uid: string) => `today_starter_dismissed_${uid}`,
};

/** Everything the Today screen shows, followed live. */
export function useToday() {
  const { uid, profile, store } = useUserData();
  const now = scenarioTime(useNow());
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
  const hasFailed = statusOf(...needed) === 'failed';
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
    const items = buildChecklist(day);
    const starter = remainingStarterSteps(logs, now);
    const moments = momentsOf(
      {
        logs, workout, items,
        // A failed read must not offer a check-in that may be done already.
        checkInWeek:
          record.status === 'ready' ? dueCheckIn({ settings: valueOf(strategy), record: record.value, pause: valueOf(pause), dietPlan: logs.dietPlan }, now) : undefined,
        isOnBreak: isOnBreak(valueOf(pause), now),
        starter: starterDismissed === 'true' ? [] : starter,
      },
      now,
    );
    return {
      workout,
      logs,
      day,
      moments,
      now,
      /** Today's finished workout. */
      session: todaysSession(logs, workout, now),
      isComplete: items.every((item) => item.isDone),
      /** Nothing was ever logged. */
      isNew: (['firstWorkout', 'firstMeal', 'firstWeighIn'] as const).every((step) => starter.includes(step)),
      eaten: sumMacros(logs.meals.filter(({ dayKey }) => dayKey === today).map(mealMacros)),
      target: logs.dietPlan && planDayTarget(logs.dietPlan.days, today),
      proteinGap: proteinGap(day.nutrition, now),
      streak: streakOf(logs, now, weekday),
      hasReview: hasWeekToReview(logs, now, weekday),
      thisWeek: weekStartOf(today, weekday),
    };
    // `minute` stands for `now`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [hasFailed, isLoading, uid, profile, sessions, meals, measurements, steps, dietPlan, goal, analytics, mesocycles, macrocycles, strategy, record, pause, starterDismissed, minute]);

  // A build without Strava leaves its step out.
  const strava = useStrava();
  const offersStrava = strava.isAvailable && !strava.athlete;

  const friends = trainedToday(valueOf(following) ?? [], valueOf(followingSessions) ?? [], now);

  const isComplete = shown?.isComplete ?? false;
  useEffect(() => {
    if (!isComplete || completedDay === today) return;
    setCompletedDay(today);
    track('TodayView_DayComplete');
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  }, [isComplete, completedDay, today, setCompletedDay]);

  /** Shown at once: the store tells its listeners before the server knows. */
  const save = async (path: string, fields: Record<string, unknown>, failure: 'todayStepGoalFailed') => {
    try {
      await store.merge(path, fields);
      track('TodayView_StepGoal_Success');
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    } catch (error) {
      reportError(`Could not write ${path}`, error);
      tellFailure(t(failure));
    }
  };

  return {
    status: hasFailed ? ('failed' as const) : shown ? ('ready' as const) : ('loading' as const),
    shown,
    today,
    /** Who trained today, and the line that says so. */
    friends,
    pulse: socialPulse(friends.map(({ name }) => name)),
    followsNobody: following.status === 'ready' && following.value.length === 0,
    showsReview: shown?.hasReview === true && reviewedWeek !== shown.thisWeek,
    showsStrava: offersStrava && starterDismissed !== 'true',
    openReview: () => shown && setReviewedWeek(shown.thisWeek),
    dismissStarter: () => {
      track('TodayView_Starter_Dismiss');
      setStarterDismissed('true');
    },
    setStepGoal: (choice: number) => {
      const { keys: stored } = analyticsSettings;
      void save(
        paths.analyticsSettings(uid),
        // The list has to be there for the SwiftUI app to read the document.
        { [stored.id]: 'analytics_settings', [stored.authorId]: uid, [stored.dailyStepGoal]: choice, [stored.hiddenSectionIds]: emptyListIfMissing },
        'todayStepGoalFailed',
      );
    },
  };
}
