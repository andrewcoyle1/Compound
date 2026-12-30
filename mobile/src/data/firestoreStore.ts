import {
  type Firestore, Timestamp, arrayRemove, arrayUnion, collection, collectionGroup, deleteDoc, deleteField, doc, getDocFromServer, getDocs, limit, onSnapshot, orderBy, query, serverTimestamp, setDoc, updateDoc, where,
} from '@react-native-firebase/firestore';

import type { Stored } from '@/models/codec';

import { type DocumentStore, ListChange, type Query, type ReportError, emptyListIfMissing, removed, type StoredDocument, reportError, serverTime, writeLocally } from './store';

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

function toField(value: unknown): unknown {
  if (value === removed) return deleteField();
  if (value === emptyListIfMissing) return arrayUnion();
  if (value === serverTime) return serverTimestamp();
  if (value instanceof ListChange) return value.kind === 'add' ? arrayUnion(value.value) : arrayRemove(value.value);
  return value;
}

/** Dates go in as they are: Firestore stores one as a Timestamp. */
export const toFirestore = (stored: Stored) => Object.fromEntries(Object.entries(stored).map(([key, value]) => [key, toField(value)]));

function toQuery(firestore: Firestore, { collection: name, isGroup, where: filters = [], newestFirstBy, limit: most }: Query) {
  return query(
    isGroup ? collectionGroup(firestore, name) : collection(firestore, name),
    ...filters.flatMap(([field, operator, value]) =>
      // The last character of Unicode's private area sorts after any that could follow the prefix.
      operator === 'starts-with' ? [where(field, '>=', value), where(field, '<', `${value}\uf8ff`)] : [where(field, operator, value)],
    ),
    ...(newestFirstBy ? [orderBy(newestFirstBy, 'desc')] : []),
    ...(most ? [limit(most)] : []),
  );
}

const toDocument = (document: { ref: { path: string }; data: () => unknown }): StoredDocument => ({ path: document.ref.path, data: fromFirestore(document.data() as Stored) });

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
      onSnapshot(toQuery(firestore, which), { next: (snapshot) => onChange(snapshot.docs.map(toDocument)), error: onError }),
    readAll: async (which) => (await getDocs(toQuery(firestore, which))).docs.map(toDocument),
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
