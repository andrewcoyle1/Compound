import { addDays, isoWeekday } from '@maths';
import { getCalendars } from 'expo-localization';

const two = (value: number) => `${value}`.padStart(2, '0');

/** The local calendar day an instant falls on, as `yyyy-MM-dd`: how the maths and the meal logs name a day. */
export const dayKeyOf = (date: Date) => `${`${date.getFullYear()}`.padStart(4, '0')}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;

/** Local midnight at the start of a day. */
export function startOfDay(dayKey: string): Date {
  const [year, month, day] = dayKey.split('-').map(Number) as [number, number, number];
  return new Date(year, month - 1, day);
}

export const isSameDay = (a: Date, b: Date) => dayKeyOf(a) === dayKeyOf(b);

/** The first day of the week on this device, 1 for Monday to 7 for Sunday. Expo's 1 is Sunday. */
export const firstWeekday = (): number => (((getCalendars()[0]?.firstWeekday ?? 2) + 5) % 7) + 1;

/** The seven days of a week from its first. */
export const daysFrom = (weekStart: string) => [0, 1, 2, 3, 4, 5, 6].map((days) => addDays(weekStart, days));

export { addDays, isoWeekday };
