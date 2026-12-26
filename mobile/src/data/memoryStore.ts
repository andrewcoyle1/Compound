import type { Stored } from '@/models/codec';

import { type DocumentStore, removed } from './store';

/** Documents held in memory, for tests and the sample build. */
export function memoryStore(initial: Record<string, Stored> = {}): DocumentStore & { documents: Map<string, Stored> } {
  const documents = new Map(Object.entries(initial));
  const watchers = new Map<string, Set<() => void>>();
  return {
    documents,
    watch(path, onChange) {
      const notify = () => onChange(documents.get(path));
      const watching = watchers.get(path) ?? new Set();
      watchers.set(path, watching.add(notify));
      notify();
      return () => watching.delete(notify);
    },
    existsOnServer: async (path) => documents.has(path),
    async merge(path, stored) {
      const merged = Object.entries({ ...documents.get(path), ...stored }).filter(([, value]) => value !== removed);
      documents.set(path, Object.fromEntries(merged));
      watchers.get(path)?.forEach((notify) => notify());
    },
  };
}
