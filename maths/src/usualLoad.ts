import { median } from './numbers.ts';

/** What a workout is held against: the same workout's last times. Every number is Compound's own choice. */
export const USUAL_LOAD = {
  /** How many of the last times the usual is the middle of. */
  times: 6,
  /** How many it takes before there is a usual. */
  least: 2,
  /** How near is "about your usual", as a share of it. */
  close: 0.05,
  /** After this many days without a workout, the first round back isn't compared. */
  breakDays: 21,
} as const;

/** The middle of the last times, or `null` until there are enough. `past` is in the order they were done. */
export function usualLoad(past: readonly number[]): number | null {
  if (past.length < USUAL_LOAD.least) return null;
  return median(past.slice(-USUAL_LOAD.times));
}

export function besideUsual(value: number, usual: number): 'about' | 'less' | 'more' {
  if (Math.abs(value - usual) <= usual * USUAL_LOAD.close) return 'about';
  return value < usual ? 'less' : 'more';
}
