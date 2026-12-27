import { getApp } from '@react-native-firebase/app';
import { ReactNativeFirebaseAppCheckProvider, initializeAppCheck } from '@react-native-firebase/app-check';
import { getAuth } from '@react-native-firebase/auth';
import { getFirestore } from '@react-native-firebase/firestore';
import { getFunctions } from '@react-native-firebase/functions';
import { getMessaging } from '@react-native-firebase/messaging';
import { getStorage } from '@react-native-firebase/storage';
import Constants from 'expo-constants';

import { startAnalytics } from '@/data/analytics';
import { appleHealth } from '@/data/appleHealth';
import { firebaseCallables } from '@/data/firebaseCallables';
import { coachRegion, firebaseCoach } from '@/data/firebaseCoach';
import { firebaseImages } from '@/data/firebaseImages';
import { firebasePushAddress } from '@/data/firebasePushAddress';
import { deviceCompanion } from '@/data/companion';
import { crashlytics, firebaseAnalytics, mixpanel } from '@/data/deviceAnalytics';
import { deviceNotifier } from '@/data/deviceNotifier';
import { firebaseStrava } from '@/data/firebaseStrava';
import { firestoreStore } from '@/data/firestoreStore';
import { memoryPurchases } from '@/data/purchases';
import { revenueCatPurchases } from '@/data/revenueCat';
import { firebaseAuth } from '@/features/auth/firebaseAuth';

import type { Services } from '.';
import { takeOverFromOlderApp } from './olderApp';

/** RevenueCat's public key, from the gitignored `.env.local` (`.env.example`). */
const revenueCatKey: string | undefined = Constants.expoConfig?.extra?.['revenueCatKey'];

/** Strava's id for the app, from the same file. Without it Strava isn't offered. */
const stravaClientId: string | undefined = Constants.expoConfig?.extra?.['stravaClientId'];

/** The Mixpanel project's token, from the same file. Without it Mixpanel hears nothing. */
const mixpanelToken: string | undefined = Constants.expoConfig?.extra?.['mixpanelToken'];

/** Where every function runs but the coach (`functions/index.js`). */
const region = 'us-central1';

/** The development project. App Check comes first, so every request after it carries a token. */
export function firebaseServices(): Services {
  const app = getApp();
  if (app.options.projectId !== 'compound-development') {
    // Production needs App Attest and Play Integrity in place of the debug providers.
    throw new Error(`This build runs only on compound-development, not ${app.options.projectId}`);
  }
  const isFirst = takeOverFromOlderApp();
  const provider = new ReactNativeFirebaseAppCheckProvider();
  provider.configure({ apple: { provider: 'debug' }, android: { provider: 'debug' } });
  initializeAppCheck(app, { provider, isTokenAutoRefreshEnabled: true });
  startAnalytics([firebaseAnalytics(app), crashlytics(app), ...(mixpanelToken ? [mixpanel(mixpanelToken)] : [])]);
  const auth = firebaseAuth(getAuth(app));
  return {
    auth,
    store: firestoreStore(getFirestore(app)),
    callables: firebaseCallables(getFunctions(app, region)),
    images: firebaseImages(getStorage(app)),
    coach: firebaseCoach(getFunctions(app, coachRegion)),
    // Without a key everyone is a subscriber, as `coachChat` treats them on this project.
    purchases: revenueCatKey ? revenueCatPurchases(revenueCatKey, auth.currentUser()?.uid) : memoryPurchases(),
    health: appleHealth,
    strava: firebaseStrava(getFunctions(app, region), stravaClientId),
    notifier: deviceNotifier({ startsAfresh: isFirst }),
    companion: deviceCompanion(),
    pushAddress: firebasePushAddress(getMessaging(app)),
  };
}
