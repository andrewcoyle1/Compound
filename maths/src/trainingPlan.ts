import { addDays, daysBetween, isoWeekday } from './dayKey.ts';

/**
 * A plan for an Ironman 70.3, worked out from what someone does now. The same answers always give
 * the same plan. Times are minutes and weekdays run from 1, Monday, to 7. `docs/specs/training-plan.md` has the sources.
 */
export const TRAINING_PLAN = {
  /** A long run is at most this much longer than the longest of the four weeks before (Frandsen 2025). */
  longRunStep: 1.1,
  longRunWeeks: 4,
  /** The most time above easy, in the first part and in the race-ready part (Sellés-Pérez 2019). */
  hardShare: { build: 0.12, ready: 0.22, taper: 0.22 },
  /** A leg day is at least this many days before the long run (Doma 2019). */
  legDayGap: 2,
  /** What is left of the biggest week in each week of the taper: 41 to 60% less in all (Wang 2023). */
  longTaper: [0.75, 0.55],
  shortTaper: [0.6],

  // Everything below is Compound's own choice.
  leastWeeks: 8,
  /** A plan shorter than this has the short taper. */
  longTaperFrom: 12,
  /** The race-ready part, taper included. */
  readyWeeks: 13,
  easierEvery: 4,
  easier: 0.65,
  easierLongRun: 0.75,
  /** The share of a hard session that is hard: the rest is warming up, resting and cooling down. */
  hardPart: 0.4,
  /** Where swimming and running head. Riding gets the rest. */
  share: { swim: 0.25, run: 0.3 },
  longest: { ride: 210, run: 120 },
  longShare: { ride: 0.35, run: 0.25 },
  longShareAtStart: { ride: 0.4, run: 0.3 },
  /** Below these the plan says that the race will be much longer than anything trained for. */
  enough: { ride: 150, run: 90 },
  shortest: 20,
  most: { swim: 75, ride: 90, run: 70 },
  sessions: 3,
  brick: 20,
  /** Someone who has raced before practises the change from ride to run only this close to the race. */
  brickWeeksWhenRaced: 7,
  /** Weekly hours that grow by more than this a week, as a share of a usual week, get a warning. */
  steep: 0.1,
  leftOver: 60,
  liftMinutes: 50,
} as const;

export type PlanSport = 'swim' | 'ride' | 'run';
export type PlanPart = 'build' | 'ready' | 'taper';

export interface TrainingPlanInput {
  /** The plan starts on the first Monday from this day. */
  from: string;
  raceDay: string;
  /** Swimming, riding and running in a usual week now, and in the biggest week that fits. */
  usualMinutes: number;
  mostMinutes: number;
  /** The longest of each in the last four weeks. */
  longest: Record<PlanSport, number>;
  longRideDay: number;
  longRunDay: number;
  poolDays: readonly number[];
  liftDays: readonly number[];
  restDays: readonly number[];
  /** `time` adds a hard run to the race-ready part. */
  goal: 'finish' | 'time';
  racedBefore: boolean;
  /** Sports that hurt: they stay at what is done now, and easy. */
  careful: readonly PlanSport[];
  /** After a week or more off, the first week is an easier one. */
  afterBreak: boolean;
}

export interface PlanSession {
  day: string;
  kind: PlanSport | 'lift';
  effort: 'easy' | 'hard' | 'full' | 'light';
  minutes: number;
  isLong: boolean;
  /** A short run straight after the long ride. */
  isBrick: boolean;
}

export interface PlanWeek {
  number: number;
  monday: string;
  part: PlanPart;
  isEasier: boolean;
  /** Swimming, riding and running. Lifting is left out. */
  minutes: number;
  sessions: PlanSession[];
}

export type PlanWarning =
  | 'longRunStaysShort'
  | 'longRideStaysShort'
  | 'hoursGrowFast'
  /** The biggest week is longer than the plan can use. */
  | 'hoursLeftOver'
  | 'fewPoolDays'
  | 'legDayNearLongRun'
  | 'longDaysTogether';

export interface TrainingPlan {
  /** Empty when the race is too close to write a plan for. */
  weeks: PlanWeek[];
  warnings: PlanWarning[];
  /** The lifting day furthest from the long run, for legs. `null` when they are all too near it. */
  legDay: number | null;
}

interface Amounts {
  swim: number;
  ride: number;
  run: number;
  longRide: number;
  longRun: number;
}

const P = TRAINING_PLAN;
const five = (x: number) => Math.round(x / 5) * 5;
const between = (a: number, b: number, t: number) => a + (b - a) * t;
const unique = (days: readonly number[]) => [...new Set(days)].sort((a, b) => a - b);

