import { addDays, daysBetween, isoWeekday } from './dayKey.ts';
import { adjustWeek, stoppedSports } from './planHealth.ts';
import type { PlanHealth } from './planHealth.ts';
import { TRAINING_PLAN, keepsCrossTraining, mainRaces } from './trainingPlan.ts';
import type { PlanSettings, PlanSport, PlanWeek, TrainingSeasonInput } from './trainingPlan.ts';

/**
 * When a plan should be written again, from what was really done. It only ever proposes: the person accepts a new plan
 * or keeps theirs. A missed session is never made up, and a plan never grows because someone did extra.
 * `docs/specs/training-plan.md` lists the rules.
 */
export interface DoneSession {
  day: string;
  kind: PlanSport;
  minutes: number;
}

/** How one week went. */
export interface PlanWeekState extends PlanHealth {
  monday: string;
  /** The day a proposal was turned down. */
  declinedOn?: string;
}

export type PlanAgainReason =
  /** Much less was done than planned. */
  | 'behind'
  /** Training stopped, or a sore spot stopped a sport. */
  | 'break';

export interface PlanProposal {
  reason: PlanAgainReason;
  /** The answers that change. The new plan is the old answers with these over them. */
  changes: Partial<TrainingSeasonInput> & Pick<TrainingSeasonInput, 'from' | 'races'>;
}

/** Every number here is Compound's own choice. None has a study behind it. */
export const PLAN_PROGRESS = {
  /** A week with less than this share of its minutes done is behind. */
  behind: 0.7,
  /** How many weeks in a row it takes. */
  weeks: 2,
  /** Days with no session before the plan is written again. `adjustWeek` eases a week up to the day before. */
  breakDays: 28,
  /** Days before another proposal once one was turned down. */
  quietDays: 14,
  /** A new plan looks this far back for the longest session of each sport: the long run's own four weeks. */
  longestDays: 28,
  /** A new plan starts from at least this share of the weeks before training fell away: what `adjustWeek` keeps after 14 to 27 days off. */
  afterBreak: 0.5,
} as const;

const SPORTS = ['swim', 'ride', 'run'] as const;
type BySport = Record<PlanSport, number>;

const downToFive = (minutes: number) => Math.floor(minutes / 5) * 5;
const mondayOf = (day: string) => addDays(day, 1 - isoWeekday(day));
const each = (value: (sport: PlanSport) => number): BySport => ({ swim: value('swim'), ride: value('ride'), run: value('run') });
const total = (by: BySport) => by.swim + by.ride + by.run;
const minutesOf = (sessions: readonly DoneSession[]) => each((sport) => sessions.reduce((sum, s) => sum + (s.kind === sport ? s.minutes : 0), 0));
const longestOf = (sessions: readonly DoneSession[]) => each((sport) => Math.max(0, ...sessions.filter((s) => s.kind === sport).map((s) => s.minutes)));

/**
 * The new plan to propose today, or `null` when the plan should go on. `weeks` are the plan's own, as `trainingSeason`
 * writes them from `answers`. `done` may reach back before the plan started.
 */
