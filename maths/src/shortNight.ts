import { median } from './numbers.ts';

/** When a night was short enough to say so. Every number is Compound's own choice. */
export const SHORT_NIGHT = {
  /** Under this many minutes asleep... */
  under: 360,
  /** ...and at least this many fewer than usual. */
  lessThanUsual: 60,
  /** The usual is the middle of the nights before it, this far back... */
  windowNights: 28,
  /** ...and it takes this many before there is a usual. */
  leastNights: 14,
  /** Less than this is read as a watch that wasn't worn all night, not as a night. */
  leastMinutes: 120,
} as const;

/** A stretch asleep, in minutes on any one clock. */
export interface SleepSpan {
  start: number;
  end: number;
}

/** The minutes asleep between `start` and `finish`. A phone and a watch may both hold a night, so each minute counts once. */
export function minutesAsleep(spans: readonly SleepSpan[], start: number, finish: number): number {
  const inside = spans
    .map((s) => ({ start: Math.max(s.start, start), end: Math.min(s.end, finish) }))
    .filter((s) => s.end > s.start)
    .sort((a, b) => a.start - b.start);
  let total = 0;
  let counted = start;
  for (const span of inside) {
    total += Math.max(0, span.end - Math.max(span.start, counted));
    counted = Math.max(counted, span.end);
  }
  return total;
}

export interface PastNight {
  /** 1 is the night before last night. */
  nightsBefore: number;
  minutes: number;
}

export interface ShortNight {
  isShort: boolean;
  /** The minutes they usually sleep, or `null` until there are enough nights. */
  usual: number | null;
}

/** Whether last night was short. `lastNight` is its minutes asleep, 0 when none were found. `past` is in any order. */
export function shortNight(lastNight: number, past: readonly PastNight[]): ShortNight {
  const nights = past.filter(
    (n) =>
      n.nightsBefore >= 1 && n.nightsBefore <= SHORT_NIGHT.windowNights && n.minutes >= SHORT_NIGHT.leastMinutes,
  );
  if (nights.length < SHORT_NIGHT.leastNights) return { isShort: false, usual: null };
  const usual = median(nights.map((n) => n.minutes))!;
  const isShort =
    lastNight >= SHORT_NIGHT.leastMinutes &&
    lastNight < SHORT_NIGHT.under &&
    usual - lastNight >= SHORT_NIGHT.lessThanUsual;
  return { isShort, usual };
}
