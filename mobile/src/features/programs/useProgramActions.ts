import * as Haptics from 'expo-haptics';
import { useRef } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { type Change, applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { reportError } from '@/data/store';
import { prebuiltWorkouts } from '@/features/library/prebuilt';
import { t } from '@/l10n';
import type { Macrocycle, Mesocycle, WorkoutTemplate } from '@/models/training';

import { type MacrocycleDraft, laidOut, startOf } from './macrocycleDesign';
import type { Slot } from './schedule';
import { usePrograms } from './usePrograms';
import {
  type Program, activating, deletingMacrocycle, deletingMesocycle, freeName, repeating, savingCopy, savingMacrocycle, savingMesocycle, skipping, startingMacrocycle, startingPrebuilt,
  tickingRest,
} from './writes';

/** What can be done to the user's programs. Each says so if it can't be saved on the device, and answers whether it was. */
export function useProgramActions() {
  const { uid, profile, store } = useUserData();
  const { status, sessions, mesocycles, macrocycles, active, current } = usePrograms();
  const isSaving = useRef(false);

  const apply = async (failure: string, changes: (program: Program) => Change[]): Promise<boolean> => {
    // Until everything is read, what to write can't be worked out. A second tap must not start two.
    if (status !== 'ready' || isSaving.current) return false;
    isSaving.current = true;
    try {
      await applyChanges(store, changes({ profile, sessions, mesocycles, macrocycles, now: new Date(), newId }));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      return true;
    } catch (error) {
      reportError('Could not change a program', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      Alert.alert(failure, t('programTryAgain'));
      return false;
    } finally {
      isSaving.current = false;
    }
  };

  return {
    startPrebuilt: (mesocycle: Mesocycle) => apply(t('programStartFailed'), (program) => startingPrebuilt(mesocycle, program)),
    save: (mesocycle: Mesocycle) => apply(t('programSaveMesocycleFailed'), (program) => [savingMesocycle(mesocycle, program)]),
    activate: (mesocycle: Mesocycle) => apply(t('programActivateFailed'), (program) => activating(mesocycle, program)),
    saveMacrocycle: (draft: MacrocycleDraft, opened: Macrocycle | undefined) =>
      apply(t('programSaveFailed'), (program) => savingMacrocycle(laidOut(draft, opened, program), program)),
    /** Asks first when another is being followed, or this one starts over. */
    async startMacrocycle(draft: MacrocycleDraft, opened: Macrocycle | undefined) {
      if (current?.status === 'active') {
        const isAgain = current.id === opened?.id;
        const title = t(isAgain ? 'programRestartNamed' : 'programReplaceNamed', { name: current.name });
        if (!(await confirmed(title, t('programReplaceMessage'), t(isAgain ? 'programRestartMacrocycle' : 'programStartMacrocycle')))) return false;
      }
      return apply(t('programSaveFailed'), (program) => {
        const { index, microcycle } = startOf(draft, program.mesocycles);
        return startingMacrocycle(laidOut(draft, opened, program), { mesocycle: index, microcycle }, program);
      });
    },
    async deleteMacrocycle(macrocycle: Macrocycle) {
      if (!(await confirmed(t('programDeleteNamed', { name: macrocycle.name }), t('programDeleteMacrocycleMessage'), t('programDelete')))) return false;
      return apply(t('programDeleteFailed'), () => deletingMacrocycle(macrocycle, uid));
    },
    repeat: () => apply(t('programRepeatFailed'), (program) => (current ? repeating(current, program) : [])),
    async skip(slot: Slot) {
      if (!active || !(await confirmed(t('programSkipNamed', { name: slot.dayPlan.name }), t('programSkipMessage'), t('programSkip')))) return false;
      return apply(t('programSkipFailed'), (program) => skipping(slot, active, program));
    },
    tickRest: (slot: Slot, mesocycleId: string) => apply(t('programRestFailed'), (program) => tickingRest(slot, mesocycleId, program)),
    async deleteMesocycle(mesocycle: Mesocycle) {
      const { name } = mesocycle;
      const message = mesocycle.id === active?.id ? t('programDeleteActiveNamedMessage', { name }) : t('programDeleteNamedMessage', { name });
      if (!(await confirmed(t('programDeleteMesocycle'), message, t('programDelete')))) return false;
      return apply(t('programDeleteFailed'), () => deletingMesocycle(mesocycle, uid));
    },
    async saveCopy(day: WorkoutTemplate, own: readonly WorkoutTemplate[]) {
      const name = freeName(day.name, [...prebuiltWorkouts(), ...own], (taken) => t('programCopyName', { name: taken }));
      if (await apply(t('programCopyFailed'), ({ now }) => savingCopy(day, name, { uid, now, newId }))) Alert.alert(t('programCopySaved', { name }));
    },
  };
}
