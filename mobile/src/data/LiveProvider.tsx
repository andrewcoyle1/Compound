import { type ReactNode, createContext, use, useCallback, useEffect, useMemo, useState, useSyncExternalStore } from 'react';

import type { User } from '@/models/user';

import { type Live, type LiveData, type Source, liveData } from './live';
import { type DocumentStore, reportError } from './store';

type UserData = { uid: string; profile: User; store: DocumentStore; live: LiveData };
const UserDataContext = createContext<UserData | undefined>(undefined);

/**
 * The signed-in user's data, for every screen inside. It is given nothing while nobody is signed in,
 * and then keeps the last user's profile for the moment their screens take to leave.
 */
export function LiveProvider({ user, store, children }: { user: { uid: string; profile: User } | undefined; store: DocumentStore; children: ReactNode }) {
  const [last, setLast] = useState(user);
  if (user && (user.uid !== last?.uid || user.profile !== last.profile)) setLast(user);

  const uid = user?.uid;
  // By user as well as store: one user's listeners must not outlive their sign-out.
  const live = useMemo(() => ({ uid, data: liveData(store) }), [uid, store]);
  useEffect(() => () => live.data.stop(), [live]);

  const shown = user ?? last;
  const value = useMemo(() => shown && { uid: shown.uid, profile: shown.profile, store, live: live.data }, [shown?.uid, shown?.profile, store, live]);
  return <UserDataContext value={value}>{children}</UserDataContext>;
}

export function useUserData(): UserData {
  const value = use(UserDataContext);
  if (!value) throw new Error('useUserData needs a LiveProvider');
  return value;
}

/** Follows `source` while the screen is shown, and shows it at once when it has been read before. */
export function useLive<T>(source: Source<T>): Live<T> {
  const { live } = useUserData();
  // The key stands for the source, which screens make anew on each render.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const subscribe = useCallback((listener: () => void) => live.subscribe(source, listener), [live, source.key]);
  return useSyncExternalStore(subscribe, () => live.read(source));
}

/**
 * Follows `source` only while the screen that shows it is there: for one person's page, or one workout's
 * comments, of which there is no end. `retry` asks again after a failure.
 */
export function useWhileShown<T>(source: Source<T>): Live<T> & { retry: () => void } {
  const { store } = useUserData();
  const [attempt, setAttempt] = useState(0);
  const key = `${attempt}:${source.key}`;
  const [seen, setSeen] = useState<{ key: string; live: Live<T> }>();
  useEffect(
    () =>
      source.watch(
        store,
        (value) => setSeen({ key, live: { status: 'ready', value } }),
        (error) => {
          reportError(`Could not follow ${source.key}`, error);
          setSeen({ key, live: { status: 'failed' } });
        },
        reportError,
      ),
    // The key stands for the source, which screens make anew on each render.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [store, key],
  );
  const live: Live<T> = seen?.key === key ? seen.live : { status: 'loading' };
  return { ...live, retry: () => setAttempt((count) => count + 1) };
}

/** The value once read; `undefined` until then, or if it can't be. For what a screen can do without. */
export function valueOf<T>(live: Live<T>): T | undefined {
  return live.status === 'ready' ? live.value : undefined;
}

/** Where a screen stands that can't do without any of these. */
export const statusOf = (...needed: Live<unknown>[]): Live<unknown>['status'] =>
  (['failed', 'loading'] as const).find((status) => needed.some((live) => live.status === status)) ?? 'ready';
