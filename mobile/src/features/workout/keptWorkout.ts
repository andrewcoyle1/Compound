/** The workout under way, kept on this device so it carries on after the app is closed (`active_session_store.dart`). It reaches Firestore only when it is finished. */
import { type DeviceStore, deviceStore } from '@/data/deviceStore';
import { type ReportError, reportError } from '@/data/store';
import type { Stored } from '@/models/codec';
import { workoutSession } from '@/models/training';

import type { UnitPreference } from './load';
import type { Tracker } from './model';

const version = 1;
type Kept = Omit<Tracker, 'session' | 'keypad' | 'pendingEdit' | 'undo'> & { version: number; session: Stored };

export function encodeTracker({ session, keypad: _keypad, pendingEdit: _pendingEdit, undo: _undo, ...rest }: Tracker): string {
  return JSON.stringify({ ...rest, version, session: workoutSession.encode(session) } satisfies Kept);
}

const isoInstant = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;
/** Dates come back from JSON as text, under keys that hold nothing else. */
const isDateKey = (key: string) => key.startsWith('date_') || key.endsWith('_at');

/** Throws on anything this build did not write. */
export function decodeTracker(kept: string): Tracker {
  const { version: written, session, ...rest } = JSON.parse(kept, (key, value: unknown) =>
    isDateKey(key) && typeof value === 'string' && isoInstant.test(value) ? new Date(value) : value,
  ) as Kept;
  if (written !== version) throw new Error(`Unknown version ${written}`);
  return { ...rest, session: workoutSession.decode(session) };
}

const key = (uid: string) => `active_workout_${uid}`;
const finishedKey = (uid: string) => `finished_workouts_${uid}`;

export function keptWorkouts(store: DeviceStore, report: ReportError = reportError) {
  const readFinished = (uid: string): string[] => JSON.parse(store.get(finishedKey(uid)) ?? '[]') as string[];
  const writeFinished = (uid: string, kept: string[]) => (kept.length > 0 ? store.set(finishedKey(uid), JSON.stringify(kept)) : store.remove(finishedKey(uid)));
  return {
    /** One that can't be read is moved aside and not deleted: a workout is never thrown away unread. */
    read(uid: string): Tracker | undefined {
      const kept = store.get(key(uid));
      if (!kept) return undefined;
      try {
        return decodeTracker(kept);
      } catch (error) {
        report('Could not read the workout under way', error);
        store.set(`${key(uid)}_unreadable`, kept);
        store.remove(key(uid));
        return undefined;
      }
    },
    keep: (uid: string, tracker: Tracker) => store.set(key(uid), encodeTracker(tracker)),
    forget: (uid: string) => store.remove(key(uid)),
    /** The finished workouts the server hasn't confirmed, so one it refuses isn't lost. */
    finished: (uid: string): Tracker[] =>
      readFinished(uid).flatMap((kept) => {
        try {
          return [decodeTracker(kept)];
        } catch (error) {
          report('Could not read a finished workout', error);
          return [];
        }
      }),
    addFinished: (uid: string, tracker: Tracker) => writeFinished(uid, [...readFinished(uid), encodeTracker(tracker)]),
    removeFinished: (uid: string, sessionId: string) =>
      writeFinished(uid, readFinished(uid).filter((kept) => (JSON.parse(kept) as Kept).session.id !== sessionId)),
  };
}
export type KeptWorkouts = ReturnType<typeof keptWorkouts>;
export const keptWorkout = keptWorkouts(deviceStore);

const unitKey = (uid: string, exerciseId: string) => `exercise_unit_preference_${uid}_${exerciseId}`;

/** The units the user chose for an exercise on this device, else `defaults`. */
export function unitPreference(store: DeviceStore, uid: string, exerciseId: string, defaults: UnitPreference): UnitPreference {
  const kept = store.get(unitKey(uid, exerciseId));
  if (!kept) return defaults;
  try {
    const { weightUnit, distanceUnit, weightUnitIsChosen = true } = JSON.parse(kept) as { weightUnit?: string; distanceUnit?: string; weightUnitIsChosen?: boolean };
    return {
      weightUnit: weightUnitIsChosen && weightUnit ? (weightUnit === 'pounds' ? 'pounds' : 'kilograms') : defaults.weightUnit,
      isChosen: weightUnitIsChosen && weightUnit !== undefined,
      distanceUnit: distanceUnit === 'miles' || distanceUnit === 'meters' ? distanceUnit : defaults.distanceUnit,
    };
  } catch {
    return defaults;
  }
}

export const keepUnitPreference = (store: DeviceStore, uid: string, exerciseId: string, { weightUnit, isChosen, distanceUnit }: UnitPreference) =>
  store.set(unitKey(uid, exerciseId), JSON.stringify({ exerciseModelId: exerciseId, weightUnit, distanceUnit, weightUnitIsChosen: isChosen }));
