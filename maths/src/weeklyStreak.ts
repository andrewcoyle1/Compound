import { addDays, daysBetween, isoWeekday } from './dayKey.ts';

// The app's one streak: weeks in a row in which the user finished at least their weekly session goal. A
// rest day never breaks it, and neither does a week with nothing in it: only a week begun and left short does,
// and only once there is no spare week left to fill it. A short week with a day of a break in it changes nothing.

/** Every fourth met week in a row earns a spare week. */
export const weeksPerSpare = 4;
/** The most spare weeks held at once. */
export const mostSpares = 2;

/** The user's weekly goal: 3 until they pick one, held to 1–7 whatever the document says. */
export const weeklySessionGoal = (stored: number | null | undefined): number => Math.min(Math.max(stored ?? 3, 1), 7);

/** The first day of `dayKey`'s week, for a week starting on `firstWeekday` (1 for Monday to 7 for Sunday). */
export const weekStartOf = (dayKey: string, firstWeekday: number): string =>
  addDays(dayKey, -((isoWeekday(dayKey) - firstWeekday + 7) % 7));

/** Days away from training: `from` is the first, and `until` the day back, which isn't one of them. */
export type TrainingBreak = { from: string; until: string };

export type WeeklyStreak = {
  /**
   * Weeks the goal was met since the last short week with no spare to fill it, this week included once it is. A
   * week under way does not break it, and an empty or filled one neither counts nor breaks it.
   */
  weeks: number;
  /** The longest run of met weeks. */
  best: number;
  /** Spare weeks held: one for every `weeksPerSpare` met weeks in a row, `mostSpares` at most. */
  spares: number;
  /** The first days of the short weeks a spare filled, oldest first. */
  filledWeeks: string[];
  /** This week met the goal and earned a spare. */
  earnedSpare: boolean;
  /** Met weeks still to go until the next spare. Null while as many are held as can be. */
  weeksToNextSpare: number | null;
  /** The run that last week ended by coming up short with no spare. 0 when it ended none. */
  endedLastWeek: number;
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
 * because the app keeps no history of goal changes. A week that meets the goal counts, break or not.
 */
export function weeklyStreak({ sessionDays, today, goal, firstWeekday, breaks = [] }: {
  sessionDays: readonly string[];
  today: string;
  goal: number;
  firstWeekday: number;
  breaks?: readonly TrainingBreak[];
}): WeeklyStreak {
  const perWeek = new Map<string, number>();
  for (const day of sessionDays) {
    const week = weekStartOf(day, firstWeekday);
    perWeek.set(week, (perWeek.get(week) ?? 0) + 1);
  }

  const isAway = (week: string) =>
    breaks.some(({ from, until }) => from < until && from < addDays(week, 7) && until > week);

  const thisWeek = weekStartOf(today, firstWeekday);
  const lastWeek = addDays(thisWeek, -7);
  // Only the weeks with something in them are read, so an empty one changes nothing and uses no spare.
  let weeks = 0;
  let best = 0;
  let spares = 0;
  let earnedSpare = false;
  let endedLastWeek = 0;
  const filledWeeks: string[] = [];
  for (const week of [...perWeek.keys()].filter((key) => key <= thisWeek).sort()) {
    if (perWeek.get(week)! >= goal) {
      weeks++;
      const earns = weeks % weeksPerSpare === 0 && spares < mostSpares;
      if (earns) spares++;
      if (week === thisWeek) earnedSpare = earns;
    } else if (week < thisWeek && !isAway(week)) {
      if (spares > 0) {
        spares--;
        filledWeeks.push(week);
      } else {
        if (week === lastWeek) endedLastWeek = weeks;
        weeks = 0;
      }
    }
    best = Math.max(best, weeks);
  }
  const weeksToNextSpare = spares < mostSpares ? weeksPerSpare - (weeks % weeksPerSpare) : null;

  const sessionsThisWeek = perWeek.get(thisWeek) ?? 0;
  const sessionsRemaining = Math.max(goal - sessionsThisWeek, 0);
  const daysRemaining = 7 - daysBetween(thisWeek, today);
  const trainedToday = sessionDays.includes(today);
  const state = (): WeeklyStreak['state'] => {
    if (sessionsRemaining === 0) return 'met';
    if (weeks > 0 && sessionsThisWeek > 0 && !trainedToday && !isAway(thisWeek) && sessionsRemaining >= daysRemaining) return 'atRisk';
    return weeks === 0 && sessionsThisWeek === 0 ? 'none' : 'onTrack';
  };
  return {
    weeks, best, spares, filledWeeks, earnedSpare, weeksToNextSpare, endedLastWeek,
    sessionsThisWeek, sessionsRemaining, goal, daysRemaining, trainedToday, state: state(),
  };
}
