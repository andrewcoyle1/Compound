/** Logging a weigh-in or a tape measurement (`log_weight_bloc.dart`, `log_measurement_bloc.dart`): the wheels, and what is saved. */
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import type { Site } from '@/features/progress/body';
import type { Stored } from '@/models/codec';
import { type BodyMeasurement, type User, bodyMeasurement, user } from '@/models/user';

/** The whole-number wheel's ends, and where it opens with nothing logged, in kilograms or centimeters. */
export type Span = { min: number; max: number; start: number };

export type Unit = {
  symbol: 'kg' | 'lb' | 'cm' | 'in';
  /** How many of it are in one kilogram, or in one centimeter. */
  perMetric: number;
};

export const units = {
  kilograms: { symbol: 'kg', perMetric: 1 },
  pounds: { symbol: 'lb', perMetric: 2.20462 },
  centimeters: { symbol: 'cm', perMetric: 1 },
  inches: { symbol: 'in', perMetric: 1 / 2.54 },
} as const satisfies Record<string, Unit>;

export const weightSpan: Span = { min: 30, max: 300, start: 70 };

const limb = {
  bicep: { min: 15, max: 75, start: 35 },
  forearm: { min: 12, max: 60, start: 30 },
  wrist: { min: 10, max: 35, start: 18 },
  thigh: { min: 30, max: 120, start: 60 },
  calf: { min: 20, max: 75, start: 38 },
  ankle: { min: 12, max: 45, start: 22 },
} as const satisfies Record<string, Span>;

/** Wide enough for any adult. The Flutter app's wheels stop at a 120 cm waist, and would save a larger one as 120. */
export const siteSpan: Record<Site, Span> = {
  neckCircumference: { min: 10, max: 75, start: 40 },
  shoulderCircumference: { min: 60, max: 200, start: 115 },
  bustCircumference: { min: 50, max: 200, start: 95 },
  chestCircumference: { min: 50, max: 200, start: 105 },
  waistCircumference: { min: 40, max: 200, start: 80 },
  hipCircumference: { min: 50, max: 200, start: 95 },
  leftBicepCircumference: limb.bicep,
  rightBicepCircumference: limb.bicep,
  leftForearmCircumference: limb.forearm,
  rightForearmCircumference: limb.forearm,
  leftWristCircumference: limb.wrist,
  rightWristCircumference: limb.wrist,
  leftThighCircumference: limb.thigh,
  rightThighCircumference: limb.thigh,
  leftCalfCircumference: limb.calf,
  rightCalfCircumference: limb.calf,
  leftAnkleCircumference: limb.ankle,
  rightAnkleCircumference: limb.ankle,
};

/** What two wheels show: whole units, and tenths. */
export type Wheels = { whole: number; tenths: number };

/** The whole numbers a unit's wheel offers. */
export function wholes({ min, max }: Span, { perMetric }: Unit): number[] {
  const first = Math.round(min * perMetric);
  return Array.from({ length: Math.round(max * perMetric) - first + 1 }, (_, index) => first + index);
}

/** A stored figure on `unit`'s wheels, to the nearest tenth and kept between their ends. */
export function wheelsAt(metric: number, span: Span, unit: Unit): Wheels {
  const all = wholes(span, unit);
  const tenths = Math.min(Math.max(Math.round(metric * unit.perMetric * 10), all[0]! * 10), all.at(-1)! * 10 + 9);
  return { whole: Math.floor(tenths / 10), tenths: tenths % 10 };
}

export const metricOf = ({ whole, tenths }: Wheels, { perMetric }: Unit): number => (whole + tenths / 10) / perMetric;

/**
 * The figure the wheels open on: the latest one, as `unit` shows it, so that what is shown is what is
 * saved; else `span`'s start, on a whole number.
 */
export function openingFigure(latest: number | undefined, span: Span, unit: Unit): number {
  if (latest !== undefined) return metricOf(wheelsAt(latest, span, unit), unit);
  return Math.round(span.start * unit.perMetric) / unit.perMetric;
}

/** The latest figure among entries that are oldest first. */
export const latestOf = (entries: readonly BodyMeasurement[], field: Site | 'weightKg') => entries.findLast((entry) => entry[field] !== undefined)?.[field];

/** `picked`'s day at the time of day of `opened`, so the day's order is kept. */
export function onDay(picked: Date, opened: Date): Date {
  const date = new Date(picked);
  date.setHours(opened.getHours(), opened.getMinutes(), opened.getSeconds(), opened.getMilliseconds());
  return date;
}

export type Write = { path: string; stored: Stored };

type Log = {
  id: string;
  uid: string;
  date: Date;
  now: Date;
  entries: readonly BodyMeasurement[];
  /** The weigh-in's id in Apple Health, which keeps it from being saved there twice. */
  healthKitUuid?: string;
};

const newEntry = ({ id, uid, date, now }: Log): BodyMeasurement => ({ id, authorId: uid, date, source: 'manual', dateCreated: now });

/**
 * A new weigh-in, and the profile's weight and unit. The profile keeps its weight when a later
 * weigh-in is already logged: Flutter would set it back to an older one.
 */
export function weighInWrites(log: Log, weightKg: number, unit: NonNullable<User['submittedWeightUnitPreference']>): Write[] {
  const isLatest = !log.entries.some((entry) => entry.weightKg !== undefined && entry.date > log.date);
  return [
    { path: `${paths.measurements(log.uid)}/${log.id}`, stored: bodyMeasurement.encode({ ...newEntry(log), weightKg, healthKitUuid: log.healthKitUuid }) },
    {
      path: `users/${log.uid}`,
      stored: { ...(isLatest ? { [user.keys.submittedWeightKilograms]: weightKg } : {}), [user.keys.submittedWeightUnitPreference]: unit },
    },
  ];
}

/**
 * A reading of one site, on the day's entry when there is one, so logging twice in a day corrects it.
 * Only the reading is written then: the entry may have changed on another device.
 */
export function measurementWrite(log: Log, site: Site, centimeters: number): Write {
  const start = startOfDay(dayKeyOf(log.date));
  const end = startOfDay(addDays(dayKeyOf(log.date), 1));
  const sameDay = log.entries.find((entry) => !entry.deletedAt && entry.date >= start && entry.date < end);
  if (sameDay) return { path: `${paths.measurements(log.uid)}/${sameDay.id}`, stored: { [bodyMeasurement.keys[site]]: centimeters } };
  return { path: `${paths.measurements(log.uid)}/${log.id}`, stored: bodyMeasurement.encode({ ...newEntry(log), [site]: centimeters }) };
}

/** Takes one reading out of an entry, and leaves the entry's others. For a document that is there. */
export const readingRemoved = (uid: string, id: string, field: Site | 'weightKg' | 'bodyFatPercentage'): Write => ({
  path: `${paths.measurements(uid)}/${id}`,
  stored: { [bodyMeasurement.keys[field]]: removed },
});
