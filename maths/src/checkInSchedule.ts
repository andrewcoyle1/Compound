import { addDays, isoWeekday } from './dayKey.ts';
import type { LoggingBreak } from './expenditureSamples.ts';

/** `notDue`: done or skipped this week, or its day has not come. `inBreak`: logging is paused. */
export type CheckInState = 'notDue' | 'due' | 'inBreak';

/** The Monday of `dayKey`'s week, whatever weekday the user's calendar starts on. */
export const checkInWeekStart = (dayKey: string): string => addDays(dayKey, 1 - isoWeekday(dayKey));

/** Days from Monday for a weekday as the settings store it (1 = Sunday): Monday 0, Sunday 6. */
export const dayOffsetInWeek = (weekday: number): number => (((weekday - 2) % 7) + 7) % 7;

/**
 * Where `today`'s weekly check-in stands (docs/specs/weekly-check-in.md §4). Due from `checkInWeekday`
 * (1 = Sunday) through Sunday unless that week was completed or skipped; an open-ended break that has
 * begun holds it. When due, it is for the week starting `checkInWeekStart(today)`.
 */
export function checkInState({ today, checkInWeekday, lastCompletedWeekStart, lastSkippedWeekStart, loggingBreak }: {
  today: string;
  checkInWeekday: number;
  lastCompletedWeekStart?: string | null;
  lastSkippedWeekStart?: string | null;
  loggingBreak?: LoggingBreak | null;
}): CheckInState {
  if (loggingBreak && loggingBreak.endDay == null && loggingBreak.startDay <= today) return 'inBreak';
  if (isoWeekday(today) - 1 < dayOffsetInWeek(checkInWeekday)) return 'notDue';
  const weekStart = checkInWeekStart(today);
  return [lastCompletedWeekStart, lastSkippedWeekStart].some((done) => done != null && done >= weekStart) ? 'notDue' : 'due';
}
