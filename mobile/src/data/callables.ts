import { sampleEstimates, sampleLabel, sampleProduct, sampleSearch } from '@/sample/foodAnswers';

import { paths } from './sources';
import type { DocumentStore } from './store';

export type InviteOutcome = 'following' | 'requested';
export type InviteAcceptance = { inviterId: string; youFollow: InviteOutcome; theyFollow: InviteOutcome };

export type FoodSearch = { query: string; /** Open Food Facts' tag for a country, whose products come first. */ country?: string; language?: string };

/**
 * The Cloud Functions the app calls, for what only the server may do, and Open Food Facts. Each needs
 * a connection. What a food call answers is unchecked: whoever asks reads it.
 */
export interface Callables {
  /** Makes the user and whoever sent the invite follow each other. */
  acceptInvite(code: string): Promise<InviteAcceptance>;
  /** Stops someone from following the user. */
  removeFollower(followerId: string): Promise<void>;
  /** Packaged foods from Open Food Facts. */
  searchFoods(search: FoodSearch): Promise<unknown[]>;
  /** The product with a barcode on Open Food Facts, or undefined when it has none. */
  product(barcode: string): Promise<unknown>;
  /** The foods the AI finds in a meal described in words. */
  describeMeal(description: string): Promise<unknown>;
  /** The foods the AI finds in a photo, a JPEG in base64. */
  analyzeMealPhoto(photo: string): Promise<unknown>;
  /** The food the AI reads in a nutrition label's text. */
  analyzeLabel(text: string): Promise<unknown>;
}

/** Why the server refused, as Cloud Functions name it: "not-found" and the like. */
export const refusalOf = (error: unknown): string | undefined => {
  const code = (error as { code?: unknown } | undefined)?.code;
  return typeof code === 'string' ? code.replace(/^functions\//, '') : undefined;
};

/** For the sample build and tests: the inviter in the store follows the user, and is followed. The food calls always answer the same. */
export const memoryCallables = (store: DocumentStore, uid: string): Callables => ({
  async acceptInvite(code) {
    const invite = await store.readFromServer(`invites/${code}`);
    if (!invite) throw Object.assign(new Error('No such invite'), { code: 'functions/not-found' });
    if (invite.inviter_id === uid) throw Object.assign(new Error('Your own invite'), { code: 'functions/failed-precondition' });
    return { inviterId: String(invite.inviter_id), youFollow: 'following', theyFollow: 'following' };
  },
  async removeFollower(followerId) {
    const path = `${paths.publicProfiles}/${followerId}`;
    const follower = await store.readFromServer(path);
    const ids = Array.isArray(follower?.following_ids) ? follower.following_ids : [];
    await store.update(path, { following_ids: ids.filter((id) => id !== uid) });
  },
  searchFoods: async () => sampleSearch,
  product: async (barcode) => (barcode === sampleProduct.code ? sampleProduct : undefined),
  describeMeal: async () => sampleEstimates,
  analyzeMealPhoto: async () => sampleEstimates,
  analyzeLabel: async () => sampleLabel,
});
