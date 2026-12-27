import Constants from 'expo-constants';

import { type Callables, memoryCallables } from '@/data/callables';
import { memoryStore } from '@/data/memoryStore';
import { type Images, memoryImages } from '@/data/images';
import type { DocumentStore } from '@/data/store';
import { type Auth, memoryAuth, sampleUser } from '@/features/auth/auth';
import { profilePath } from '@/features/auth/session';
import { onboardingDocuments, sampleDocuments } from '@/sample/documents';
import { launchScenario, scenarioOnboarding } from '@/sample/scenario';

export type Services = { auth: Auth; store: DocumentStore; callables: Callables; images: Images };

/** Whether this build was given a Firebase project (`app.config.ts`). Without one it runs on samples. */
const hasFirebase = Constants.expoConfig?.extra?.['hasFirebase'] === true;

function sampleServices(): Services {
  const scenario = launchScenario();
  const step = scenarioOnboarding(scenario);
  const store = memoryStore(
    scenario === 'newAccount'
      ? { [profilePath(sampleUser.uid)]: { user_id: sampleUser.uid, did_complete_onboarding: true } }
      : step
        ? onboardingDocuments(new Date(), step)
        : sampleDocuments(new Date(), { checkInIsDue: scenario === 'checkIn' || scenario === 'checkInSheet' }),
  );
  return { auth: memoryAuth(scenario === 'signIn' ? undefined : sampleUser), store, callables: memoryCallables(store, sampleUser.uid), images: memoryImages() };
}

export function createServices(): Services {
  if (!hasFirebase) return sampleServices();
  // Loaded only here, because these modules fail in a build with no Firebase project.
  const { firebaseServices } = require('./firebase') as typeof import('./firebase');
  return firebaseServices();
}
