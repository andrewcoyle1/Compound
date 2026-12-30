import { useEffect, useRef } from 'react';

import { type AbTests, testProperties } from '@/data/abTests';
import { identify, setAnalyticsProperties, track } from '@/data/analytics';

import type { Session } from './session';

/** Says whose events follow. Signing out starts a new visitor, so two people on one phone don't become one. */
export function useAnalyticsUser(session: Session, abTests: AbTests) {
  const user = session.status === 'signedOut' ? undefined : session.user;
  const { uid, isAnonymous, displayName: name, email } = user ?? {};
  const known = useRef<string>(undefined);
  useEffect(() => {
    if (uid === undefined) {
      if (known.current !== undefined) identify(undefined);
    } else {
      identify({ uid, name, email, isAnonymous: isAnonymous ?? false });
      setAnalyticsProperties(testProperties(abTests));
      if (known.current !== uid) track('Auth_Listener_Success', { uauth_is_anonymous: isAnonymous });
    }
    known.current = uid;
  }, [uid, isAnonymous, name, email, abTests]);
}
