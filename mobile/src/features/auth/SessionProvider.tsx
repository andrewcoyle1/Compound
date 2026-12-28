import Constants from 'expo-constants';
import { type ReactNode, createContext, use, useCallback, useEffect, useMemo, useState } from 'react';

import { forgetAnalyticsUser } from '@/data/analytics';
import { deleteProfile, serverPatience, within } from '@/features/account/account';
import { usePushAddress } from '@/features/notifications/usePushAddress';
import { type Premium, useSubscription } from '@/features/paywall/premium';
import { useSignedOutCompanion } from '@/features/siri/useSignedOutCompanion';
import { type Services, createServices } from '@/services';

import { type Session, followSession } from './session';
import { useAbTests } from './useAbTests';
import { useAnalyticsUser } from './useAnalyticsUser';

type SessionContextValue = {
  session: Session;
  auth: Services['auth'];
  store: Services['store'];
  callables: Services['callables'];
  images: Services['images'];
  coach: Services['coach'];
  health: Services['health'];
  strava: Services['strava'];
  purchases: Services['purchases'];
  abTests: Services['abTests'];
  notifier: Services['notifier'];
  companion: Services['companion'];
  premium: Premium;
  retry: () => void;
  /** Deletes the account and all that is in it. False when the user backs out of signing in again. */
  deleteAccount: () => Promise<boolean>;
};
const SessionContext = createContext<SessionContextValue | undefined>(undefined);

export function SessionProvider({ children }: { children: ReactNode }) {
  const [{ auth, store, callables, images, coach, health, strava, purchases, abTests, notifier, companion, pushAddress }] = useState(createServices);
  const [session, setSession] = useState<Session>(() => {
    const user = auth.currentUser();
    return user ? { status: 'loading', user } : { status: 'signedOut' };
  });
  const [retry, setRetry] = useState<() => void>(() => () => undefined);

  useEffect(() => {
    const following = followSession({ auth, store, appVersion: Constants.expoConfig?.version, now: () => new Date(), onChange: setSession });
    setRetry(() => following.retry);
    return following.stop;
  }, [auth, store]);

  useAnalyticsUser(session, abTests);
  useAbTests(abTests);
  usePushAddress(session, { store, notifier, pushAddress });
  useSignedOutCompanion(session, companion);
  const { isPremium, isActive, hasJustSignedIn } = useSubscription(purchases, session);
  const premium = useMemo(() => ({ isPremium, isActive, hasJustSignedIn }), [isPremium, isActive, hasJustSignedIn]);

  const [isDeleting, setIsDeleting] = useState(false);
  const deleteAccount = useCallback(async () => {
    const uid = auth.currentUser()?.uid;
    if (!uid) return false;
    setIsDeleting(true);
    try {
      return await auth.deleteAccount(() => within(serverPatience, deleteProfile(store, uid)).then(forgetAnalyticsUser));
    } finally {
      setIsDeleting(false);
    }
  }, [auth, store]);

  const value = useMemo(
    // The profile goes before the account does, which for once isn't a failure to read it.
    () => ({ session: isDeleting && session.status === 'failed' ? { ...session, status: 'loading' as const } : session, auth, store, callables, images, coach, health, strava, purchases, abTests, notifier, companion, premium, retry, deleteAccount }),
    [session, isDeleting, auth, store, callables, images, coach, health, strava, purchases, abTests, notifier, companion, premium, retry, deleteAccount],
  );
  return <SessionContext value={value}>{children}</SessionContext>;
}

export function useSession(): SessionContextValue {
  const value = use(SessionContext);
  if (!value) throw new Error('useSession needs a SessionProvider');
  return value;
}
