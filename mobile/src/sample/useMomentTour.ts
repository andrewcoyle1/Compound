import { useEffect, useEffectEvent } from 'react';

import type { Moment } from '@/features/today/moments';

import { isScreenshot, launchScenario } from './scenario';

const stops: readonly Moment['kind'][] = ['nextMeal', 'steps', 'weighIn', 'meals', 'workout'];
/** Until the first stop, which leaves time for the screen to load, and between the rest. */
const startsAfter = 9000;
const every = 2000;

/** Picks one of Today's moments after another, for a recording: `-scenario todayMotion`. */
export function useMomentTour(onStop: (kind: Moment['kind']) => void) {
  const stop = useEffectEvent(onStop);
  useEffect(() => {
    if (!isScreenshot() || launchScenario() !== 'todayMotion') return;
    const timers = stops.map((kind, index) => setTimeout(() => stop(kind), startsAfter + index * every));
    return () => timers.forEach(clearTimeout);
  }, []);
}
