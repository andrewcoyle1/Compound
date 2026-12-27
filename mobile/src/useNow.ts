import { useEffect, useState } from 'react';
import { AppState } from 'react-native';

/**
 * The time, brought up to date every minute and when the app comes back, so a screen left open
 * overnight moves on to the new day.
 */
export function useNow(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const update = () => setNow(new Date());
    const timer = setInterval(update, 60_000);
    const appState = AppState.addEventListener('change', (state) => state === 'active' && update());
    return () => {
      clearInterval(timer);
      appState.remove();
    };
  }, []);
  return now;
}
