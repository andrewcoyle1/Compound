import { useEffect, useMemo, useSyncExternalStore } from 'react';
import { Alert, AppState } from 'react-native';

import { deviceStore } from '@/data/deviceStore';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { type DocumentStore, reportError } from '@/data/store';
import { StravaError, type StravaFailure } from '@/data/strava';
import { useSession } from '@/features/auth/SessionProvider';
import { exerciseLibrary } from '@/features/library/exercises';
import { type MessageKey, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import { tellFailure } from '@/tellFailure';

import { type StravaAccount, stravaAccount } from './account';
import { isFirstWorkout, notOnStrava } from './rules';

/** One for each store and account, so that two screens never send the same queue. */
const accounts = new WeakMap<DocumentStore, { uid: string; account: StravaAccount }>();

export function useStrava() {
  const { uid, store } = useUserData();
  const { auth, strava } = useSession();
  const account = useMemo(() => {
    const kept = accounts.get(store);
    if (kept?.uid === uid) return kept.account;
    const made = stravaAccount({
      api: strava, store, device: deviceStore, uid, isSignedIn: () => auth.currentUser()?.uid === uid, now: () => new Date(), newId,
      wait: (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds)), report: reportError,
    });
    accounts.set(store, { uid, account: made });
    return made;
  }, [auth, strava, store, uid]);
  const state = useSyncExternalStore(account.watch, account.state);
  return { account, isAvailable: strava.isAvailable, ...state };
}

/** Asks who is connected as the app opens, and sends what is waiting then and on each return to it. It draws nothing. */
export function StravaKeeper() {
  const { account } = useStrava();
  useEffect(() => {
    void account.refresh();
    const watching = AppState.addEventListener('change', (state) => state === 'active' && void account.sync());
    return () => watching.remove();
  }, [account]);
  return null;
}

/** The finished workouts Strava doesn't have. */
export function useNotOnStrava(): WorkoutSession[] {
  const { uid } = useUserData();
  const { pending } = useStrava();
  const sessions = valueOf(useLive(sources.sessions(uid)));
  const own = valueOf(useLive(sources.exercises(uid)));
  return useMemo(() => (sessions && own ? notOnStrava(sessions, pending, exerciseLibrary(own), uid) : []), [sessions, own, pending, uid]);
}

const words: Partial<Record<StravaFailure, MessageKey>> = {
  missingUploadPermission: 'stravaMissingUploadPermission',
  notConnected: 'stravaNotConnectedError',
  busy: 'stravaBusy',
  processingFailed: 'stravaProcessingFailed',
};

/** Tells the user what went wrong. Closing Strava's page is no failure. */
export function tellStravaFailure(title: 'stravaConnectFailed' | 'stravaDisconnectFailed' | 'stravaUploadFailed', error: unknown) {
  const failure = error instanceof StravaError ? error.failure : 'unavailable';
  if (failure === 'cancelled') return;
  reportError('Strava', error);
  tellFailure(t(title), t((words[failure] ?? 'stravaCheckConnection') as 'stravaCheckConnection'));
}

/** Offers Strava, once, over the first workout the user finishes. Connecting there sends that workout. */
export function useStravaOffer(finished: WorkoutSession | undefined) {
  const { uid } = useUserData();
  const { account, isAvailable, athlete, hasAnswered } = useStrava();
  const sessions = valueOf(useLive(sources.sessions(uid)));
  const isDue = isAvailable && !athlete && !hasAnswered && finished !== undefined && sessions !== undefined && isFirstWorkout(finished, sessions);
  const id = finished?.id;
  useEffect(() => {
    if (!isDue || !id) return;
    const connect = async () => {
      try {
        await account.connect();
        await account.enqueue([id]);
      } catch (error) {
        tellStravaFailure('stravaConnectFailed', error);
      }
    };
    Alert.alert(t('stravaOfferTitle'), t('stravaOfferMessage'), [
      { text: t('stravaNotNow'), style: 'cancel', onPress: account.answerOffer },
      {
        text: t('stravaOfferConnect'),
        isPreferred: true,
        onPress: () => {
          account.answerOffer();
          void connect();
        },
      },
    ]);
  }, [isDue, id, account]);
}
