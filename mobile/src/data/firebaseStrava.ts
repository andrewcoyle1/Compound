import { type Functions, httpsCallable } from '@react-native-firebase/functions';
import { openAuthSessionAsync } from 'expo-web-browser';

import { newId } from './newId';
import { type StravaApi, remoteStrava } from './strava';

/** Strava's page opens in the system's own sign-in browser, which hands its answer to this app alone. */
export const firebaseStrava = (functions: Functions, clientId: string | undefined): StravaApi =>
  remoteStrava({
    clientId,
    call: async (name, data) => (await httpsCallable<object | undefined, unknown>(functions, name)(data)).data,
    async open(url, callback) {
      const result = await openAuthSessionAsync(url, callback);
      return result.type === 'success' && 'url' in result ? result.url : undefined;
    },
    request: (url, init) => fetch(url, init),
    newId,
  });
