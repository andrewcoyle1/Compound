import type { Change } from '@/data/changes';
import { removed } from '@/data/store';
import { type User, user } from '@/models/user';

/** Writes these fields of the user's profile and no others. One given as undefined is cleared. */
export const profileChange = (uid: string, fields: Partial<User>): Change => ({
  path: `users/${uid}`,
  stored: Object.fromEntries(Object.entries(fields).map(([field, value]) => [user.keys[field as keyof User], value ?? removed])),
});
