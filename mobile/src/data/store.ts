import type { Model, Stored, Value } from '@/models/codec';

/** In an update, removes the field. */
export const removed = Symbol('removed');

export type Stop = () => void;
export type ReportError = (context: string, error: unknown) => void;

/**
 * The documents the app reads and writes: Firestore, or memory in tests and the sample build.
 * Values are as the models encode them, with dates as `Date`.
 */
export interface DocumentStore {
  /** Calls `onChange` with the document now and after each change; `undefined` when it isn't there. */
  watch(path: string, onChange: (stored: Stored | undefined) => void, onError: (error: unknown) => void): Stop;
  /** Asks the server, never the cache. */
  existsOnServer(path: string): Promise<boolean>;
  /** Merges into the document, so a field this app doesn't know survives. Done once saved on the device. */
  merge(path: string, stored: Stored): Promise<void>;
}

/** Logs what no screen can show. Crash reporting takes this over when it is ported. */
export const reportError: ReportError = (context, error) => console.warn(`${context}:`, error);

/**
 * Starts `write` and resolves once Firestore has it, without waiting for the server
 * (`firestore_writes.dart`; docs/specs/flutter/firestore-contract.md, Policy).
 *
 * Firestore's promises settle only when the server answers, so offline they never would. It applies
 * and queues a write as soon as it starts, so this resolves when the write does or after one turn of
 * the event loop, whichever is first. A write that fails to start rejects; a later failure can only
 * be the server's refusal, and goes to `report`.
 */
export function writeLocally(path: string, write: () => Promise<unknown>, report: ReportError): Promise<void> {
  return new Promise((resolve, reject) => {
    let isStarting = true;
    const timer = setTimeout(() => {
      isStarting = false;
      resolve();
    }, 0);
    const settle = (finish: () => void) => {
      clearTimeout(timer);
      isStarting = false;
      finish();
    };
    const fail = (error: unknown) => (isStarting ? settle(() => reject(error)) : report(`The server refused the write to ${path}`, error));
    try {
      write().then(() => settle(resolve), fail);
    } catch (error) {
      fail(error);
    }
  });
}

/** Watches a document through its model. One that can't be read is reported, and reads as missing. */
export function watchModel<M extends Model<any, any>>(
  store: DocumentStore,
  path: string,
  model: M,
  onChange: (value: Value<M> | undefined) => void,
  onError: (error: unknown) => void,
  report: ReportError = reportError,
): Stop {
  return store.watch(
    path,
    (stored) => {
      let value: Value<M> | undefined;
      try {
        value = stored && model.decode(stored);
      } catch (error) {
        report(`Could not read ${path}`, error);
      }
      onChange(value);
    },
    onError,
  );
}
