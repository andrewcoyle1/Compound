import * as Haptics from 'expo-haptics';
import { useMemo, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { type Change, applyChanges } from '@/data/changes';
import { deviceStore } from '@/data/deviceStore';
import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { dueCheckIn } from '@/features/today/day';
import { t } from '@/l10n';
import { useNow } from '@/useNow';

import { breakEnded, weekRecorded } from './checkIn';
import { acceptedPlan, planSaved, targetOf } from './target';

/** The suggestion last waved away, kept on this device under the older apps' name. */
const dismissedKey = (uid: string) => `dismissedTargetProposalKcal.${uid}`;

type Failure = 'checkInSaveFailed' | 'checkInLogWeightFailed' | 'checkInCompleteFailed' | 'checkInSkipFailed' | 'nutritionOverviewUpdateFailed';

/** Saves what the check-in and its cards decide, and says when that fails. A second tap can't start a second save. */
export function useCheckInActions() {
  const { uid, store } = useUserData();
  const isSaving = useRef(false);

  const save = async (failure: Failure, changes: readonly Change[]): Promise<boolean> => {
    if (isSaving.current) return false;
    isSaving.current = true;
    try {
      await applyChanges(store, changes);
      return true;
    } catch (error) {
      reportError('Could not save the check-in', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      Alert.alert(t(failure), t('checkInTryAgain'));
      return false;
    } finally {
      isSaving.current = false;
    }
  };
  const saveAndTell = async (failure: Failure, changes: readonly Change[]) => {
    if (await save(failure, changes)) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  };
  return {
    save,
    skip: (week: Date) => saveAndTell('checkInSkipFailed', [weekRecorded(uid, 'lastSkippedWeekStart', week)]),
    endBreak: () => saveAndTell('checkInSaveFailed', [breakEnded(uid, new Date())]),
  };
}

/** The check-in that is due, and whether the calorie target should move, followed live. */
export function useCheckIn() {
  const { uid, profile } = useUserData();
  const now = useNow();
  const meals = useLive(sources.meals(uid));
  const measurements = useLive(sources.measurements(uid));
  const steps = useLive(sources.steps(uid));
  const annotations = useLive(sources.dayAnnotations(uid));
  const strategy = useLive(sources.strategySettings(uid));
  const pause = useLive(sources.loggingBreak(uid));
  const record = useLive(sources.checkInRecord(uid));
  const dietPlan = useLive(sources.dietPlan(uid));
  const goal = useLive(sources.goal(uid, profile.submittedCurrentGoalId));
  const mesocycles = useLive(sources.mesocycles(uid));
  const [dismissedKcal, setDismissedKcal] = useState(() => Number(deviceStore.get(dismissedKey(uid)) ?? NaN));
  const { save } = useCheckInActions();

  const hasFailed = statusOf(meals, measurements) === 'failed';
  // The rest only cost their part, but nothing is worked out while one is still on its way.
  const isLoading = [meals, measurements, steps, annotations, strategy, pause, record, dietPlan, goal, mesocycles].some(({ status }) => status === 'loading');

  const today = dayKeyOf(now);
  const read = useMemo(() => {
    if (hasFailed || isLoading) return undefined;
    const logs = {
      profile,
      meals: valueOf(meals) ?? [],
      measurements: valueOf(measurements) ?? [],
      steps: valueOf(steps) ?? [],
      annotations: valueOf(annotations) ?? [],
      strategy: valueOf(strategy),
      pause: valueOf(pause),
      dietPlan: valueOf(dietPlan),
      goal: valueOf(goal),
    };
    return {
      logs,
      ...targetOf(logs, now, Number.isNaN(dismissedKcal) ? undefined : dismissedKcal),
      // A failed read must not offer a check-in that may be done already.
      dueWeek: record.status === 'ready' ? dueCheckIn({ settings: logs.strategy, record: record.value, pause: logs.pause, dietPlan: logs.dietPlan }, now) : undefined,
    };
    // `today` stands for `now`: every figure is by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [hasFailed, isLoading, profile, meals, measurements, steps, annotations, strategy, pause, record, dietPlan, goal, dismissedKcal, today]);

  return {
    hasFailed,
    logs: read?.logs,
    latest: read?.latest,
    dueWeek: read?.dueWeek,
    isPaused: read?.isPaused ?? false,
    proposal: read?.proposal,
    adherence: read?.adherence,
    /** Moves the plan to the suggested target. */
    accept: async (): Promise<boolean> => {
      if (!read?.proposal || !read.logs.dietPlan) return false;
      const mesocycle = valueOf(mesocycles)?.find(({ id }) => id === profile.submittedActiveMesocycleId);
      const plan = acceptedPlan({ plan: read.logs.dietPlan, profile, proposal: read.proposal, goal: read.logs.goal, mesocycle }, new Date());
      if (!(await save('nutritionOverviewUpdateFailed', [planSaved(uid, plan)]))) return false;
      deviceStore.remove(dismissedKey(uid));
      setDismissedKcal(NaN);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      return true;
    },
    /** Keeps the same suggestion from coming back tomorrow. */
    dismiss: () => {
      if (!read?.proposal) return;
      deviceStore.set(dismissedKey(uid), String(read.proposal.proposedTargetKcal));
      setDismissedKcal(read.proposal.proposedTargetKcal);
    },
  };
}
