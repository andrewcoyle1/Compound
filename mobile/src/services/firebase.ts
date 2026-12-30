import { getApp } from '@react-native-firebase/app';
import { ReactNativeFirebaseAppCheckProvider, initializeAppCheck } from '@react-native-firebase/app-check';
import { getAuth } from '@react-native-firebase/auth';
import { getFirestore } from '@react-native-firebase/firestore';
import { getFunctions } from '@react-native-firebase/functions';
import { getMessaging } from '@react-native-firebase/messaging';
import { getRemoteConfig } from '@react-native-firebase/remote-config';
import { getStorage } from '@react-native-firebase/storage';
import Constants from 'expo-constants';

import { deviceAbTests } from '@/data/abTests';
import { startAnalytics } from '@/data/analytics';
import { appleHealth } from '@/data/appleHealth';
import { firebaseCallables } from '@/data/firebaseCallables';
import { coachRegion, firebaseCoach } from '@/data/firebaseCoach';
import { firebaseImages } from '@/data/firebaseImages';
import { firebasePushAddress } from '@/data/firebasePushAddress';
import { deviceCompanion } from '@/data/companion';
import { crashlytics, firebaseAnalytics, mixpanel } from '@/data/deviceAnalytics';
import { deviceNotifier } from '@/data/deviceNotifier';
import { deviceStore } from '@/data/deviceStore';
import { firebaseStrava } from '@/data/firebaseStrava';
import { firestoreStore } from '@/data/firestoreStore';
import { memoryPurchases } from '@/data/purchases';
import { remoteAbTests } from '@/data/remoteAbTests';
import { revenueCatPurchases } from '@/data/revenueCat';
import { firebaseAuth } from '@/features/auth/firebaseAuth';
import { checkFlavor, flavor } from '@/flavor';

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

/** The flavor's project. App Check comes first, so every request after it carries a token. */
export function firebaseServices(): Services {
  const app = getApp();
  checkFlavor(flavor, { projectId: app.options.projectId, revenueCatKey });
  const isFirst = takeOverFromOlderApp();
  const provider = new ReactNativeFirebaseAppCheckProvider();
  // Android has only its development build so far. Production's is Play Integrity.
  provider.configure({ apple: { provider: flavor.appCheck }, android: { provider: flavor.isProduction ? 'playIntegrity' : 'debug' } });
  initializeAppCheck(app, { provider, isTokenAutoRefreshEnabled: true });
  startAnalytics([firebaseAnalytics(app), crashlytics(app), ...(mixpanelToken ? [mixpanel(mixpanelToken, flavor.buildConfiguration)] : [])]);
  const auth = firebaseAuth(getAuth(app));
  return {
    auth,
    store: firestoreStore(getFirestore(app)),
    callables: firebaseCallables(getFunctions(app, region)),
    images: firebaseImages(getStorage(app)),
    coach: firebaseCoach(getFunctions(app, coachRegion)),
    // In development, without a key everyone is a subscriber, as `coachChat` treats them on this project.
    purchases: revenueCatKey ? revenueCatPurchases(revenueCatKey, auth.currentUser()?.uid) : memoryPurchases(),
    abTests: flavor.isProduction ? remoteAbTests(getRemoteConfig(app)) : deviceAbTests(deviceStore),
    health: appleHealth,
    strava: firebaseStrava(getFunctions(app, region), stravaClientId),
    notifier: deviceNotifier({ startsAfresh: isFirst }),
    companion: deviceCompanion(),
    pushAddress: firebasePushAddress(getMessaging(app)),
  };
}
