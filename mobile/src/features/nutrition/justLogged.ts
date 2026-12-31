import { useSyncExternalStore } from 'react';

let mealId: string | undefined;
const listeners = new Set<() => void>();

/** The meal the logger has just logged, whose card pours in on the Nutrition tab once the logger is out of its way. */
export const justLogged = {
  set(next: string | undefined) {
    mealId = next;
    listeners.forEach((listener) => listener());
  },
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => void listeners.delete(listener);
  },
};

export const useJustLogged = () => useSyncExternalStore(justLogged.subscribe, () => mealId);
