/** When to ask for a rating (`review_moment.dart`): the system's own prompt, and only after something went well. */
import { addDays } from '@/day';

export type ReviewMoment = { after: 'workout'; sessionsThisWeek: number; weeklyGoal: number } | { after: 'food'; daysInARow: number };

/** No second request within this, whether the first came from a moment or from Settings. */
const cooldown = 120 * 24 * 60 * 60 * 1000;
const foodStreakDays = 7;

/** Only the workout that reaches the week's goal earns it, and only the seventh day of logging, not each one after. */
export function shouldAsk(moment: ReviewMoment, { lastAskedAt, now }: { lastAskedAt: Date | undefined; now: Date }): boolean {
  if (lastAskedAt && now.getTime() - lastAskedAt.getTime() < cooldown) return false;
  return moment.after === 'food' ? moment.daysInARow === foodStreakDays : moment.weeklyGoal > 0 && moment.sessionsThisWeek === moment.weeklyGoal;
}

/** How many days in a row, ending with `today`, have something logged. */
export function daysInARow(loggedDays: Iterable<string>, today: string): number {
  const days = new Set(loggedDays);
  let count = 0;
  while (days.has(addDays(today, -count))) count++;
  return count;
}
