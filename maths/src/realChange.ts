import { EIGHTY_PERCENT_Z } from './energyBalance.ts';
import { weighInVariance } from './weightTrend.ts';

/** For a change picked out of many: with more looked at, more wobbles pass 80%. */
export const NINETY_FIVE_PERCENT_Z = 1.96;

/**
 * Whether two estimates of one figure differ by more than their own uncertainty: the 80% interval of
 * their difference leaves out zero, or that of another `z`. The two are taken as independent.
 */
export function isRealChange(change: number, firstSD: number, lastSD: number, z = EIGHTY_PERCENT_Z): boolean {
  return Math.abs(change) > z * Math.hypot(firstSD, lastSD);
}

/**
 * The same for the weight trend. Each end is taken to be as unsure as one weigh-in there, which is the
 * careful side: the trend is surer than any one of its weigh-ins.
 */
export function isRealWeightChange(firstKg: number, lastKg: number, z = EIGHTY_PERCENT_Z): boolean {
  return isRealChange(lastKg - firstKg, Math.sqrt(weighInVariance(firstKg)), Math.sqrt(weighInVariance(lastKg)), z);
}

/** A change with its verdict. Show this change and no other: it is the one that was judged. */
export interface JudgedChange {
  /** Where the figure stood before. */
  start: number;
  change: number;
  /** Bigger than its give or take at 80%: the verdict beside a figure. */
  moved: boolean;
  /** Bigger than it at 95%: enough to be picked out of many. */
  isClear: boolean;
}

/** How many workouts, or readings, stand for each end. */
export const READINGS_PER_END = 3;
/** The fewest that leave the two ends apart. */
export const LEAST_READINGS = 2 * READINGS_PER_END;
/** How far apart two tests of one lift land with nothing changed, as a share of it: the median of 32 studies. */
export const LIFT_ERROR = 0.042;
/** The same for reps with nothing on the bar, and never under one rep. */
export const REPS_ERROR = 0.09;
export const LEAST_REPS_ERROR = 1;

/** How far off one tape reading is, in centimeters, for someone measuring themselves. */
export const TAPE_ERROR_CM = {
  neck: 0.7,
  chest: 1.5,
  waist: 1.2,
  hips: 1.1,
  bicep: 0.6,
  forearm: 0.5,
  wrist: 0.5,
  thigh: 1.2,
  calf: 0.85,
  ankle: 0.55,
} as const;

/** A week stands for its days once this many of them have steps. */
export const LEAST_STEP_DAYS = 4;
export const LEAST_STEP_WEEKS = 4;

const mean = (values: readonly number[]) => values.reduce((sum, value) => sum + value, 0) / values.length;

/** The readings' own error, from how far each lands from the one before: a steady climb adds little to it. */
function ownError(values: readonly number[]): number {
  let sum = 0;
  for (let i = 1; i < values.length; i++) sum += (values[i]! - values[i - 1]!) ** 2;
  return Math.sqrt(sum / (2 * (values.length - 1)));
}

function ends(values: readonly number[]): [first: number, last: number] {
  return [mean(values.slice(0, READINGS_PER_END)), mean(values.slice(-READINGS_PER_END))];
}

/**
 * A lift's estimated one-rep max, the best of each workout, oldest first: the last three against the
 * first three. It is judged as a share, so both ends are geometric means. Null under six workouts.
 */
export function liftChange(bests: readonly number[]): JudgedChange | null {
  if (bests.length < LEAST_READINGS) return null;
  const logs = bests.map(Math.log);
  const [first, last] = ends(logs);
  const sd = Math.max(LIFT_ERROR, ownError(logs)) / Math.sqrt(READINGS_PER_END);
  const start = Math.exp(first);
  return {
    start,
    change: Math.exp(last) - start,
    moved: isRealChange(last - first, sd, sd),
    isClear: isRealChange(last - first, sd, sd, NINETY_FIVE_PERCENT_Z),
  };
}

function endsChange(values: readonly number[], error: number): JudgedChange {
  const [first, last] = ends(values);
  const sd = Math.max(error, ownError(values)) / Math.sqrt(READINGS_PER_END);
  return judged(first, last, sd, sd);
}

function judged(first: number, last: number, firstSD: number, lastSD: number): JudgedChange {
  const change = last - first;
  return {
    start: first,
    change,
    moved: isRealChange(change, firstSD, lastSD),
    isClear: isRealChange(change, firstSD, lastSD, NINETY_FIVE_PERCENT_Z),
  };
}

/** The same for the most reps in a set with nothing on the bar. */
export function repsChange(bests: readonly number[]): JudgedChange | null {
  if (bests.length < LEAST_READINGS) return null;
  return endsChange(bests, Math.max(REPS_ERROR * mean(ends(bests)), LEAST_REPS_ERROR));
}

/**
 * One place on the tape, oldest first. Under six readings it is the last against the first, each as
 * unsure as the tape is there. Null under two.
 */
export function tapeChange(readings: readonly number[], errorCm: number): JudgedChange | null {
  if (readings.length < 2) return null;
  if (readings.length < LEAST_READINGS) return judged(readings[0]!, readings.at(-1)!, errorCm, errorCm);
  return endsChange(readings, errorCm);
}

/** Student's t for the same share as `z`, by its expansion in 1/df (Abramowitz and Stegun 26.7.5). */
export function studentT(z: number, df: number): number {
  const [z3, z5, z7] = [z ** 3, z ** 5, z ** 7];
  return (
    z +
    (z3 + z) / (4 * df) +
    (5 * z5 + 16 * z3 + 3 * z) / (96 * df ** 2) +
    (3 * z7 + 19 * z5 + 17 * z3 - 15 * z) / (384 * df ** 3)
  );
}

/**
 * Daily steps in one range against the range before. Each side is a list of weeks, and a week the steps
 * of its counted days. Weeks with under four such days are left out of the means and the verdict alike.
 * Null with under four weeks on either side.
 */
export function stepsChange(before: readonly (readonly number[])[], now: readonly (readonly number[])[]): JudgedChange | null {
  const [earlier, later] = [before, now].map((weeks) => weeks.filter((days) => days.length >= LEAST_STEP_DAYS).map(mean)) as [number[], number[]];
  if (Math.min(earlier.length, later.length) < LEAST_STEP_WEEKS) return null;
  const [first, last] = [mean(earlier), mean(later)];
  const squaredError = (weeks: number[], middle: number) =>
    weeks.reduce((sum, week) => sum + (week - middle) ** 2, 0) / (weeks.length - 1) / weeks.length;
  const [firstSD, lastSD] = [Math.sqrt(squaredError(earlier, first)), Math.sqrt(squaredError(later, last))];
  const df = earlier.length + later.length - 2;
  const change = last - first;
  return {
    start: first,
    change,
    moved: isRealChange(change, firstSD, lastSD, studentT(EIGHTY_PERCENT_Z, df)),
    isClear: isRealChange(change, firstSD, lastSD, studentT(NINETY_FIVE_PERCENT_Z, df)),
  };
}
