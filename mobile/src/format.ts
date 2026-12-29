/** Figures with their units (`app_format.dart`). Weights and distances are stored in kilograms and meters. */
import { formatNumber, locale, t } from '@/l10n';

export type WeightUnit = 'kilograms' | 'pounds';
export type DistanceUnit = 'kilometers' | 'miles';

export const poundsPerKilogram = 2.20462;
const milesPerMeter = 0.000621371;

/** "12 g". No decimals from 10 g up. */
export const grams = (value: number) => t('unitGrams', { value: formatNumber(value, Math.abs(value) >= 10 ? 0 : 1) });

/** "3.2 mg". An amount in a unit that is written the same in every language. */
export const nutrient = (value: number, unit: string, digits = 1) => `${formatNumber(value, digits)}\u00A0${unit}`;

export const kcal = (value: number) => t('unitKcal', { value: formatNumber(value) });

/** A stored weight in the user's unit, for a chart's axis. */
export const inUnit = (kilograms: number, unit: WeightUnit) => (unit === 'pounds' ? kilograms * poundsPerKilogram : kilograms);
export const weightSymbol = (unit: WeightUnit) => (unit === 'pounds' ? 'lb' : 'kg');

/** "25 kg", from a figure already in the unit. */
export const amountIn = (value: number, unit: WeightUnit, digits = 2) => t(unit === 'pounds' ? 'unitPoundsShort' : 'unitKilogramsShort', { value: formatNumber(value, digits) });

export const weight = (kilograms: number, unit: WeightUnit, digits = 1): string => amountIn(inUnit(kilograms, unit), unit, digits);

/** "+0.3 kg", "−0.4 kg", "0 kg". Less than 0.05 kg either way has no sign, because it shows as 0. */
export function signedWeight(kilograms: number, unit: WeightUnit): string {
  const text = weight(Math.abs(kilograms), unit);
  if (kilograms > 0.04) return `+${text}`;
  return kilograms < -0.04 ? `−${text}` : text;
}

export const distance = (meters: number, unit: DistanceUnit) =>
  unit === 'miles'
    ? t('unitMilesShort', { value: formatNumber(meters * milesPerMeter, 1) })
    : t('unitKilometersShort', { value: formatNumber(meters / 1000, 1) });

/** "4:30", or "1:05:30" from an hour up. */
export function duration(seconds: number): string {
  const whole = Math.floor(seconds);
  const two = (value: number) => `${value}`.padStart(2, '0');
  const minutes = Math.floor(whole / 60);
  return minutes >= 60 ? `${Math.floor(minutes / 60)}:${two(minutes % 60)}:${two(whole % 60)}` : `${minutes}:${two(whole % 60)}`;
}

/** "December 26, 2026 at 6:05 PM" */
export const longDateTime = (date: Date) => date.toLocaleString(locale, { dateStyle: 'long', timeStyle: 'short' });

/** "Sat, Dec 26, 6:05 PM" */
export const shortDateTime = (date: Date) =>
  date.toLocaleString(locale, { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });

/** "Saturday, December 26, 2026" */
export const fullDate = (at: Date) => at.toLocaleDateString(locale, { dateStyle: 'full' });

/** "Dec 26, 2026" */
export const date = (at: Date) => at.toLocaleDateString(locale, { dateStyle: 'medium' });

/** "Dec 26" */
export const dayMonth = (date: Date) => date.toLocaleDateString(locale, { month: 'short', day: 'numeric' });

/** "12%" */
export const percent = (fraction: number, digits = 0) => `${formatNumber(fraction * 100, digits)}%`;

/** "6 PM", or "18" on a 24-hour clock. */
export const hourName = (hour: number) => new Date(2026, 0, 4, hour).toLocaleTimeString(locale, { hour: 'numeric' });

/** "Sunday" for 1, as Swift's Calendar counts. */
export const weekdayName = (weekday: number) => new Date(2026, 0, 3 + weekday).toLocaleDateString(locale, { weekday: 'long' });

/** "6:05 PM", or "18:05" on a 24-hour clock. */
export const time = (at: Date) => at.toLocaleTimeString(locale, { hour: 'numeric', minute: '2-digit' });

/** "6:05", or "18:05" on a 24-hour clock: for where there is no room to say which half of the day. */
export const clock = (at: Date) =>
  new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit' })
    .formatToParts(at)
    .map(({ type, value }) => (type === 'dayPeriod' ? '' : value))
    .join('')
    .trim();

/** For a figure that isn't known. */
export const placeholder = '—';

/** "5 minutes ago", "yesterday", "2 weeks ago". Days are the calendar's, so the evening before last is never "yesterday". */
export function timeAgo(at: Date, now: Date): string {
  const minutes = Math.floor((now.getTime() - at.getTime()) / 60_000);
  if (minutes < 1) return t('relativeSecondsAgo', { count: 0 });
  if (minutes < 60) return t('relativeMinutesAgo', { count: minutes });
  if (minutes < 24 * 60) return t('relativeHoursAgo', { count: Math.floor(minutes / 60) });
  const midnight = (date: Date) => Date.UTC(date.getFullYear(), date.getMonth(), date.getDate());
  const days = (midnight(now) - midnight(at)) / 86_400_000;
  if (days < 7) return t('relativeDaysAgo', { count: days });
  if (days < 30) return t('relativeWeeksAgo', { count: Math.floor(days / 7) });
  if (days < 365) return t('relativeMonthsAgo', { count: Math.floor(days / 30) });
  return t('relativeYearsAgo', { count: Math.floor(days / 365) });
}

/** Figures on a line that can break only after a dot, so each stays with its unit. */
export const unbroken = (figures: readonly string[]) => figures.map((figure) => figure.replaceAll(' ', '\u00a0')).join('\u00a0· ');
