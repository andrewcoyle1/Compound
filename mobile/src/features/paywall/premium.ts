import { useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';

import { type Purchases, type Subscription, isPremium } from '@/data/purchases';
import { reportError } from '@/data/store';
import type { Session } from '@/features/auth/session';

export type Premium = {
  /** Whether the user is treated as a subscriber. */
  isPremium: boolean;
  /** Whether the store has said that they are one. */
  isActive: boolean;
  /** Whether they signed in since the app opened, rather than being signed in when it did. */
  hasJustSignedIn: boolean;
};

/**
 * Whether the user is held at "Why Subscribe?": not a subscriber, and either just signed in or still
 * setting up. Someone who had finished and was signed in already reaches the tabs, where the coach and
 * Settings offer the plans.
 */
export const needsSubscription = ({ isPremium, hasJustSignedIn }: Premium, isOnboarding: boolean) => !isPremium && (hasJustSignedIn || isOnboarding);

/** Keeps the store account in step with who is signed in, and says what it knows of them. */
export function useSubscription(purchases: Purchases, session: Session): Premium {
  const [subscription, setSubscription] = useState<Subscription>(purchases.subscription);
  useEffect(() => purchases.watch(setSubscription), [purchases]);

  const user = session.status === 'signedOut' ? undefined : session.user;
  const [launchUid] = useState(user?.uid);
  const [hasLeft, setHasLeft] = useState(false);
  if (launchUid !== user?.uid && launchUid !== undefined && !hasLeft) setHasLeft(true);

  const { uid, email } = user ?? {};
  const wasSignedIn = useRef(false);
  useEffect(() => {
    if (!uid) {
      if (wasSignedIn.current) purchases.logOut().catch((error: unknown) => reportError('Could not leave the store account', error));
      wasSignedIn.current = false;
      return;
    }
    wasSignedIn.current = true;
    const logIn = () => purchases.logIn(uid, email).catch((error: unknown) => reportError('Could not ask the store about the user', error));
    void logIn();
    // Offline when it asked, it asks again on coming back.
    const watching = AppState.addEventListener('change', (state) => {
      if (state === 'active' && !purchases.subscription().isKnown) void logIn();
    });
    return () => watching.remove();
  }, [purchases, uid, email]);

  return { isPremium: isPremium(subscription), isActive: subscription.isActive && subscription.isKnown, hasJustSignedIn: uid !== undefined && (uid !== launchUid || hasLeft) };
}
