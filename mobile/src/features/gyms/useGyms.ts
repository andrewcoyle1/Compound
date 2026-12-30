import * as Haptics from 'expo-haptics';
import { useCallback, useEffect, useSyncExternalStore } from 'react';
import { AppState } from 'react-native';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import type { LiveData } from '@/data/live';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { paths, sources } from '@/data/sources';
import { type DocumentStore, removed, reportError } from '@/data/store';
import { t } from '@/l10n';
import { type GymProfile, gymProfile } from '@/models/gym';
import { user } from '@/models/user';
import { tellFailure } from '@/tellFailure';

import { gymToSave, newGym } from './gym';
import { type GymEdits, gymEdits } from './gymEdits';

/** One for each signed-in user's data. */
const editors = new WeakMap<LiveData, GymEdits>();

function editsFor(live: LiveData, store: DocumentStore): GymEdits {
  const existing = editors.get(live);
  if (existing) return existing;
  const edits = gymEdits({
    store,
    untitled: () => t('onboardingUntitledGym'),
    onError(error) {
      reportError('Could not save a gym', error);
      tellFailure(t('gymUnableToSave'), t('gymTryAgain'));
    },
  });
  editors.set(live, edits);
  return edits;
}

function useEdits(): GymEdits {
  const { live, store } = useUserData();
  return editsFor(live, store);
}

/** A stored gym with what was just changed in it and is still being saved. */
export function useWithEdits(gym: GymProfile | undefined): GymProfile | undefined {
  const edits = useEdits();
  return useSyncExternalStore(edits.subscribe, () => (gym ? edits.read(gym.id) : undefined)) ?? gym;
}

export type ChangeGym = (change: (gym: GymProfile) => GymProfile) => void;

/** A gym as it is being edited; no `gym` until it is read, or once it is deleted. */
export function useGymEditor(gymId: string): { gym?: GymProfile; isLoading: boolean; change: ChangeGym } {
  const { uid } = useUserData();
  const edits = useEdits();
  const live = useLive(sources.gyms(uid));
  const stored = valueOf(live)?.find(({ id }) => id === gymId);
  const draft = useSyncExternalStore(edits.subscribe, () => edits.read(gymId));
  useEffect(() => {
    if (stored) edits.settle(stored);
  }, [edits, stored, draft]);
  useEffect(() => {
    const watching = AppState.addEventListener('change', (state) => state !== 'active' && void edits.flush());
    return () => watching.remove();
  }, [edits]);
  const change = useCallback<ChangeGym>((edit) => edits.edit(gymId, stored, edit), [edits, gymId, stored]);
  return { gym: draft ?? stored, isLoading: live.status === 'loading' && !draft, change };
}

/** What can be done to the user's gyms from their list. */
export function useGymActions() {
  const { uid, profile, store } = useUserData();
  const edits = useEdits();
  const favoriteKey = user.keys.submittedFavouriteGymProfileId;
  const favoriteId = profile.submittedFavouriteGymProfileId;

  const apply = async (event: string, failure: string, changes: Parameters<typeof applyChanges>[1]): Promise<boolean> => {
    try {
      await applyChanges(store, changes);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track(`GymProfilesView_${event}_Success`);
      return true;
    } catch (error) {
      reportError('Could not change a gym', error);
      tellFailure(failure, t('gymTryAgain'));
      return false;
    }
  };

  return {
    favoriteId,
    /** Starts a gym with everything in it, and answers its id. It is saved with its first change. */
    begin(): string {
      const gym = newGym({ uid, now: new Date(), unit: profile.submittedWeightUnitPreference ?? 'kilograms', stackName: t('onboardingKilogramStack'), newId });
      edits.begin(gym);
      return gym.id;
    },
    favorite: ({ id }: GymProfile) => apply('FavouriteGymProfile', t('gymUnableToFavourite'), [{ path: `users/${uid}`, stored: { [favoriteKey]: id } }]),
    /** Saves a gym as it is being edited, touched or not, and makes it the usual one. */
    async keepAsUsual(gym: GymProfile) {
      const isSaved = await apply('Save', t('gymUnableToSave'), [
        { path: `${paths.gyms(uid)}/${gym.id}`, stored: gymProfile.encode(gymToSave(gym, { now: new Date(), untitled: t('onboardingUntitledGym') })) },
        { path: `users/${uid}`, stored: { [favoriteKey]: gym.id } },
      ]);
      if (isSaved) edits.drop(gym.id);
    },
    /** Asks first. The usual gym stops being it. */
    async remove({ id, name }: GymProfile) {
      if (!(await confirmed(t('gymDeleteProfileTitle'), t('gymDeleteProfileMessage', { name }), t('gymDelete')))) return;
      edits.drop(id);
      await apply('DeleteProfile', t('gymUnableToDelete'), [
        { path: `${paths.gyms(uid)}/${id}` },
        ...(id === favoriteId ? [{ path: `users/${uid}`, stored: { [favoriteKey]: removed } }] : []),
      ]);
    },
  };
}
