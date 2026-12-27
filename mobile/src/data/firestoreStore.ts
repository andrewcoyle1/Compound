import {
  type Firestore, Timestamp, arrayUnion, collection, collectionGroup, deleteDoc, deleteField, doc, getDocFromServer, limit, onSnapshot, orderBy, query, serverTimestamp, setDoc, updateDoc, where,
} from '@react-native-firebase/firestore';

import type { Stored } from '@/models/codec';

import { type DocumentStore, type Query, type ReportError, emptyListIfMissing, removed, reportError, serverTime, writeLocally } from './store';

function convert(value: unknown, change: (value: unknown) => unknown): unknown {
  const changed = change(value);
  if (changed !== value) return changed;
  if (Array.isArray(value)) return value.map((element) => convert(element, change));
  if (typeof value !== 'object' || value === null || value instanceof Date) return value;
  return Object.fromEntries(Object.entries(value).map(([key, element]) => [key, convert(element, change)]));
}

/** Timestamps to dates, to the millisecond, which is the contract's precision. */
export const fromFirestore = (data: Stored) =>
  convert(data, (value) => (value instanceof Timestamp ? new Date(Math.round(value.toMillis())) : value)) as Stored;

/** Dates go in as they are: Firestore stores one as a Timestamp. */
export const toFirestore = (stored: Stored) =>
  Object.fromEntries(
    Object.entries(stored).map(([key, value]) => [key, value === removed ? deleteField() : value === emptyListIfMissing ? arrayUnion() : value === serverTime ? serverTimestamp() : value]),
  );

function toQuery(firestore: Firestore, { collection: name, isGroup, where: filters = [], newestFirstBy, limit: most }: Query) {
  return query(
    isGroup ? collectionGroup(firestore, name) : collection(firestore, name),
    ...filters.map(([field, operator, value]) => where(field, operator, value)),
    ...(newestFirstBy ? [orderBy(newestFirstBy, 'desc')] : []),
    ...(most ? [limit(most)] : []),
  );
}

export function firestoreStore(firestore: Firestore, report: ReportError = reportError): DocumentStore {
  return {
    watch: (path, onChange, onError) =>
      onSnapshot(doc(firestore, path), {
        next: (snapshot) => {
          const data = snapshot.data();
          onChange(data && fromFirestore(data as Stored));
        },
        error: onError,
      }),
    watchAll: (which, onChange, onError) =>
      onSnapshot(toQuery(firestore, which), {
        next: (snapshot) => onChange(snapshot.docs.map((document) => ({ path: document.ref.path, data: fromFirestore(document.data() as Stored) }))),
        error: onError,
      }),
    async readFromServer(path) {
      const data = (await getDocFromServer(doc(firestore, path))).data();
      return data && fromFirestore(data as Stored);
    },
    settled: (path) =>
      new Promise((resolve, reject) => {
        const stop = onSnapshot(doc(firestore, path), { includeMetadataChanges: true }, {
          next: (snapshot) => {
            if (snapshot.metadata.hasPendingWrites || snapshot.metadata.fromCache) return;
            stop();
            resolve(snapshot.exists());
          },
          error: reject,
        });
      }),
    merge: (path, stored) => writeLocally(path, () => setDoc(doc(firestore, path), toFirestore(stored), { merge: true }), report),
    update: (path, stored) => writeLocally(path, () => updateDoc(doc(firestore, path), toFirestore(stored)), report),
    delete: (path) => writeLocally(path, () => deleteDoc(doc(firestore, path)), report),
  };
}
