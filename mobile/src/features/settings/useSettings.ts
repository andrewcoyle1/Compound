import { Alert } from 'react-native';

import { useLive, useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { t } from '@/l10n';

import { type SettingsDocument, settingsWrite } from './documents';

/** Says that a change wasn't saved. The screen already shows what is stored. */
export function saveFailed(error: unknown) {
  reportError('Could not save settings', error);
  Alert.alert(t('workoutSettingsSaveFailed'));
}

/**
 * Follows one settings document. `settings` is undefined until it is read, and `change` saves at once.
 * After a failed read there is nothing to change, so a screen never offers the defaults in place of
 * what the user chose.
 */
export function useSettings<T extends object>(document: SettingsDocument<T>) {
  const { uid, store } = useUserData();
  const live = useLive(document.source(uid));
  const current = live.status === 'ready' ? live.value : undefined;
  return {
    hasFailed: live.status === 'failed',
    settings: live.status === 'ready' ? (current ?? ({ ...document.defaults, authorId: uid } as T)) : undefined,
    change: (change: Partial<T>) => {
      store.merge(document.path(uid), settingsWrite(document, uid, current, change)).catch(saveFailed);
    },
  };
}
