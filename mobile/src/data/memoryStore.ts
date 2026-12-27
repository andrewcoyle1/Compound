import type { Stored } from '@/models/codec';

import { type DocumentStore, type Query, type StoredDocument, emptyListIfMissing, removed, serverTime } from './store';

/** Whether the document at `path` is in the query's collection and passes its filters. */
function matches(path: string, data: Stored, { collection, isGroup, where = [] }: Query): boolean {
  const parent = path.slice(0, path.lastIndexOf('/'));
  if (isGroup ? parent.split('/').at(-1) !== collection : parent !== collection) return false;
  return where.every(([field, operator, value]) => {
    const stored = data[field];
    if (operator === 'in') return value.some((one) => one === stored);
    return operator === '==' ? stored === value : Array.isArray(stored) && stored.includes(value);
  });
}

function find(documents: Map<string, Stored>, query: Query): StoredDocument[] {
  const found = [...documents].filter(([path, data]) => matches(path, data, query)).map(([path, data]) => ({ path, data }));
  const { newestFirstBy: field, limit } = query;
  if (field) found.sort((a, b) => (b.data[field] as Date).getTime() - (a.data[field] as Date).getTime());
  return found.slice(0, limit);
}

/** Documents held in memory, for tests and the sample build. */
export function memoryStore(initial: Record<string, Stored> = {}): DocumentStore & { documents: Map<string, Stored> } {
  const documents = new Map(Object.entries(initial));
  const watchers = new Set<{ concerns: (path: string) => boolean; notify: () => void }>();
  const watching = (concerns: (path: string) => boolean, notify: () => void) => {
    const watcher = { concerns, notify };
    watchers.add(watcher);
    notify();
    return () => watchers.delete(watcher);
  };
  const tell = (path: string) => watchers.forEach(({ concerns, notify }) => concerns(path) && notify());
  const store: DocumentStore & { documents: Map<string, Stored> } = {
    documents,
    watch: (path, onChange) => watching((changed) => changed === path, () => onChange(documents.get(path))),
    watchAll: (query, onChange) =>
      watching((changed) => matches(changed, {}, { ...query, where: [] }), () => onChange(find(documents, query))),
    readFromServer: async (path) => documents.get(path),
    settled: async (path) => documents.has(path),
    async merge(path, stored) {
      const current = documents.get(path);
      const merged = Object.entries({ ...current, ...stored })
        .filter(([, value]) => value !== removed)
        .map(([key, value]) => [key, value === emptyListIfMissing ? (current?.[key] ?? []) : value === serverTime ? new Date() : value]);
      documents.set(path, Object.fromEntries(merged));
      tell(path);
    },
    async update(path, stored) {
      if (documents.has(path)) await store.merge(path, stored);
    },
    async delete(path) {
      if (documents.delete(path)) tell(path);
    },
  };
  return store;
}