export function trainingPlan(input: TrainingPlanInput): TrainingPlan {
  const start = addDays(input.from, (8 - isoWeekday(input.from)) % 7);
  const count = Math.floor(daysBetween(start, input.raceDay) / 7) + 1;
  const legDay = bestLegDay(input);
  if (count < P.leastWeeks) return { weeks: [], warnings: [], legDay };

  const taper = count < P.longTaperFrom ? P.shortTaper : P.longTaper;
  const lastFull = count - taper.length - 1;
  const isEasier = (n: number) =>
    (n === 1 && input.afterBreak) || (n > P.easierEvery - 1 && n <= lastFull - 2 && (lastFull - 2 - n) % P.easierEvery === 0);
  const full = Array.from({ length: lastFull }, (_, i) => i + 1).filter((n) => !isEasier(n));
  const now = amountsNow(input);
  const peak = amountsAtPeak(input, now);

  const runs: number[] = [Math.max(input.longest.run, P.shortest)];
  const weeks: PlanWeek[] = [];
  for (let n = 1; n < count; n++) {
    const part: PlanPart = n > lastFull ? 'taper' : n > count - P.readyWeeks ? 'ready' : 'build';
    // The first two full weeks are the same, and the last is the biggest.
    const step = Math.max(0, full.filter((f) => f <= n).length - 2) / (full.length - 2);
    let amounts = mix(now, peak, step);
    if (isEasier(n)) amounts = scale(amounts, P.easier, P.easierLongRun);
    if (part === 'taper') amounts = scale(peak, taper[n - lastFull - 1]!, taper[n - lastFull - 1]!);
    const limit = Math.floor(Math.max(...runs.slice(-P.longRunWeeks)) * P.longRunStep + 1e-9);
    amounts.longRun = Math.min(Math.max(five(amounts.longRun), P.shortest), limit);
    runs.push(amounts.longRun);
    weeks.push(fullWeek(input, { n, count, part, isEasier: isEasier(n), monday: addDays(start, 7 * (n - 1)) }, amounts));
  }
  endWithRace(input, weeks, addDays(start, 7 * (count - 1)), peak);
  return { weeks, warnings: warnings(input, weeks, legDay, full.length), legDay };
}

const total = (a: Amounts) => a.swim + a.ride + a.run;

function amountsNow(input: TrainingPlanInput): Amounts {
  const all = Math.max(input.usualMinutes, 3 * P.shortest);
  const pools = Math.min(unique(input.poolDays).length, P.sessions);
  const longRun = Math.max(P.shortest, Math.min(input.longest.run, all * P.longShareAtStart.run));
  const longRide = Math.max(P.shortest, Math.min(input.longest.ride, all * P.longShareAtStart.ride));
  const swim = pools * Math.min(Math.max(input.longest.swim, P.shortest), (all * P.share.swim) / Math.max(pools, 1));
  const run = Math.max(all * P.share.run, longRun);
  return fitted({ swim, run, ride: Math.max(all - swim - run, longRide), longRide, longRun });
}

function amountsAtPeak(input: TrainingPlanInput, now: Amounts): Amounts {
  const all = Math.max(input.mostMinutes, total(now));
  const isCareful = (sport: PlanSport) => input.careful.includes(sport);
  const pools = Math.min(unique(input.poolDays).length, P.sessions);
  const swim = isCareful('swim') ? now.swim : Math.max(now.swim, Math.min(all * P.share.swim, pools * P.most.swim));
  const run = isCareful('run') ? now.run : Math.max(now.run, all * P.share.run);
  const ride = isCareful('ride') ? now.ride : Math.max(now.ride, all - all * P.share.run - swim);
  const long = (sport: 'ride' | 'run', from: number) =>
    isCareful(sport) ? from : Math.max(from, Math.min(P.longest[sport], all * P.longShare[sport]));
  return fitted({ swim, ride, run, longRide: long('ride', now.longRide), longRun: long('run', now.longRun) });
}

/** No more riding and running than the long one and three others can hold. */
function fitted(a: Amounts): Amounts {
  const room = (long: number, most: number) => long + P.sessions * Math.min(most, long);
  return { ...a, ride: Math.min(a.ride, room(a.longRide, P.most.ride)), run: Math.min(a.run, room(a.longRun, P.most.run)) };
}

function mix(a: Amounts, b: Amounts, t: number): Amounts {
  return {
    swim: between(a.swim, b.swim, t),
    ride: between(a.ride, b.ride, t),
    run: between(a.run, b.run, t),
    longRide: between(a.longRide, b.longRide, t),
    longRun: between(a.longRun, b.longRun, t),
  };
}

function scale(a: Amounts, by: number, longRunBy: number): Amounts {
  return { swim: a.swim * by, ride: a.ride * by, run: a.run * by, longRide: a.longRide * by, longRun: a.longRun * longRunBy };
}

