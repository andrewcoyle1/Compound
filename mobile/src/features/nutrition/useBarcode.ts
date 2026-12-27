import { useEffect, useRef, useState } from 'react';

import { track } from '@/data/analytics';
import { isOffline } from '@/data/connection';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import type { Food } from '@/models/nutrition';

import { productFood, withBarcode } from './openFoodFacts';

export type BarcodeLookup = { status: 'scanning' } | { status: 'lookingUp' | 'missing' | 'offline' | 'unavailable'; code: string } | { status: 'found'; code: string; food: Food };

/** Finds the food a barcode is on: one of the user's own, else Open Food Facts'. */
export function useBarcode(library: readonly Food[], onFound: (food: Food) => void) {
  const { callables } = useSession();
  const [lookup, setLookup] = useState<BarcodeLookup>({ status: 'scanning' });
  const latest = useRef(0);
  useEffect(() => () => void latest.current++, []);

  const lookUp = async (code: string) => {
    const asked = ++latest.current;
    const settle = (next: BarcodeLookup) => {
      if (asked !== latest.current) return;
      setLookup(next);
      if (next.status === 'found') onFound(next.food);
    };
    const own = withBarcode(library, code);
    if (own) return settle({ status: 'found', code, food: own });
    setLookup({ status: 'lookingUp', code });
    try {
      const food = productFood(await callables.product(code), code, new Date());
      track('BarcodeScannerView_LookupBarcode_Success', { found: food !== undefined });
      settle(food ? { status: 'found', code, food } : { status: 'missing', code });
    } catch (error) {
      reportError('Could not look up a barcode', error);
      settle({ status: (await isOffline()) ? 'offline' : 'unavailable', code });
    }
  };
  const scanAgain = () => {
    latest.current++;
    setLookup({ status: 'scanning' });
  };
  return { lookup, lookUp, scanAgain };
}
