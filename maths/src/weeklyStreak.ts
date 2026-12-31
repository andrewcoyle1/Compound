import { addDays, daysBetween, isoWeekday } from './dayKey.ts';

// The app's one streak: weeks in a row in which the user finished at least their weekly session goal. A
// rest day never breaks it, and neither does a week with nothing in it: only a week begun and left short does.

/** The user's weekly goal: 3 until they pick one, held to 1–7 whatever the document says. */
export const weeklySessionGoal = (stored: number | null | undefined): number => Math.min(Math.max(stored ?? 3, 1), 7);

/** The first day of `dayKey`'s week, for a week starting on `firstWeekday` (1 for Monday to 7 for Sunday). */
export const weekStartOf = (dayKey: string, firstWeekday: number): string =>
  addDays(dayKey, -((isoWeekday(dayKey) - firstWeekday + 7) % 7));

export type WeeklyStreak = {
  /**
   * Weeks the goal was met since the last short week, this week included once it is. A week under way does
   * not break it, and an empty one neither counts nor breaks it.
   */
  weeks: number;
  /** The longest run of met weeks. */
  best: number;
  sessionsThisWeek: number;
  /** Sessions still owed this week. */
  sessionsRemaining: number;
  goal: number;
  /** Days left in the week, today included. */
  daysRemaining: number;
  trainedToday: boolean;
  /**
   * `atRisk`: a streak to lose, a week begun, nothing logged today, and every day left is needed. `none`: no streak and
   * nothing logged this week.
   */
  state: 'met' | 'onTrack' | 'atRisk' | 'none';
};

/**
 * The streak as of `today`. `sessionDays` are the start days of the sessions that count: the user's own,
 * finished, not rest days, not deleted, not in the future. Past weeks are judged by today's `goal`,
 * because the app keeps no history of goal changes.
 */
export function weeklyStreak({ sessionDays, today, goal, firstWeekday }: {
  sessionDays: readonly string[];
  today: string;
  goal: number;
  firstWeekday: number;
}): WeeklyStreak {
  const perWeek = new Map<string, number>();
  for (const day of sessionDays) {
    const week = weekStartOf(day, firstWeekday);
    perWeek.set(week, (perWeek.get(week) ?? 0) + 1);
  }

  const thisWeek = weekStartOf(today, firstWeekday);
  // Only the weeks with something in them are read, so an empty one changes nothing.
  let weeks = 0;
  let best = 0;
  for (const week of [...perWeek.keys()].filter((key) => key <= thisWeek).sort()) {
    if (perWeek.get(week)! >= goal) weeks++;
    else if (week < thisWeek) weeks = 0;
    best = Math.max(best, weeks);
  }

  const sessionsThisWeek = perWeek.get(thisWeek) ?? 0;
  const sessionsRemaining = Math.max(goal - sessionsThisWeek, 0);
  const daysRemaining = 7 - daysBetween(thisWeek, today);
  const trainedToday = sessionDays.includes(today);
  const state = (): WeeklyStreak['state'] => {
    if (sessionsRemaining === 0) return 'met';
    if (weeks > 0 && sessionsThisWeek > 0 && !trainedToday && sessionsRemaining >= daysRemaining) return 'atRisk';
    return weeks === 0 && sessionsThisWeek === 0 ? 'none' : 'onTrack';
  };
  return { weeks, best, sessionsThisWeek, sessionsRemaining, goal, daysRemaining, trainedToday, state: state() };
}