/** `minutes` in as few sessions as `most` allows. What is under twenty minutes is dropped, not padded. */
function split(minutes: number, most: number): number[] {
  if (minutes < P.shortest) return [];
  const count = Math.min(P.sessions, Math.ceil(minutes / most));
  return Array.from({ length: count }, () => Math.min(most, Math.max(P.shortest, five(minutes / count))));
}

interface WeekFacts {
  n: number;
  count: number;
  part: PlanPart;
  isEasier: boolean;
  monday: string;
}

/** A session before it has a day. */
type Loose = Omit<PlanSession, 'day'>;

function fullWeek(input: TrainingPlanInput, week: WeekFacts, a: Amounts): PlanWeek {
  const easy = (kind: PlanSport, minutes: number): Loose => ({ kind, effort: 'easy', minutes, isLong: false, isBrick: false });
  const longRide = Math.max(five(a.longRide), P.shortest);
  const hasBrick =
    week.part === 'ready' &&
    !week.isEasier &&
    (week.count - week.n) % 2 === 1 &&
    (!input.racedBefore || week.count - week.n < P.brickWeeksWhenRaced) &&
    !input.careful.includes('run') &&
    a.run - a.longRun >= 2 * P.brick;
  const rides = split(a.ride - longRide, Math.min(P.most.ride, longRide)).map((m) => easy('ride', m));
  const runs = split(a.run - a.longRun - (hasBrick ? P.brick : 0), Math.min(P.most.run, Math.max(a.longRun, P.shortest))).map(
    (m) => easy('run', m),
  );
  const pools = unique(input.poolDays);
  const swimCount = Math.min(pools.length, P.sessions, Math.floor(a.swim / P.shortest));
  const swims = Array.from({ length: swimCount }, () => easy('swim', five(a.swim / swimCount)));

  const all = [...rides, ...runs, ...swims].reduce((sum, s) => sum + s.minutes, longRide + a.longRun + (hasBrick ? P.brick : 0));
  let hard = P.hardShare[week.part] * all;
  const harden = (session: Loose | undefined, sport: PlanSport) => {
    if (!session || week.isEasier || input.careful.includes(sport) || session.minutes * P.hardPart > hard) return;
    session.effort = 'hard';
    hard -= session.minutes * P.hardPart;
  };
  harden(rides[0], 'ride');
  if (input.goal === 'time' && week.part !== 'build') harden(runs[0], 'run');

  const days = new Days(input, week.monday, bestLegDay(input));
  for (const day of liftDays(input, week)) {
    const effort = week.part === 'taper' || week.isEasier ? 'light' : 'full';
    days.put({ kind: 'lift', effort, minutes: P.liftMinutes, isLong: false, isBrick: false }, day);
  }
  days.put({ ...easy('ride', longRide), isLong: true }, input.longRideDay);
  days.put({ ...easy('run', a.longRun), isLong: true }, input.longRunDay);
  if (hasBrick) days.put({ ...easy('run', P.brick), isBrick: true }, input.longRideDay);
  for (const swim of swims) days.place(swim, pools);
  // Hard ones first, while there is the most room.
  for (const session of [...rides, ...runs].sort((x, y) => Number(y.effort === 'hard') - Number(x.effort === 'hard'))) {
    days.place(session);
  }
  return { number: week.n, monday: week.monday, part: week.part, isEasier: week.isEasier, minutes: all, sessions: days.sorted() };
}

function liftDays(input: TrainingPlanInput, week: WeekFacts): number[] {
  const days = unique(input.liftDays);
  return week.part === 'taper' ? days.slice(0, 1) : days;
}

/** Race week: short, with two days off before the last easy day. No lifting. */
const RACE_WEEK: readonly { before: number; kind: PlanSport; share: number }[] = [
  { before: 5, kind: 'ride', share: 0.075 },
  { before: 4, kind: 'swim', share: 0.05 },
  { before: 4, kind: 'run', share: 0.05 },
  { before: 3, kind: 'ride', share: 0.045 },
  { before: 1, kind: 'swim', share: 0.03 },
  { before: 1, kind: 'run', share: 0.03 },
];

