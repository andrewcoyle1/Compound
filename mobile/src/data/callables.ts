import type { DocumentStore } from './store';

export type InviteOutcome = 'following' | 'requested';
export type InviteAcceptance = { inviterId: string; youFollow: InviteOutcome; theyFollow: InviteOutcome };

/** The Cloud Functions the app calls, for what only the server may do. Each needs a connection. */
export interface Callables {
  /** Makes the user and whoever sent the invite follow each other. */
  acceptInvite(code: string): Promise<InviteAcceptance>;
  /** Stops someone from following the user. */
  removeFollower(followerId: string): Promise<void>;
}

/** Why the server refused, as Cloud Functions name it: "not-found" and the like. */
export const refusalOf = (error: unknown): string | undefined => {
  const code = (error as { code?: unknown } | undefined)?.code;
  return typeof code === 'string' ? code.replace(/^functions\//, '') : undefined;
};

/** For the sample build and tests: the inviter in the store follows the user, and is followed. */
export const memoryCallables = (store: DocumentStore, uid: string): Callables => ({
  async acceptInvite(code) {
    const invite = await store.readFromServer(`invites/${code}`);
    if (!invite) throw Object.assign(new Error('No such invite'), { code: 'functions/not-found' });
    if (invite.inviter_id === uid) throw Object.assign(new Error('Your own invite'), { code: 'functions/failed-precondition' });
    return { inviterId: String(invite.inviter_id), youFollow: 'following', theyFollow: 'following' };
  },
  async removeFollower(followerId) {
    const path = `users/${followerId}`;
    const follower = await store.readFromServer(path);
    const ids = Array.isArray(follower?.following_ids) ? follower.following_ids : [];
    await store.update(path, { following_ids: ids.filter((id) => id !== uid) });
  },
});
