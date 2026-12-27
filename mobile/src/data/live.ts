import type { Codec, Model, Value } from '@/models/codec';

import { type DocumentStore, type Query, type ReportError, type Stop, reportError, watchModel, watchModels } from './store';

/** What a screen has of something it follows. `failed` keeps no value: the server refused the read. */
export type Live<T> = { status: 'loading' } | { status: 'ready'; value: T } | { status: 'failed' };

/** Something to follow. Two sources with one `key` are the same, and share a listener. */
export type Source<T> = {
  key: string;
  watch: (store: DocumentStore, onChange: (value: T) => void, onError: (error: unknown) => void, report: ReportError) => Stop;
};

/** One document, or `undefined` when it isn't there or can't be read. */
export const documentSource = <C extends Codec<any>>(path: string, model: C): Source<Value<C> | undefined> => ({
  key: path,
  watch: (store, onChange, onError, report) => watchModel(store, path, model, onChange, onError, report),
});

/** Every readable document of a query, put in order by `arrange`. */
export const querySource = <M extends Model<any, any>>(
  query: Query,
  model: M,
  arrange: (values: Value<M>[]) => Value<M>[] = (values) => values,
): Source<Value<M>[]> => ({
  key: JSON.stringify(query),
  watch: (store, onChange, onError, report) => watchModels(store, query, model, (values) => onChange(arrange(values)), onError, report),
});

/** The lists of several sources as one, once every one is read. */
export const joinedSource = <T>(sources: readonly Source<T[]>[]): Source<T[]> => ({
  key: sources.map(({ key }) => key).join(),
  watch(store, onChange, onError, report) {
    const lists: (T[] | undefined)[] = sources.map(() => undefined);
    const stops = sources.map((source, index) =>
      source.watch(
        store,
        (list) => {
          lists[index] = list;
          if (lists.every((one) => one !== undefined)) onChange(lists.flatMap((one) => one ?? []));
        },
        onError,
        report,
      ),
    );
    return () => stops.forEach((stop) => stop());
  },
});

/** A list that needs no read, such as the sessions of nobody. */
export const nothing = <T>(key: string): Source<T[]> => ({
  key: `nothing:${key}`,
  watch: (_store, onChange) => {
    onChange([]);
    return () => undefined;
  },
});

const loading = { status: 'loading' } as const;

type Entry = { source: Source<any>; current: Live<any>; stop: Stop; listeners: Set<() => void> };

export type LiveData = {
  read<T>(source: Source<T>): Live<T>;
  subscribe(source: Source<unknown>, listener: () => void): Stop;
  /** Asks again for everything that failed. */
  retry(): void;
  stop(): void;
};

/**
 * What the signed-in user's screens follow. A source is read once however many screens show it, and
 * stays read until sign-out, so moving between tabs never shows a wait for what is already here.
 */
export function liveData(store: DocumentStore, report: ReportError = reportError): LiveData {
  const entries = new Map<string, Entry>();

  const start = (entry: Entry) => {
    const show = (next: Live<unknown>) => {
      entry.current = next;
      entry.listeners.forEach((listener) => listener());
    };
    entry.stop = entry.source.watch(
      store,
      (value) => show({ status: 'ready', value }),
      (error) => {
        report(`Could not follow ${entry.source.key}`, error);
        show({ status: 'failed' });
      },
      report,
    );
  };

  return {
    read: (source) => entries.get(source.key)?.current ?? loading,
    subscribe(source, listener) {
      let entry = entries.get(source.key);
      if (!entry) {
        entry = { source, current: loading, stop: () => undefined, listeners: new Set() };
        entries.set(source.key, entry);
        entry.listeners.add(listener);
        start(entry);
      }
      const { listeners } = entry;
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    retry() {
      for (const entry of entries.values()) {
        if (entry.current.status !== 'failed') continue;
        entry.stop();
        entry.current = loading;
        entry.listeners.forEach((listener) => listener());
        start(entry);
      }
    },
    stop() {
      entries.forEach((entry) => entry.stop());
      entries.clear();
    },
  };
}

/** `source` once it is read, for something done at a tap. Rejects when it can't be. */
export const whenRead = <T>(live: LiveData, source: Source<T>): Promise<T> =>
  new Promise((resolve, reject) => {
    let stop: Stop | undefined;
    const settle = () => {
      const current = live.read(source);
      if (current.status === 'loading') return;
      stop?.();
      if (current.status === 'ready') resolve(current.value);
      else reject(new Error(`Could not read ${source.key}`));
    };
    stop = live.subscribe(source, settle);
    settle();
  });
