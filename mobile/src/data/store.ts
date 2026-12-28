import type { Codec, Model, Stored, Value } from '@/models/codec';

import { recordError } from './analytics';

/** In an update, removes the field. */
export const removed = Symbol('removed');

/** In an update, makes an empty list where there is none and leaves one that is there alone. */
export const emptyListIfMissing = Symbol('emptyListIfMissing');

/** In an update, the time the server saves it. */
export const serverTime = Symbol('serverTime');

/** In an update, adds to a list, or takes from it, whatever else has changed in it since. */
export class ListChange {
  constructor(
    readonly kind: 'add' | 'remove',
    readonly value: string,
  ) {}
}
export const adding = (value: string) => new ListChange('add', value);
export const taking = (value: string) => new ListChange('remove', value);

export type Stop = () => void;
export type ReportError = (context: string, error: unknown) => void;

export type StoredDocument = { path: string; data: Stored };

/** The documents in one collection, or in every collection of that name. */
export type Query = {
  collection: string;
  /** Reads `collection` under every parent, as Firestore's collection groups do. */
  isGroup?: boolean;
  where?: readonly (readonly [field: string, operator: '==' | 'array-contains' | 'starts-with', value: string] | readonly [field: string, operator: 'in', values: readonly string[]])[];
  newestFirstBy?: string;
  limit?: number;
};

/**
 * The documents the app reads and writes: Firestore, or memory in tests and the sample build.
 * Values are as the models encode them, with dates as `Date`.
 */
export interface DocumentStore {
  /** Calls `onChange` with the document now and after each change; `undefined` when it isn't there. */
  watch(path: string, onChange: (stored: Stored | undefined) => void, onError: (error: unknown) => void): Stop;
  /** Calls `onChange` with every matching document now and after each change. */
  watchAll(query: Query, onChange: (documents: StoredDocument[]) => void, onError: (error: unknown) => void): Stop;
  /** Every matching document, once: from the server, or as last seen while offline. */
  readAll(query: Query): Promise<StoredDocument[]>;
  /** Asks the server, never the cache. Undefined when the document isn't there. */
  readFromServer(path: string): Promise<Stored | undefined>;
  /** Once nothing is waiting to be sent for it, whether the server has the document. A write it refused is gone by then. */
  settled(path: string): Promise<boolean>;
  /** Merges into the document, so a field this app doesn't know survives. Done once saved on the device. */
  merge(path: string, stored: Stored): Promise<void>;
  /** Changes a document that is there, and never makes one. Done once saved on the device. */
  update(path: string, stored: Stored): Promise<void>;
  /** Removes the document. Done once removed on the device. */
  delete(path: string): Promise<void>;
}

/** Tells the app's owner of a failure, whether or not a screen shows it. */
export const reportError: ReportError = (context, error) => {
  console.warn(`${context}:`, error);
  recordError(context, error);
};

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

function decode<M extends Codec<any>>(path: string, stored: Stored, model: M, report: ReportError): Value<M> | undefined {
  try {
    return model.decode(stored);
  } catch (error) {
    report(`Could not read ${path}`, error);
    return undefined;
  }
}

/** Each readable document through its model, with its id. One that can't be read is reported and left out. */
export const decodeEach = <M extends Model<any, any>, T>(documents: readonly StoredDocument[], model: M, make: (value: Value<M>, id: string) => T, report: ReportError): T[] =>
  documents.flatMap(({ path, data }) => {
    const value = decode(path, data, model, report);
    return value === undefined ? [] : [make(value, path.split('/').at(-1)!)];
  });

/** Watches a document through its model. One that can't be read is reported, and reads as missing. */
export function watchModel<M extends Codec<any>>(
  store: DocumentStore,
  path: string,
  model: M,
  onChange: (value: Value<M> | undefined) => void,
  onError: (error: unknown) => void,
  report: ReportError = reportError,
): Stop {
  return store.watch(path, (stored) => onChange(stored && decode(path, stored, model, report)), onError);
}

/** Watches a query through its documents' model. One that can't be read is reported and left out, so it never empties the list. */
export function watchModels<M extends Model<any, any>>(
  store: DocumentStore,
  query: Query,
  model: M,
  onChange: (values: Value<M>[]) => void,
  onError: (error: unknown) => void,
  report: ReportError = reportError,
): Stop {
  return store.watchAll(
    query,
    (documents) => onChange(documents.flatMap(({ path, data }) => decode(path, data, model, report) ?? [])),
    onError,
  );
}