/** Adds race week. Before a midweek race its first days fall in the week before, and take their place there. */
function endWithRace(input: TrainingPlanInput, weeks: PlanWeek[], monday: string, peak: Amounts): void {
  const last = RACE_WEEK.map(
    (s): PlanSession => ({
      day: addDays(input.raceDay, -s.before),
      kind: s.kind,
      effort: 'easy',
      minutes: Math.min(five(total(peak) * s.share), s.kind === 'run' ? Math.round(peak.longRun) : Infinity),
      isLong: false,
      isBrick: false,
    }),
  ).filter((s) => s.minutes >= 10 && (s.kind !== 'swim' || input.poolDays.length > 0));
  const before = weeks.pop()!;
  const firstDay = addDays(input.raceDay, -RACE_WEEK[0]!.before);
  const kept = before.sessions.filter((s) => s.day < firstDay);
  weeks.push(withSessions(before, [...kept, ...last.filter((s) => s.day < monday)]));
  const race: PlanWeek = { number: before.number + 1, monday, part: 'taper', isEasier: false, minutes: 0, sessions: [] };
  weeks.push(withSessions(race, last.filter((s) => s.day >= monday)));
}

function withSessions(week: PlanWeek, sessions: PlanSession[]): PlanWeek {
  return { ...week, sessions, minutes: sessions.reduce((sum, s) => sum + (s.kind === 'lift' ? 0 : s.minutes), 0) };
}

/** Puts a week's sessions on days: the days someone chose first, then wherever it costs least. */
class Days {
  private readonly placed: { weekday: number; session: Loose }[] = [];
  private readonly input: TrainingPlanInput;
  private readonly monday: string;
  private readonly legDay: number | null;

  constructor(input: TrainingPlanInput, monday: string, legDay: number | null) {
    this.input = input;
    this.monday = monday;
    this.legDay = legDay;
  }

  put(session: Loose, weekday: number): void {
    this.placed.push({ weekday, session });
  }

  place(session: Loose, among: readonly number[] = [1, 2, 3, 4, 5, 6, 7]): void {
    const open = among.filter((day) => !this.input.restDays.includes(day));
    const choices = open.length > 0 ? open : among;
    const costs = choices.map((day) => ({ day, cost: this.cost(session, day) }));
    this.put(session, costs.reduce((best, c) => (c.cost < best.cost ? c : best)).day);
  }

  /** How badly a session fits a day. The weights only put the rules in order. */
  private cost(session: Loose, day: number): number {
    const on = (weekday: number) => this.placed.filter((p) => p.weekday === weekday).map((p) => p.session);
    const today = on(day);
    const near = [...on(((day + 5) % 7) + 1), ...on((day % 7) + 1)];
    let cost = today.reduce((sum, s) => sum + s.minutes, 0) / 60;
    if (today.some((s) => s.kind === session.kind)) cost += 8;
    if (near.some((s) => s.kind === session.kind)) cost += 1;
    if (today.some((s) => s.isLong)) cost += 3;
    if (today.length >= 2) cost += 2;
    if (session.effort === 'hard') {
      if (today.some((s) => s.effort === 'hard' || s.isLong)) cost += 4;
      if (near.some((s) => s.effort === 'hard' || s.isLong)) cost += 2;
      // Running costs more for a day or two after leg training.
      if (session.kind === 'run' && this.legDay !== null && (day - this.legDay + 7) % 7 <= 1) cost += 4;
    }
    return cost;
  }

  sorted(): PlanSession[] {
    return this.placed
      .map(({ weekday, session }) => ({ day: addDays(this.monday, weekday - 1), ...session }))
      .sort((a, b) => a.day.localeCompare(b.day));
  }
}

/** Days from a weekday to the next long run. 0 is the same day. */
const beforeLongRun = (day: number, longRun: number) => (longRun - day + 7) % 7;

function bestLegDay(input: TrainingPlanInput): number | null {
  const far = unique(input.liftDays).filter((day) => beforeLongRun(day, input.longRunDay) >= P.legDayGap);
  return far.length === 0 ? null : far.reduce((a, b) => (beforeLongRun(b, input.longRunDay) > beforeLongRun(a, input.longRunDay) ? b : a));
}

function warnings(input: TrainingPlanInput, weeks: readonly PlanWeek[], legDay: number | null, full: number): PlanWarning[] {
  const longest = (kind: PlanSport) =>
    Math.max(...weeks.flatMap((w) => w.sessions.filter((s) => s.kind === kind && s.isLong).map((s) => s.minutes)));
  const usual = Math.max(input.usualMinutes, 3 * P.shortest);
  const found: [PlanWarning, boolean][] = [
    ['longRunStaysShort', longest('run') < P.enough.run],
    ['longRideStaysShort', longest('ride') < P.enough.ride],
    ['hoursGrowFast', (input.mostMinutes - usual) / (full - 2) > P.steep * usual],
    ['hoursLeftOver', input.mostMinutes - Math.max(...weeks.map((w) => w.minutes)) > P.leftOver],
    ['fewPoolDays', unique(input.poolDays).length < 2],
    ['legDayNearLongRun', input.liftDays.length > 0 && legDay === null],
    ['longDaysTogether', input.longRideDay === input.longRunDay],
  ];
  return found.filter(([, is]) => is).map(([warning]) => warning);
}
