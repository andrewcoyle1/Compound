import { randomUUID } from 'expo-crypto';

/** A new document's id: a UUID in upper case, as every client writes one. */
export const newId = () => randomUUID().toUpperCase();
