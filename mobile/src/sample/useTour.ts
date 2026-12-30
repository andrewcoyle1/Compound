import { useEffect, useEffectEvent } from 'react';

import { type Scenario, isScreenshot, launchScenario } from './scenario';

/** Does one thing after another, each so many milliseconds in, for a recording of `scenario`. */
export function useTour(scenario: Scenario, stops: readonly (readonly [at: number, go: () => void])[]) {
  const go = useEffectEvent((stop: number) => stops[stop]?.[1]());
  const times = useEffectEvent(() => stops.map(([at]) => at));
  useEffect(() => {
    if (!isScreenshot() || launchScenario() !== scenario) return;
    const timers = times().map((at, stop) => setTimeout(() => go(stop), at));
    return () => timers.forEach(clearTimeout);
  }, [scenario]);
}
