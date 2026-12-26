import Constants from 'expo-constants';

import { memoryStore } from '@/data/memoryStore';
import type { DocumentStore } from '@/data/store';
import { type Auth, memoryAuth, sampleUser } from '@/features/auth/auth';
import { profilePath } from '@/features/auth/session';
import { launchScenario } from '@/sample/scenario';

export type Services = { auth: Auth; store: DocumentStore };

/** Whether this build was given a Firebase project (`app.config.ts`). Without one it runs on samples. */
const hasFirebase = Constants.expoConfig?.extra?.['hasFirebase'] === true;

function sampleServices(): Services {
  const isSignedOut = launchScenario() === 'signIn';
  return {
    auth: memoryAuth(isSignedOut ? undefined : sampleUser),
    store: memoryStore({ [profilePath(sampleUser.uid)]: { user_id: sampleUser.uid, did_complete_onboarding: true } }),
  };
}

export function createServices(): Services {
  if (!hasFirebase) return sampleServices();
  // Loaded only here, because these modules fail in a build with no Firebase project.
  const { firebaseServices } = require('./firebase') as typeof import('./firebase');
  return firebaseServices();
}
