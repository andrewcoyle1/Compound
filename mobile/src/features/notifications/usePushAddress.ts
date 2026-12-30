import { useEffect, useRef } from 'react';

import type { Notifier, PushAddress } from '@/data/notifier';
import { paths } from '@/data/sources';
import { type DocumentStore, reportError } from '@/data/store';
import type { Session } from '@/features/auth/session';
import { privateUserSettings } from '@/models/user';

import { links } from './links';
import { habitKinds } from './reminders';

const { keys } = privateUserSettings;
const report = (error: unknown) => reportError('Could not change the notifications', error);

/** Keeps the user's push token, and the time zone the streak reminder goes by, in their private settings. Signing out leaves nothing of theirs on the device. */
export function usePushAddress(session: Session, { store, notifier, pushAddress }: { store: DocumentStore; notifier: Notifier; pushAddress: PushAddress }) {
  const uid = session.status === 'signedOut' ? undefined : session.user.uid;
  const isReady = session.status === 'ready';
  const last = useRef<string>(undefined);
  const retiring = useRef<Promise<void>>(Promise.resolve());

  useEffect(() => {
    const previous = last.current;
    last.current = uid;
    if (!previous || previous === uid) return;
    links.clear();
    for (const kind of habitKinds) notifier.withdraw(kind).catch(report);
    retiring.current = pushAddress.retire().catch(report);
  }, [uid, notifier, pushAddress]);

  useEffect(() => {
    if (!uid || !isReady) return;
    let stop: (() => void) | undefined;
    let isOver = false;
    // The last account's token goes first, so this one gets its own.
    void retiring.current.then(() => {
      if (isOver) return;
      stop = pushAddress.watch((token) => {
        const { timeZone } = Intl.DateTimeFormat().resolvedOptions();
        store.merge(paths.privateSettings(uid), { [keys.fcmToken]: token, [keys.timezone]: timeZone }).catch(report);
      }, report);
    });
    return () => {
      isOver = true;
      stop?.();
    };
  }, [uid, isReady, store, pushAddress]);
}
