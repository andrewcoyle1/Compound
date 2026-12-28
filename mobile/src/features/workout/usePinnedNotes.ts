import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { paths, sources } from '@/data/sources';
import { removed, reportError } from '@/data/store';
import { t } from '@/l10n';
import { exerciseSettings } from '@/models/training';
import { tellFailure } from '@/tellFailure';

/** The note the user keeps for each exercise wherever they do it, by its id in the library, and how one is changed. */
export function usePinnedNotes() {
  const { uid, store } = useUserData();
  const kept = valueOf(useLive(sources.exerciseSettings(uid))) ?? [];
  const pin = (exerciseId: string, note: string) => {
    const { keys } = exerciseSettings;
    const stored = { ...exerciseSettings.encode({ id: exerciseId, authorId: uid, note: note || undefined, restDurationOverride: undefined }), ...(note ? {} : { [keys.note]: removed }) };
    store.merge(`${paths.exerciseSettings(uid)}/${exerciseId}`, stored).catch((error: unknown) => {
      reportError('Could not save a note', error);
      tellFailure(t('trackerNoteSaveFailed'));
    });
  };
  return { pinnedNotes: Object.fromEntries(kept.map(({ id, note }) => [id, note])), pin };
}
