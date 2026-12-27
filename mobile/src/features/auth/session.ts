import { type DocumentStore, type ReportError, type Stop, reportError, watchModel } from '@/data/store';
import { type User, user as userModel } from '@/models/user';

import type { Auth, AuthUser } from './auth';

export type Session =
  | { status: 'signedOut' }
  /** `failed` is a profile that couldn't be read, or an account that couldn't be made. */
  | { status: 'loading' | 'failed'; user: AuthUser }
  | { status: 'ready'; user: AuthUser; profile: User };

type SessionOptions = {
  auth: Auth;
  store: DocumentStore;
  appVersion?: string;
  now: () => Date;
  onChange: (session: Session) => void;
  report?: ReportError;
};

export const profilePath = (uid: string) => `users/${uid}`;

/**
 * Follows who is signed in and their profile, making one for a new account (`app_bloc.dart`).
 * A profile that is there but can't be read is never written over.
 */
export function followSession({ auth, store, appVersion, now, onChange, report = reportError }: SessionOptions): { retry: () => void; stop: Stop } {
  let session: Session = { status: 'signedOut' };
  let stopProfile: Stop | undefined;
  /** Raised for each profile watch, so an answer for an earlier one is ignored. */
  let watching = 0;

  const show = (next: Session) => {
    session = next;
    onChange(next);
  };

  const watchProfile = (user: AuthUser) => {
    stopProfile?.();
    const watch = ++watching;
    const isCurrent = () => watch === watching && session.status !== 'signedOut';
    /** The user as last heard, which may have changed since the watch began. */
    const current = () => (session.status === 'signedOut' ? user : session.user);
    const fail = () => isCurrent() && show({ status: 'failed', user: current() });
    let isCreating = false;

    const create = async () => {
      try {
        if (await store.readFromServer(profilePath(user.uid))) return fail();
        if (!isCurrent()) return;
        await store.merge(profilePath(user.uid), userModel.encode(newProfile(current(), now(), appVersion)));
      } catch (error) {
        report('Could not create the account', error);
        fail();
      }
    };

    show({ status: 'loading', user });
    stopProfile = watchModel(
      store,
      profilePath(user.uid),
      userModel,
      (profile) => {
        if (!isCurrent()) return;
        if (profile) return show({ status: 'ready', user: current(), profile });
        // Only a first read can find a new account: one read before has been deleted, or broken.
        if (session.status !== 'loading') return fail();
        if (isCreating) return;
        isCreating = true;
        void create();
      },
      (error) => {
        report('Could not read the profile', error);
        fail();
      },
      report,
    );
  };

  const stopAuth = auth.watch((user) => {
    if (!user) {
      stopProfile?.();
      stopProfile = undefined;
      watching++;
      return show({ status: 'signedOut' });
    }
    // The same account again, refreshed or linked: keep the profile already read.
    if (session.status !== 'signedOut' && session.user.uid === user.uid) return show({ ...session, user });
    watchProfile(user);
  });

  return {
    retry: () => session.status !== 'signedOut' && watchProfile(session.user),
    stop() {
      stopAuth();
      stopProfile?.();
      watching++;
    },
  };
}

function newProfile(user: AuthUser, now: Date, appVersion?: string): User {
  return {
    userId: user.uid,
    email: user.email,
    isAnonymous: user.isAnonymous,
    authProviders: user.providers,
    displayName: user.displayName,
    creationDate: now,
    creationVersion: appVersion,
    lastSignInDate: now,
    didCompleteOnboarding: false,
  };
}
