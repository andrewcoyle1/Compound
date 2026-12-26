import { useSyncExternalStore } from 'react';

import { deviceStore } from '@/data/deviceStore';

const key = 'setKeyboard.showsPlates';
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};
const read = () => deviceStore.get(key) !== 'false';

/** Whether the plates show over the weight keypad. The choice is kept between workouts. */
export function usePlatesShown(): [boolean, () => void] {
  const isShown = useSyncExternalStore(subscribe, read);
  const toggle = () => {
    deviceStore.set(key, String(!read()));
    listeners.forEach((listener) => listener());
  };
  return [isShown, toggle];
}
