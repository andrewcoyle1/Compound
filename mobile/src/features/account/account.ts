/** Saving an account made without signing in, and deleting one (`save_account_cubit.dart`, `delete_account_cubit.dart`). */
import type { Change } from '@/data/changes';
import type { DocumentStore } from '@/data/store';
import type { AuthUser } from '@/features/auth/auth';

import { profileChange } from './profileChange';

/** Tells the profile that its account now has a sign-in. Nothing when the sign-in opened another account instead. */
export function accountSaved(before: AuthUser, after: AuthUser | undefined): Change | undefined {
  if (!after || after.uid !== before.uid || after.isAnonymous) return undefined;
  return profileChange(after.uid, { isAnonymous: false, authProviders: after.providers, ...(after.email ? { email: after.email } : {}) });
}

/** Deletes the profile, whose removal has the server delete the rest, and waits for it: the rules allow this only while the account is there. */
export async function deleteProfile(store: DocumentStore, uid: string): Promise<void> {
  await store.delete(`users/${uid}`);
  if (await store.settled(`users/${uid}`)) throw new Error('The server kept the profile');
}

/** How long to wait for the server where only it can answer, in milliseconds. */
export const serverPatience = 15_000;

/** Gives up on an answer that needs a connection, which Firestore would wait for without end. */
export function within<T>(milliseconds: number, answer: Promise<T>): Promise<T> {
  let timer: ReturnType<typeof setTimeout>;
  const late = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error('No answer from the server')), milliseconds);
  });
  return Promise.race([answer, late]).finally(() => clearTimeout(timer));
}
