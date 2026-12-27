import * as Haptics from 'expo-haptics';
import { useMemo, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { deviceStore } from '@/data/deviceStore';
import { useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { planSaved } from '@/features/nutrition/dietPlan';
import { useTargetLogs } from '@/features/nutrition/useTargetLogs';
import { dueCheckIn } from '@/features/today/day';
import { t } from '@/l10n';
import { useNow } from '@/useNow';

import { breakEnded, weekRecorded } from './checkIn';
import { acceptedPlan, targetOf } from './target';

/** The suggestion last waved away, kept on this device under the older apps' name. */
export const dismissedKey = (uid: string) => `dismissedTargetProposalKcal.${uid}`;

type Failure = 'checkInSaveFailed' | 'checkInLogWeightFailed' | 'checkInCompleteFailed' | 'checkInSkipFailed' | 'nutritionOverviewUpdateFailed';

const events: Record<Failure, string> = {
  checkInSaveFailed: 'CheckInView_SaveAnswer', checkInLogWeightFailed: 'CheckInView_LogWeight', checkInCompleteFailed: 'CheckInView_Complete',
  checkInSkipFailed: 'NutritionOverviewView_CheckIn_Skip', nutritionOverviewUpdateFailed: 'NutritionOverviewView_Proposal_Accept',
};

/** Saves what the check-in and its cards decide, and says when that fails. A second tap can't start a second save. */
export function useCheckInActions() {
  const { uid, store } = useUserData();
  const isSaving = useRef(false);

  const save = async (failure: Failure, changes: readonly Change[]): Promise<boolean> => {
    if (isSaving.current) return false;
    isSaving.current = true;
    try {
      await applyChanges(store, changes);
      track(`${events[failure]}_Success`);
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
  const { hasFailed, logs } = useTargetLogs();
  const record = useLive(sources.checkInRecord(uid));
  const [dismissedKcal, setDismissedKcal] = useState(() => Number(deviceStore.get(dismissedKey(uid)) ?? NaN));
  const { save } = useCheckInActions();

  const today = dayKeyOf(now);
  const read = useMemo(() => {
    if (!logs || record.status === 'loading') return undefined;
    return {
      logs,
      ...targetOf(logs, now, Number.isNaN(dismissedKcal) ? undefined : dismissedKcal),
      // A failed read must not offer a check-in that may be done already.
      dueWeek: record.status === 'ready' ? dueCheckIn({ settings: logs.strategy, record: record.value, pause: logs.pause, dietPlan: logs.dietPlan }, now) : undefined,
    };
    // `today` stands for `now`: every figure is by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [logs, record, dismissedKcal, today]);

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
      const plan = acceptedPlan({ plan: read.logs.dietPlan, profile, proposal: read.proposal, goal: read.logs.goal, mesocycle: read.logs.mesocycle }, new Date());
      if (!(await save('nutritionOverviewUpdateFailed', [planSaved(uid, plan)]))) return false;
      deviceStore.remove(dismissedKey(uid));
      setDismissedKcal(NaN);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      return true;
    },
    /** Keeps the same suggestion from coming back tomorrow. */
    dismiss: () => {
      if (!read?.proposal) return;
      track('NutritionOverviewView_Proposal_Dismiss');
      deviceStore.set(dismissedKey(uid), String(read.proposal.proposedTargetKcal));
      setDismissedKcal(read.proposal.proposedTargetKcal);
    },
  };
}
