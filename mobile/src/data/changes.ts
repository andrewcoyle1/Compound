import type { Stored } from '@/models/codec';

import type { DocumentStore } from './store';

/**
 * A document to merge into, or without `stored` to delete. `isUpdate` changes one that is there and never
 * makes it, and replaces a field that is a map rather than merging into it.
 */
export type Change = { path: string; stored?: Stored; isUpdate?: boolean };

/** Done once every change is saved on the device. */
export const applyChanges = async (store: DocumentStore, changes: readonly Change[]): Promise<void> => {
  await Promise.all(changes.map(({ path, stored, isUpdate }) => (!stored ? store.delete(path) : isUpdate ? store.update(path, stored) : store.merge(path, stored))));
};
