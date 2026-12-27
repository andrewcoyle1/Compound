import { type Functions, httpsCallable } from '@react-native-firebase/functions';

import type { Callables, InviteOutcome } from './callables';

const isOutcome = (value: unknown): value is InviteOutcome => value === 'following' || value === 'requested';

/** Open Food Facts asks every app to name itself; anonymous traffic is the first it slows down. */
const userAgent = 'Compound/1.0 (React Native; contact@dialedinapp.com)';
const productFields = 'code,product_name,brands,serving_size,serving_quantity,image_front_small_url,image_url,nutriments';

/** The AI's answer, which its functions return as JSON in a string. */
async function askAI(functions: Functions, name: string, data: Record<string, string>): Promise<unknown> {
  const answer = await httpsCallable<Record<string, string>, { result?: unknown }>(functions, name)(data);
  return JSON.parse(String(answer.data?.result));
}

export const firebaseCallables = (functions: Functions): Callables => ({
  async acceptInvite(code) {
    const { data } = await httpsCallable<{ code: string }, { inviter_id?: unknown; you_follow?: unknown; they_follow?: unknown }>(functions, 'acceptInvite')({ code });
    const { inviter_id: inviterId, you_follow: youFollow, they_follow: theyFollow } = data ?? {};
    if (typeof inviterId !== 'string' || !isOutcome(youFollow) || !isOutcome(theyFollow)) throw new Error('acceptInvite answered something unreadable');
    return { inviterId, youFollow, theyFollow };
  },
  async removeFollower(followerId) {
    await httpsCallable<{ followerId: string }, unknown>(functions, 'removeFollower')({ followerId });
  },
  async searchFoods({ query, country, language }) {
    const { data } = await httpsCallable<object, { products?: unknown }>(functions, 'foodSearch')({ query, ...(country ? { country } : {}), ...(language ? { lang: language } : {}) });
    return Array.isArray(data?.products) ? data.products : [];
  },
  async product(barcode) {
    const response = await fetch(`https://world.openfoodfacts.org/api/v2/product/${encodeURIComponent(barcode)}.json?fields=${productFields}`, { headers: { 'User-Agent': userAgent } });
    // An unknown code answers 404. Anything else that failed, such as too many requests, says nothing about the product.
    if (response.status === 404) return undefined;
    if (!response.ok) throw new Error(`Open Food Facts answered ${response.status}`);
    return ((await response.json()) as { product?: unknown }).product;
  },
  describeMeal: (description) => askAI(functions, 'mealDescribe', { description }),
  analyzeMealPhoto: (imageBase64) => askAI(functions, 'foodAnalyze', { imageBase64 }),
  analyzeLabel: (labelText) => askAI(functions, 'nutritionLabelAnalyze', { labelText }),
});
