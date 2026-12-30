import { useCallback, useEffect, useMemo, useState } from 'react';
import { AppState } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { paths } from '@/data/sources';
import { type DocumentStore, reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

import { healthUuid } from './imports';
import { type HealthSync, type Imported, healthSync, importedScopes } from './sync';

/** One for each store and account, so that two screens don't import the same days at once. */
const syncs = new WeakMap<DocumentStore, { uid: string; sync: HealthSync }>();

export function useHealthSync(): HealthSync {
  const { uid, profile, store } = useUserData();
  const { health } = useSession();
  const since = profile.creationDate?.getTime();
  return useMemo(() => {
    const kept = syncs.get(store);
    if (kept?.uid === uid) return kept.sync;
    const sync = healthSync({ health, store, uid, since: since === undefined ? undefined : new Date(since), now: () => new Date(), report: reportError });
    syncs.set(store, { uid, sync });
    return sync;
  }, [health, store, uid, since]);
}

/** Brings in what is new in Apple Health as the app opens and on each return to it. It draws nothing. */
export function HealthKeeper() {
  const { refresh } = useHealthSync();
  useEffect(() => {
    const all = () => importedScopes.forEach((scope) => void refresh(scope));
    all();
    const watching = AppState.addEventListener('change', (state) => state === 'active' && all());
    return () => watching.remove();
  }, [refresh]);
  return null;
}

/** Asks for `scope` and imports it once, the first time the screen `isHere`. Answers whether that is done. */
export function useHealthImport(scope: Imported | undefined, isHere = true): boolean {
  const { connect } = useHealthSync();
  const [isDone, setIsDone] = useState(false);
  useEffect(() => {
    if (scope && isHere) void connect(scope).then(() => setIsDone(true));
  }, [scope, isHere, connect]);
  return isDone;
}

/**
 * Connects from a button. The system asks only once and never says that it was refused, so when no steps
 * come in, the user is told where to allow them.
 */
export function useConnectSteps() {
  const { uid, store } = useUserData();
  const { connect } = useHealthSync();
  return useCallback(async () => {
    await connect('steps');
    const entries = await store.readAll({ collection: paths.steps(uid), where: [['author_id', '==', uid]] }).catch(() => undefined);
    if (entries?.length === 0) tellFailure(t('healthAccessFailedApple'), t('healthAllowStepsApple'));
  }, [connect, store, uid]);
}

/** Saves a weigh-in to Apple Health, and answers its id there for the entry. Never keeps the entry from being saved. */
export function useSaveWeight() {
  const { health } = useSession();
  return useCallback(
    async (kilograms: number, date: Date): Promise<string | undefined> => {
      if (!health.isAvailable()) return undefined;
      try {
        await health.ask('body');
        return healthUuid(await health.saveWeight(kilograms, date));
      } catch (error) {
        reportError('Could not save a weigh-in to Apple Health', error);
        return undefined;
      }
    },
    [health],
  );
}
