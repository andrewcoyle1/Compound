import { getLocales } from 'expo-localization';
import { useEffect, useState } from 'react';

import { newId } from '@/data/newId';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import type { Food } from '@/models/nutrition';

import { countryTag, searchedFoods } from './openFoodFacts';

/** How long typing must stop before a search is sent. */
const pause = 700;

type OnlineFoods = { status: 'searching' } | { status: 'found'; foods: readonly Food[] } | { status: 'failed' };

/** Open Food Facts' foods for what is typed. It is searching from the first letter, so nothing says "no results" before it has looked. */
export function useOnlineFoods(query: string, isOn: boolean): OnlineFoods & { retry: () => void } {
  const { callables } = useSession();
  const [answer, setAnswer] = useState<{ query: string; result: OnlineFoods }>();
  const [attempt, setAttempt] = useState(0);
  const isAsking = isOn && query !== '';

  useEffect(() => {
    if (!isAsking) return;
    let isCurrent = true;
    const settle = (result: OnlineFoods) => isCurrent && setAnswer({ query, result });
    const timer = setTimeout(async () => {
      try {
        const device = getLocales()[0];
        const found = await callables.searchFoods({ query, country: countryTag(device?.regionCode), language: device?.languageCode ?? undefined });
        settle({ status: 'found', foods: searchedFoods(found, new Date(), newId) });
      } catch (error) {
        reportError('Could not search Open Food Facts', error);
        settle({ status: 'failed' });
      }
    }, pause);
    return () => {
      isCurrent = false;
      clearTimeout(timer);
    };
  }, [callables, query, isAsking, attempt]);

  const retry = () => {
    setAnswer(undefined);
    setAttempt((count) => count + 1);
  };
  if (!isAsking) return { status: 'found', foods: [], retry };
  return { ...(answer?.query === query ? answer.result : { status: 'searching' }), retry };
}
