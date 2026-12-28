import Constants from 'expo-constants';

import { type AbTests, deviceAbTests } from '@/data/abTests';
import { type Callables, memoryCallables } from '@/data/callables';
import { deviceStore } from '@/data/deviceStore';
import type { Coach } from '@/data/coach';
import { type Companion, deviceCompanion } from '@/data/companion';
import { type Health, memoryHealth } from '@/data/health';
import { memoryStore } from '@/data/memoryStore';
import { type Images, memoryImages } from '@/data/images';
import { type Notifier, type PushAddress, memoryNotifier, noPushAddress } from '@/data/notifier';
import { type Purchases, memoryPurchases } from '@/data/purchases';
import type { DocumentStore } from '@/data/store';
import { type StravaApi, memoryStrava } from '@/data/strava';
import { type Auth, memoryAuth, sampleUser } from '@/features/auth/auth';
import { profilePath } from '@/features/auth/session';
import { sampleCoach } from '@/sample/coach';
import { news, newsPath, onboardingDocuments, sampleDocuments } from '@/sample/documents';
import { launchScenario, scenarioOnboarding } from '@/sample/scenario';

export type Services = { auth: Auth; store: DocumentStore; callables: Callables; images: Images; coach: Coach; health: Health; strava: StravaApi; purchases: Purchases; abTests: AbTests; notifier: Notifier; companion: Companion; pushAddress: PushAddress };

/** Whether this build was given a Firebase project (`app.config.ts`). Without one it runs on samples. */
const hasFirebase = Constants.expoConfig?.extra?.['hasFirebase'] === true;

/** The scenarios of someone with no subscription. */
const unsubscribed: readonly (string | undefined)[] = ['paywall', 'paywallAppStore', 'subscribe', 'coachPremium'];

const newsDelay = 10_000;

function sampleServices(): Services {
  const scenario = launchScenario();
  const step = scenarioOnboarding(scenario);
  const store = memoryStore(
    scenario === 'newAccount'
      ? { [profilePath(sampleUser.uid)]: { user_id: sampleUser.uid, did_complete_onboarding: true } }
      : step
        ? onboardingDocuments(new Date(), step)
        : sampleDocuments(new Date(), { checkInIsDue: scenario === 'checkIn' || scenario === 'checkInSheet', hasCoach: scenario !== 'coachConsent' }),
  );
  // Once the app is up: the banner is for what happens while it is open, and is gone in seconds.
  if (scenario === 'activityBanner') setTimeout(() => void store.merge(newsPath, news(new Date())), newsDelay);
  return { auth: memoryAuth(scenario === 'signIn' ? undefined : sampleUser), store, callables: memoryCallables(store, sampleUser.uid), images: memoryImages(), health: memoryHealth(), strava: memoryStrava(scenario === 'newAccount' || scenario === 'stravaConnect' ? undefined : { id: 1, firstname: 'Alice', lastname: 'Cooper' }), coach: sampleCoach(store, sampleUser.uid), purchases: memoryPurchases({ isActive: !unsubscribed.includes(scenario), hasStore: scenario === 'paywallAppStore' }), abTests: scenario === 'paywallAppStore' ? { paywall: () => 'storeKit', fetch: async () => undefined } : deviceAbTests(deviceStore), notifier: memoryNotifier(scenario === 'notificationsOff' ? 'unasked' : 'allowed'), companion: deviceCompanion(), pushAddress: noPushAddress };
}

export function createServices(): Services {
  if (!hasFirebase) return sampleServices();
  // Loaded only here, because these modules fail in a build with no Firebase project.
  const { firebaseServices } = require('./firebase') as typeof import('./firebase');
  return firebaseServices();
}
