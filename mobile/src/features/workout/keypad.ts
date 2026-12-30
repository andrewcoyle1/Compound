/** The keypad open on one field of a set (`set_keypad.dart`). Every key changes the set as it is pressed, so its row always shows what will be logged. */
import { type TrackingMode, type WeightStep, type WeightUnit, isSubSet, isTimedKind, nextBand, nextWeight, previousWeight, weightFromKg, weightToKg } from '@maths';

import type { WorkoutSet } from '@/models/training';

import { rulesSet } from './rules';
import { loadKg } from './stats';

export type SetField = 'weight' | 'reps' | 'distance' | 'duration';
export type DistanceEntry = 'meters' | 'miles';

/** What a set's figures are typed in. */
export type EntryUnits = { weight: WeightUnit; distance: DistanceEntry; isAssisted: boolean };

/** `text` is what the field shows while typed into, with "." for the decimal point. The first key replaces the value that was there. */
export type Keypad = { setId: string; field: SetField; text: string; replacesOnNextKey: boolean };
export type Typed = { keypad: Keypad; set: WorkoutSet };

const milesPerMeter = 0.000621371;
const inEntryUnit = (meters: number, unit: DistanceEntry) => (unit === 'miles' ? meters * milesPerMeter : meters);
const toMeters = (value: number, unit: DistanceEntry) => (unit === 'miles' ? value / milesPerMeter : value);

/** The fields of a set's row, in the order Next goes through them. */
export function fieldsOf(set: WorkoutSet, mode: TrackingMode): SetField[] {
  const rules = rulesSet(set);
  if (isSubSet(rules) && isTimedKind(rules.kind)) return rules.kind === 'hold' && mode === 'weightReps' ? ['weight', 'duration'] : ['duration'];
  switch (mode) {
    case 'weightReps':
      return ['weight', 'reps'];
    case 'repsOnly':
      return ['reps'];
    case 'timeOnly':
      return ['duration'];
    case 'distanceTime':
      return ['distance', 'duration'];
  }
}

const twoDecimals = (value: number) => `${Math.round(value * 100) / 100}`;

/** 90 is typed "130", and "130" is 90: the digits fill from the right, as on a microwave. */
export const digitsOf = (seconds: number) => `${Math.floor(seconds / 60) * 100 + (seconds % 60)}`;
export const secondsOf = (digits: string) => (digits === '' ? undefined : Math.floor(Number(digits) / 100) * 60 + (Number(digits) % 100));
/** "1" as "0:01", "130" as "1:30". */
export function clockOf(digits: string): string {
  const padded = digits.padStart(3, '0');
  return `${Number(padded.slice(0, -2))}:${padded.slice(-2)}`;
}

/** A field's stored value as the keys would enter it, or nothing. */
export function valueText(field: SetField, set: WorkoutSet, units: EntryUnits): string {
  switch (field) {
    case 'weight': {
      const load = loadKg(set);
      return load === undefined ? '' : twoDecimals(weightFromKg(load, units.weight));
    }
    case 'reps':
      return set.reps === undefined ? '' : `${set.reps}`;
    case 'distance':
      return set.distanceMeters === undefined ? '' : twoDecimals(inEntryUnit(set.distanceMeters, units.distance));
    case 'duration':
      return set.durationSec === undefined ? '' : digitsOf(set.durationSec);
  }
}

export const opened = (set: WorkoutSet, field: SetField, units: EntryUnits): Keypad => ({
  setId: set.id, field, text: valueText(field, set, units), replacesOnNextKey: true,
});

const fits = (text: string, field: SetField) =>
  ({ reps: /^\d{0,3}$/, duration: /^\d{0,4}$/, weight: /^-?\d{0,4}(\.\d{0,2})?$/, distance: /^\d{0,5}(\.\d{0,2})?$/ })[field].test(text);

const numberIn = (text: string) => (/\d/.test(text) ? Number(text) : undefined);

/** `text` as the field's value. Nothing when it would leave a logged set without reps. */
function entered(text: string, field: SetField, set: WorkoutSet, units: EntryUnits): WorkoutSet | undefined {
  const value = numberIn(text);
  switch (field) {
    case 'weight':
      // A machine's own weight isn't typed, and goes back on.
      return { ...set, weightKg: value === undefined ? undefined : weightToKg(value, units.weight) + (set.machineBaseKg ?? 0) };
    case 'reps':
      return set.completedAt && (value ?? 0) < 1 ? undefined : { ...set, reps: value };
    case 'distance':
      return { ...set, distanceMeters: value === undefined ? undefined : toMeters(value, units.distance) };
    case 'duration':
      return { ...set, durationSec: secondsOf(text) };
  }
}

function typing(keypad: Keypad, text: string, set: WorkoutSet, units: EntryUnits): Typed | undefined {
  const next = fits(text, keypad.field) ? entered(text, keypad.field, set, units) : undefined;
  return next && { keypad: { ...keypad, text, replacesOnNextKey: false }, set: next };
}

/** A digit or "." typed into `set`; nothing when the key is refused. */
export function typed(keypad: Keypad, key: string, set: WorkoutSet, units: EntryUnits): Typed | undefined {
  const { field, text, replacesOnNextKey } = keypad;
  const isHelp = field === 'weight' && units.isAssisted;
  // Typing over -30 types another negative weight.
  const base = replacesOnNextKey ? (isHelp && text.startsWith('-') ? '-' : '') : text;
  if (key !== '.') return typing(keypad, base + key, set, units);
  if ((field !== 'weight' && field !== 'distance') || base.includes('.')) return undefined;
  return typing(keypad, `${/\d/.test(base) ? base : `${base}0`}.`, set, units);
}

/** The last character off, or the whole of a value just opened. */
export const backspaced = (keypad: Keypad, set: WorkoutSet, units: EntryUnits) =>
  typing(keypad, keypad.replacesOnNextKey ? '' : keypad.text.slice(0, -1), set, units);

/** The field showing `set` again, after a change that wasn't typed. */
export const showing = (keypad: Keypad, set: WorkoutSet, units: EntryUnits): Typed => ({ keypad: opened(set, keypad.field, units), set });

/** Turns load into help and back. On an empty field it starts a negative number. */
export function signed(keypad: Keypad, set: WorkoutSet, units: EntryUnits): Typed | undefined {
  if (keypad.field !== 'weight' || !units.isAssisted) return undefined;
  if (set.weightKg) return showing(keypad, { ...set, weightKg: -set.weightKg }, units);
  return { keypad: { ...keypad, text: keypad.text === '-' ? '' : '-', replacesOnNextKey: false }, set: { ...set, weightKg: undefined } };
}

const thousandths = (value: number) => Math.round(value * 1000) / 1000;

/** The next weight up or down that the equipment makes. Bands alone go one band at a time. */
export function stepped(keypad: Keypad, direction: 1 | -1, set: WorkoutSet, units: EntryUnits, step: WeightStep): Typed | undefined {
  if (step.kind.type === 'bands') {
    const at = step.bands.indexOf(set.bands?.at(-1) ?? '');
    const next = nextBand(step, at < 0 ? null : at, direction > 0 ? 'forward' : 'back');
    return showing(keypad, { ...set, bands: next === null ? undefined : [step.bands[next]!], weightKg: undefined }, units);
  }
  const from = set.weightKg === undefined ? null : thousandths(weightFromKg(set.weightKg, units.weight));
  const value = direction > 0 ? nextWeight(step, from) : previousWeight(step, from);
  return value === null ? undefined : showing(keypad, { ...set, weightKg: weightToKg(value, units.weight) }, units);
}