export function planCheck(
  answers: TrainingSeasonInput,
  weeks: readonly PlanWeek[],
  done: readonly DoneSession[],
  states: readonly PlanWeekState[],
  today: string,
  settings: PlanSettings = TRAINING_PLAN,
): PlanProposal | null {
  const G = PLAN_PROGRESS;
  // The next week that isn't for getting over a race. With none left, the season is over.
  const from = weeks.find((w) => w.monday >= today && w.phase !== 'recovery')?.monday;
  if (from === undefined) return null;
  if (states.some((s) => s.declinedOn !== undefined && daysBetween(s.declinedOn, today) < G.quietDays)) return null;

  const mains = mainRaces(answers.races);
  const past = mains.filter((r) => r.day < from);
  // A later race keeps what an earlier one in the season gave its plan.
  const season = {
    from,
    races: answers.races.filter((r) => r.day >= from),
    ...(mains.length > 0 ? { crossTrain: keepsCrossTraining(answers, settings) } : {}),
    racedBefore: answers.racedBefore || past.some((r) => settings.distances[r.distance].bricks),
  };

  const sessions = done.filter((s) => s.day <= today);
  const inWeek = (week: PlanWeek) => sessions.filter((s) => mondayOf(s.day) === week.monday);
  const stateOf = (week: PlanWeek): PlanHealth => states.find((s) => s.monday === week.monday) ?? {};
  const finished = weeks.filter((w) => addDays(w.monday, 6) < today);
  const recent = finished.slice(-G.weeks);
  const hasRecent = recent.length === G.weeks;

  const lastDay = sessions.reduce((last, s) => (s.day > last ? s.day : last), addDays(weeks[0]!.monday, -1));
  const isIdle = daysBetween(lastDay, today) >= G.breakDays;
  const wasIll = hasRecent && recent.every((w) => stateOf(w).illness !== undefined && inWeek(w).length === 0);
  if (isIdle || wasIll) {
    return { reason: 'break', changes: { ...season, ...startingFrom(answers, sessions, isIdle ? [] : recent, today), afterBreak: true } };
  }

  const hasSport = (sport: PlanSport) => weeks.some((w) => w.sessions.some((s) => s.kind === sport));
  const stopped = SPORTS.filter(
    (sport) => hasRecent && hasSport(sport) && !answers.careful.includes(sport) && recent.every((w) => stoppedSports(stateOf(w).sore ?? []).includes(sport)),
  );
  if (stopped.length > 0) {
    const lately = longestOf(sessions.filter((s) => daysBetween(s.day, today) < G.longestDays));
    const longest = each((sport) => (stopped.includes(sport) ? Math.min(answers.longest[sport], lately[sport]) : answers.longest[sport]));
    return { reason: 'break', changes: { ...season, careful: [...answers.careful, ...stopped], longest } };
  }

  const counted = lastCounted(finished);
  const isBehind =
    counted.length === G.weeks &&
    counted.every((week) => {
      const state = stateOf(week);
      // What counts as planned is the week as it was shown, which days off had already made smaller.
      const planned = adjustWeek(week, state).week.minutes;
      return state.illness === undefined && !state.sore?.length && total(minutesOf(inWeek(week))) < planned * G.behind;
    });
  if (!isBehind) return null;
  const afterBreak = counted.every((week) => inWeek(week).length === 0);
  return { reason: 'behind', changes: { ...season, ...startingFrom(answers, sessions, counted, today), afterBreak } };
}

/** The last finished weeks of this build that say how training goes: not an easier week, nor one with a race. */
function lastCounted(finished: readonly PlanWeek[]): PlanWeek[] {
  const build = finished.slice(finished.findLastIndex((w) => w.phase === 'recovery' || w.races.some((r) => r.priority === 'A')) + 1);
  return build.filter((w) => !w.isEasier && w.races.length === 0).slice(-PLAN_PROGRESS.weeks);
}

/**
 * Where the new plan starts: the average of the `low` weeks, and no less than half of the two trained weeks before
 * them, because two weeks off would otherwise start someone fit from nothing. It is never more than the old plan started from.
 */
function startingFrom(answers: TrainingSeasonInput, done: readonly DoneSession[], low: readonly PlanWeek[], today: string): Partial<TrainingSeasonInput> {
  const G = PLAN_PROGRESS;
  const average = (mondays: readonly string[]): BySport => {
    const all = minutesOf(done.filter((s) => mondays.includes(mondayOf(s.day))));
    return each((sport) => all[sport] / mondays.length);
  };
  const start = low[0]?.monday ?? today;
  const trained = [...new Set(done.filter((s) => s.day < start).map((s) => mondayOf(s.day)))].sort().slice(-G.weeks);
  const asked = answers.usualBySport ?? { swim: 0, ride: answers.usualMinutes, run: 0 };
  const usualBefore = trained.length > 0 ? average(trained) : asked;
  const half = each((sport) => usualBefore[sport] * G.afterBreak);
  const lately = low.length > 0 ? average(low.map((w) => w.monday)) : half;
  const by = total(lately) >= total(half) ? lately : half;

  const most = total(asked);
  const share = total(by) > most ? most / total(by) : 1;
  const usualBySport = each((sport) => downToFive(by[sport] * share));
  const usual = answers.usualBySport ? { usualBySport, usualMinutes: total(usualBySport) } : { usualMinutes: downToFive(total(by) * share) };

  const upTo = (day: string) => done.filter((s) => s.day <= day && daysBetween(s.day, day) < G.longestDays);
  const lastFour = upTo(today);
  if (lastFour.length > 0) return { ...usual, longest: longestOf(lastFour) };
  // Nothing in four weeks: half of the longest before that, or of the answers when nothing was ever done.
  const last = done.reduce((day, s) => (s.day > day ? s.day : day), '');
  const longest = last === '' ? answers.longest : longestOf(upTo(last));
  return { ...usual, longest: each((sport) => downToFive(longest[sport] * G.afterBreak)) };
}
