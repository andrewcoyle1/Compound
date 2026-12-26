import type { Stored } from '@/models/codec';

import type { DocumentStore } from './store';

/** A document to merge into, or without `stored` to delete. */
export type Change = { path: string; stored?: Stored };

/** Done once every change is saved on the device. */
export const applyChanges = async (store: DocumentStore, changes: readonly Change[]): Promise<void> => {
  await Promise.all(changes.map(({ path, stored }) => (stored ? store.merge(path, stored) : store.delete(path))));
};
