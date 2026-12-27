import { getApp } from '@react-native-firebase/app';
import { ReactNativeFirebaseAppCheckProvider, initializeAppCheck } from '@react-native-firebase/app-check';
import { getAuth } from '@react-native-firebase/auth';
import { getFirestore } from '@react-native-firebase/firestore';
import { getFunctions } from '@react-native-firebase/functions';
import { getStorage } from '@react-native-firebase/storage';

import { firebaseCallables } from '@/data/firebaseCallables';
import { coachRegion, firebaseCoach } from '@/data/firebaseCoach';
import { firebaseImages } from '@/data/firebaseImages';
import { firestoreStore } from '@/data/firestoreStore';
import { firebaseAuth } from '@/features/auth/firebaseAuth';

import type { Services } from '.';

/** Where every function runs but the coach (`functions/index.js`). */
const region = 'us-central1';

/** The development project. App Check comes first, so every request after it carries a token. */
export function firebaseServices(): Services {
  const app = getApp();
  if (app.options.projectId !== 'compound-development') {
    // Production needs App Attest and Play Integrity in place of the debug providers.
    throw new Error(`This build runs only on compound-development, not ${app.options.projectId}`);
  }
  const provider = new ReactNativeFirebaseAppCheckProvider();
  provider.configure({ apple: { provider: 'debug' }, android: { provider: 'debug' } });
  initializeAppCheck(app, { provider, isTokenAutoRefreshEnabled: true });
  return {
    auth: firebaseAuth(getAuth(app)),
    store: firestoreStore(getFirestore(app)),
    callables: firebaseCallables(getFunctions(app, region)),
    images: firebaseImages(getStorage(app)),
    coach: firebaseCoach(getFunctions(app, coachRegion)),
  };
}
