import { useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';

import { type FoodLog, defaultFoodLog } from './mealDay';

/** The user's food log settings: the defaults until any are saved or if they can't be read, `undefined` while they load. */
export function useFoodLog(): FoodLog | undefined {
  const { uid } = useUserData();
  const settings = useLive(sources.foodLogSettings(uid));
  if (settings.status === 'loading') return undefined;
  return (settings.status === 'ready' ? settings.value : undefined) ?? defaultFoodLog;
}
