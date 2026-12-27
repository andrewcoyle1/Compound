import { type Functions, httpsCallable } from '@react-native-firebase/functions';

import type { Callables, InviteOutcome } from './callables';

const isOutcome = (value: unknown): value is InviteOutcome => value === 'following' || value === 'requested';

export const firebaseCallables = (functions: Functions): Callables => ({
  async acceptInvite(code) {
    const { data } = await httpsCallable<{ code: string }, { inviter_id?: unknown; you_follow?: unknown; they_follow?: unknown }>(functions, 'acceptInvite')({ code });
    const { inviter_id: inviterId, you_follow: youFollow, they_follow: theyFollow } = data ?? {};
    if (typeof inviterId !== 'string' || !isOutcome(youFollow) || !isOutcome(theyFollow)) throw new Error('acceptInvite answered something unreadable');
    return { inviterId, youFollow, theyFollow };
  },
  async removeFollower(followerId) {
    await httpsCallable<{ followerId: string }, unknown>(functions, 'removeFollower')({ followerId });
  },
});
