import * as Haptics from 'expo-haptics';
import { useMemo, useRef } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { deviceStore } from '@/data/deviceStore';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { dismissedKey } from '@/features/checkIn/useCheckIn';
import { expenditureOf } from '@/features/progress/expenditure';
import { t } from '@/l10n';

import { planExpenditure } from './dietPlan';
import { useTargetLogs } from './useTargetLogs';

/** What a new goal or diet plan is worked out from, and the saving of it. */
export function usePlanSaving(failure: 'onboardingUnableToSaveGoal' | 'nutritionOverviewUpdateFailed') {
  const { uid, store } = useUserData();
  const { hasFailed, logs } = useTargetLogs();
  const isSaving = useRef(false);
  const expenditureKcal = useMemo(() => {
    if (!logs) return undefined;
    const { latest, priorKcal } = expenditureOf(logs, new Date());
    return planExpenditure({ latest, priorKcal, plan: logs.dietPlan, isFixed: logs.strategy?.calculationMode === 'fixed' });
  }, [logs]);

  return {
    hasFailed,
    read: logs && expenditureKcal !== undefined ? { logs, expenditureKcal } : undefined,
    /** Saves the changes and forgets a target that was waved away, which was for the plan before. */
    save: async (changes: readonly Change[], onSaved?: () => void) => {
      if (isSaving.current) return;
      isSaving.current = true;
      try {
        await applyChanges(store, changes);
        track(failure === 'onboardingUnableToSaveGoal' ? 'Onboarding_Goal_Save_Success' : 'DietView_SaveDietPlan_Success');
        deviceStore.remove(dismissedKey(uid));
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
        onSaved?.();
      } catch (error) {
        reportError('Could not save the goal or diet plan', error);
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
        Alert.alert(t(failure), t('editorTryAgain'));
      } finally {
        isSaving.current = false;
      }
    },
  };
}
