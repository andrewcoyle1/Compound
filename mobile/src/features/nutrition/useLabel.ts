import { useEffect, useRef, useState } from 'react';

import { isOffline } from '@/data/connection';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import type { Food } from '@/models/nutrition';

import { labelFigures, labelFood } from './foodEstimates';

/** `text` is what was read, to correct when nothing could be made of it. */
export type LabelReading = { status: 'scanning' } | { status: 'reading' | 'failed' | 'offline'; text: string } | { status: 'read'; food: Food };

/** Turns a nutrition label's text into a food, with the AI. */
export function useLabel() {
  const { uid } = useUserData();
  const { callables } = useSession();
  const [reading, setReading] = useState<LabelReading>({ status: 'scanning' });
  const latest = useRef(0);
  const lastFigures = useRef<string>(undefined);
  useEffect(() => () => void latest.current++, []);

  const read = async (text: string) => {
    const asked = ++latest.current;
    const settle = (next: LabelReading) => asked === latest.current && setReading(next);
    setReading({ status: 'reading', text });
    try {
      settle({ status: 'read', food: labelFood(await callables.analyzeLabel(text), { id: newId(), uid, now: new Date() }) });
    } catch (error) {
      reportError('Could not read a nutrition label', error);
      settle({ status: (await isOffline()) ? 'offline' : 'failed', text });
    }
  };

  return {
    reading,
    read,
    /** What the camera sees. Two readings in a row with the same figures are a label held still, which is sent once. */
    onSeen(text: string) {
      const figures = labelFigures(text);
      const isStill = figures !== undefined && figures === lastFigures.current;
      lastFigures.current = figures;
      if (!isStill) return;
      lastFigures.current = undefined;
      void read(text);
    },
    scanAgain() {
      latest.current++;
      lastFigures.current = undefined;
      setReading({ status: 'scanning' });
    },
  };
}
