/** Usernames (`Username` in `social_rules.dart`, and `claimUsername` in `social_repository.dart`). */
import { applyChanges } from '@/data/changes';
import { type DocumentStore, serverTime } from '@/data/store';
import { usernameReservation } from '@/models/user';

import { profileChange } from './profileChange';

export const usernameLength = { min: 3, max: 20 };

/** What was typed as it is stored: without spaces round it or the @ before it, in lower case. */
export const storedUsername = (typed: string) => typed.trim().replace(/^@/, '').toLowerCase();

export type UsernameProblem = 'characters' | 'tooShort' | 'tooLong' | 'edgeDot';

/** What is wrong with a stored username; undefined when nothing is. The Firestore rules check the same. */
export function usernameProblem(username: string): UsernameProblem | undefined {
  if (!/^[a-z0-9_.]*$/.test(username)) return 'characters';
  if (username.length < usernameLength.min) return 'tooShort';
  if (username.length > usernameLength.max) return 'tooLong';
  return username.startsWith('.') || username.endsWith('.') ? 'edgeDot' : undefined;
}

const reservation = (username: string) => `usernames/${username}`;

async function ownerOf(store: DocumentStore, username: string): Promise<unknown> {
  return (await store.readFromServer(reservation(username)))?.[usernameReservation.keys.userId];
}

export async function isUsernameFree(store: DocumentStore, uid: string, username: string): Promise<boolean> {
  const owner = await ownerOf(store, username);
  return owner === undefined || owner === uid;
}

/**
 * Reserves the username and puts it on the profile, or answers false when someone else has it. The
 * rules let a reservation be made but never changed, so of two people asking at once the server
 * keeps one. That makes this the one save that waits for the server. A reservation left by an attempt
 * that got no further is used again.
 */
export async function claimUsername(store: DocumentStore, uid: string, username: string): Promise<boolean> {
  const { userId, dateCreated } = usernameReservation.keys;
  let owner = await ownerOf(store, username);
  if (owner === undefined) {
    await store.merge(reservation(username), { [userId]: uid, [dateCreated]: serverTime });
    await store.settled(reservation(username));
    owner = await ownerOf(store, username);
  }
  if (owner !== uid) return false;
  await applyChanges(store, [profileChange(uid, { username })]);
  return true;
}
