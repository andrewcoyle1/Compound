import { useSyncExternalStore } from 'react';

import { type DeviceStore, deviceStore } from '@/data/deviceStore';
import { useUserData } from '@/data/LiveProvider';
import type { MealLog } from '@/models/nutrition';

import { decodeDraft, encodeDraft } from './logMeal';

/** The plate each account has filled but not logged, kept on this device so closing the logger loses nothing (`meal_draft_cubit.dart`). */
export function mealDrafts(store: DeviceStore) {
  const listeners = new Set<() => void>();
  const drafts = new Map<string, MealLog | undefined>();
  const key = (uid: string) => `draft_meal_log_${uid}`;
  const set = (uid: string, meal: MealLog | undefined) => {
    if (meal) store.set(key(uid), encodeDraft(meal));
    else store.remove(key(uid));
    drafts.set(uid, meal);
    listeners.forEach((listener) => listener());
  };
  return {
    read(uid: string) {
      if (!drafts.has(uid)) drafts.set(uid, decodeDraft(store.get(key(uid))));
      return drafts.get(uid);
    },
    /** An empty plate is no draft. */
    keep: (meal: MealLog) => set(meal.authorId, meal.items.length > 0 ? meal : undefined),
    clear: (uid: string) => set(uid, undefined),
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
  };
}

export const mealDraft = mealDrafts(deviceStore);

export function useMealDraft(): MealLog | undefined {
  const { uid } = useUserData();
  return useSyncExternalStore(mealDraft.subscribe, () => mealDraft.read(uid));
}
