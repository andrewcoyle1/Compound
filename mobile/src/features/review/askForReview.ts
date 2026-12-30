import * as StoreReview from 'expo-store-review';

import { deviceStore } from '@/data/deviceStore';
import { reportError } from '@/data/store';
import { isScreenshot } from '@/sample/scenario';

import { type ReviewMoment, shouldAsk } from './review';

/** Kept on this device under the older apps' name. */
const key = 'last_ratings_request_date';

/** Shows the system's prompt. It may show nothing: the system limits how often. */
export async function requestReview() {
  deviceStore.set(key, new Date().toISOString());
  try {
    if (await StoreReview.isAvailableAsync()) await StoreReview.requestReview();
  } catch (error) {
    reportError('Could not ask for a rating', error);
  }
}

export function askForReviewAfter(moment: ReviewMoment) {
  const last = new Date(deviceStore.get(key) ?? NaN);
  const lastAskedAt = Number.isNaN(last.getTime()) ? undefined : last;
  if (!isScreenshot() && shouldAsk(moment, { lastAskedAt, now: new Date() })) void requestReview();
}
