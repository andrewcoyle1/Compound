import { useEffect, useRef, useState } from 'react';

import { track } from '@/data/analytics';
import { isOffline } from '@/data/connection';
import { reportError } from '@/data/store';

import { type Estimate, estimatesIn } from './foodEstimates';

export type Estimating = { status: 'idle' | 'asking' | 'offline' | 'failed' } | { status: 'found'; estimates: Estimate[] };

/** Asks the AI what is in a meal. Asking again, or starting over, forgets an answer still on its way. */
export function useEstimates() {
  const [state, setState] = useState<Estimating>({ status: 'idle' });
  const latest = useRef(0);
  useEffect(() => () => void latest.current++, []);

  const ask = async (question: () => Promise<unknown>) => {
    const asked = ++latest.current;
    setState({ status: 'asking' });
    try {
      const estimates = estimatesIn(await question());
      track('MealEstimate_Analyse_Success', { count: estimates.length });
      if (asked === latest.current) setState({ status: 'found', estimates });
    } catch (error) {
      reportError('Could not estimate a meal', error);
      const status = (await isOffline()) ? 'offline' : 'failed';
      if (asked === latest.current) setState({ status });
    }
  };
  const startOver = () => {
    latest.current++;
    setState({ status: 'idle' });
  };
  return { state, ask, startOver };
}
