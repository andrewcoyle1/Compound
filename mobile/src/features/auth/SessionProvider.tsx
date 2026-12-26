import Constants from 'expo-constants';
import { type ReactNode, createContext, use, useEffect, useMemo, useState } from 'react';

import { type Services, createServices } from '@/services';

import { type Session, followSession } from './session';

type SessionContextValue = { session: Session; auth: Services['auth']; store: Services['store']; retry: () => void };
const SessionContext = createContext<SessionContextValue | undefined>(undefined);

export function SessionProvider({ children }: { children: ReactNode }) {
  const [{ auth, store }] = useState(createServices);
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

  const value = useMemo(() => ({ session, auth, store, retry }), [session, auth, store, retry]);
  return <SessionContext value={value}>{children}</SessionContext>;
}

export function useSession(): SessionContextValue {
  const value = use(SessionContext);
  if (!value) throw new Error('useSession needs a SessionProvider');
  return value;
}
