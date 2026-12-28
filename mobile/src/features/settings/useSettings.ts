import { useLive, useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { reportError } from '@/data/store';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

import { type SettingsDocument, settingsWrite } from './documents';

/** Says that a change wasn't saved. The screen already shows what is stored. */
export function saveFailed(error: unknown) {
  reportError('Could not save settings', error);
  tellFailure(t('workoutSettingsSaveFailed'));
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
      track('Settings_Changed', { settings: String(document.defaults['id' as never]), field: Object.keys(change).join() });
      store.merge(document.path(uid), settingsWrite(document, uid, current, change)).catch(saveFailed);
    },
  };
}
