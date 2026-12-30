/**
 * Day keys: "YYYY-MM-DD" in the user's own time zone. The caller turns timestamps into day keys
 * once, so nothing here meets a time zone or a clock. Keys compare in calendar order as strings.
 */
const DAY_MS = 86_400_000;

function utcMs(dayKey: string): number {
  const [y, m, d] = dayKey.split('-').map(Number) as [number, number, number];
  return Date.UTC(y, m - 1, d);
}

/** The day key `days` after `dayKey`, or before it when negative. */
export function addDays(dayKey: string, days: number): string {
  return new Date(utcMs(dayKey) + days * DAY_MS).toISOString().slice(0, 10);
}

/** Whole days from `from` to `to`, negative when `to` is earlier. */
export function daysBetween(from: string, to: string): number {
  return Math.round((utcMs(to) - utcMs(from)) / DAY_MS);
}

/** 1 for Monday to 7 for Sunday. */
export function isoWeekday(dayKey: string): number {
  return new Date(utcMs(dayKey)).getUTCDay() || 7;
}
