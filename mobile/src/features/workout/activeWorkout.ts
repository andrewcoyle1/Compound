import { useMemo, useSyncExternalStore } from 'react';

import { type DeviceStore, deviceStore } from '@/data/deviceStore';
import { useUserData } from '@/data/LiveProvider';

import { type KeptWorkouts, keepUnitPreference, keptWorkout, unitPreference } from './keptWorkout';
import { type UnitPreference, defaultUnits } from './load';
import type { Tracker } from './model';

/** How long a change waits to be kept, so typing a weight isn't a write a key. */
const writeDelay = 300;

/** Each account's workout under way, for every screen that shows it. It is kept on the device as it changes. */
export function activeWorkouts(kept: KeptWorkouts) {
  const trackers = new Map<string, Tracker | undefined>();
  const listeners = new Set<() => void>();
  const waiting = new Map<string, ReturnType<typeof setTimeout>>();

  const write = (uid: string) => {
    clearTimeout(waiting.get(uid));
    waiting.delete(uid);
    const tracker = trackers.get(uid);
    if (tracker) kept.keep(uid, tracker);
    else kept.forget(uid);
  };
  return {
    read(uid: string): Tracker | undefined {
      if (!trackers.has(uid)) trackers.set(uid, kept.read(uid));
      return trackers.get(uid);
    },
    /** `isUrgent` keeps it at once: a set logged must outlive the app being closed the moment after. */
    set(uid: string, tracker: Tracker | undefined, isUrgent = true) {
      trackers.set(uid, tracker);
      if (isUrgent) write(uid);
      else if (!waiting.has(uid)) waiting.set(uid, setTimeout(() => write(uid), writeDelay));
      listeners.forEach((listener) => listener());
    },
    /** Keeps what is still waiting, as the app leaves the screen. */
    flush: () => [...waiting.keys()].forEach(write),
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
  };
}

export const activeWorkout = activeWorkouts(keptWorkout);

export function useTracker(): Tracker | undefined {
  const { uid } = useUserData();
  return useSyncExternalStore(activeWorkout.subscribe, () => activeWorkout.read(uid));
}

/** The units chosen for each exercise on this device. */
export function exerciseUnits(store: DeviceStore) {
  const listeners = new Set<() => void>();
  let version = 0;
  return {
    of: (uid: string, exerciseId: string, defaults: UnitPreference) => unitPreference(store, uid, exerciseId, defaults),
    choose(uid: string, exerciseId: string, preference: UnitPreference) {
      keepUnitPreference(store, uid, exerciseId, preference);
      version += 1;
      listeners.forEach((listener) => listener());
    },
    /** Changes with every choice. */
    version: () => version,
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
  };
}
export const chosenUnits = exerciseUnits(deviceStore);

/** The unit each exercise's weights are in: the one chosen for it, else the user's. */
export function useWeightUnits(): (exerciseId: string) => UnitPreference['weightUnit'] {
  const { uid, profile } = useUserData();
  const version = useSyncExternalStore(chosenUnits.subscribe, chosenUnits.version);
  // `version` stands for what is kept.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  return useMemo(() => (exerciseId) => chosenUnits.of(uid, exerciseId, defaultUnits(profile)).weightUnit, [uid, profile, version]);
}
