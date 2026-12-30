import { type Functions, httpsCallable } from '@react-native-firebase/functions';

import { type Coach, coachOn } from './coach';

/** Beside the data it reads (`functions/coach.js`). */
export const coachRegion = 'europe-west4';

/** It reads history before it answers, so it is given two minutes. */
export function firebaseCoach(functions: Functions): Coach {
  const coachChat = httpsCallable<object, unknown, unknown>(functions, 'coachChat', { timeout: 120_000 });
  return coachOn({ stream: (request) => coachChat.stream(request), call: async (request) => (await coachChat(request)).data });
}
