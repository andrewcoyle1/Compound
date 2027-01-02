import { addDays, daysBetween, isoWeekday } from './dayKey.ts';

/**
 * Which rules wrote a plan. A saved plan keeps this number, not its weeks, so raise it with any change here or in
 * `planWorkout.ts` that alters the weeks of a plan someone already has. `contracts/fixtures/plan-parity.json` shows when one does.
 */
export const PLAN_GENERATOR = 1;

export type PlanSport = 'swim' | 'ride' | 'run';
export type PlanPhase = 'base' | 'build' | 'specific' | 'taper' | 'recovery';
export type RaceDistance = 'sprint' | 'olympic' | 'half' | 'full' | 'tenK' | 'halfMarathon' | 'marathon';

/** What differs from one race distance to another. All of it is Compound's own choice. */
export interface DistanceSettings {
  /** Where the week's time heads. A sport at 0 is not trained. */
  share: Record<PlanSport, number>;
  /** The same for a running race whose plan keeps some riding and swimming. */
  crossShare: Record<PlanSport, number> | null;
  longest: { ride: number; run: number };
  /** The long session as a share of the biggest week. */
  longShare: { ride: number; run: number };
  /** Below these the plan says that the race will be much longer than anything trained for. */
  enough: { ride: number; run: number };
  /** Sessions a week beside the long one. For swimming, all of them. */
  sessions: Record<PlanSport, number>;
  leastWeeks: number;
  /** The weeks before the taper that are closest to the race. */
  specificWeeks: number;
  longTaper: boolean;
  /** Easy weeks after the race, before the next plan starts. */
  recoveryWeeks: number;
  /** A short run straight after the long ride. */
  bricks: boolean;
  /** The sport of the week's first hard session. */
  hardFirst: 'ride' | 'run';
}

export interface PlanSettings {
  /** A long run is at most this much longer than the longest of the four weeks before (Frandsen 2025). */
  longRunStep: number;
  longRunWeeks: number;
  /** The most time above easy. The taper keeps its hard sessions (Sellés-Pérez 2019, Wang 2023). */
  hardShare: Record<PlanPhase, number>;
  /** A leg day is at least this many days before the long run (Doma 2019). */
  legDayGap: number;
  /** What is left of the biggest week in each week of the taper: 41 to 60% less in all (Wang 2023). */
  longTaper: readonly number[];
  shortTaper: readonly number[];

  // Everything below is Compound's own choice.
  /** A plan shorter than this has the short taper. */
  longTaperFrom: number;
  easierEvery: number;
  easier: number;
  easierLongRun: number;
  /** The share of a hard session that is hard: the rest is warming up, resting and cooling down. */
  hardPart: number;
  /** The long session may be this much more of the first week than of the biggest. */
  longShareStartExtra: number;
  shortest: number;
  most: Record<PlanSport, number>;
  brick: number;
  /** Someone who has raced before practises the change from ride to run only this close to the race. */
  brickWeeksWhenRaced: number;
  /** Weekly hours that grow by more than this a week, as a share of a usual week, get a warning. */
  steep: number;
  /** Weekly running grows by at most this share of the first week, each week that grows. */
  runGrowth: number;
  /** How much of the week moves to a weak sport. */
  weakShift: number;
  /** What is left of the biggest week when the next plan of a season starts. */
  carry: number;
  /** Each week after a race, as a share of the next plan's first week. */
  recovery: readonly number[];
  leftOver: number;
  liftMinutes: number;
  /** A plan without a race. */
  ongoing: OngoingSettings;
  distances: Record<RaceDistance, DistanceSettings>;
}

/** All of it is Compound's own choice. */
export interface OngoingSettings {
  /** How many weeks are written. Then the person is asked again. */
  weeks: number;
  /** The weeks before the harder ones start. */
  baseWeeks: number;
  /** Weekly hours grow by about this share of a usual week, each week that grows. */
  growth: number;
  /** The biggest week is reached after at least this many weeks that grow. */
  leastSteps: number;
  /** The long session's share of the week when there is one sport. */
  aloneLongShare: number;
}

type DistanceOwn = Pick<DistanceSettings, 'longest' | 'enough' | 'leastWeeks' | 'specificWeeks' | 'longTaper' | 'recoveryWeeks'>;

const triathlon = (own: DistanceOwn, share = { swim: 0.25, ride: 0.45, run: 0.3 }): DistanceSettings => ({
  share,
  crossShare: null,
  longShare: { ride: 0.35, run: 0.25 },
  sessions: { swim: 3, ride: 3, run: 3 },
  bricks: true,
  hardFirst: 'ride',
  ...own,
});

const running = (own: DistanceOwn): DistanceSettings => ({
  share: { swim: 0, ride: 0, run: 1 },
  crossShare: { swim: 0.1, ride: 0.25, run: 0.65 },
  longShare: { ride: 0.2, run: 0.4 },
  sessions: { swim: 2, ride: 2, run: 4 },
  bricks: false,
  hardFirst: 'run',
  ...own,
});

/** The settings a plan has unless it is given others. `docs/specs/training-plan.md` has the sources. */
export const TRAINING_PLAN: PlanSettings = {
  longRunStep: 1.1,
  longRunWeeks: 4,
  hardShare: { base: 0.12, build: 0.16, specific: 0.22, taper: 0.22, recovery: 0 },
  legDayGap: 2,
  longTaper: [0.75, 0.55],
  shortTaper: [0.6],
  longTaperFrom: 12,
  easierEvery: 4,
  easier: 0.65,
  easierLongRun: 0.75,
  hardPart: 0.4,
  longShareStartExtra: 0.05,
  shortest: 20,
  most: { swim: 75, ride: 90, run: 70 },
  brick: 20,
  brickWeeksWhenRaced: 7,
  steep: 0.1,
  runGrowth: 0.1,
  weakShift: 0.05,
  carry: 0.75,
  recovery: [0.4, 0.6, 0.75, 0.9],
  leftOver: 60,
  liftMinutes: 50,
  ongoing: { weeks: 52, baseWeeks: 8, growth: 0.05, leastSteps: 8, aloneLongShare: 0.4 },
  distances: {
    sprint: triathlon({ longest: { ride: 90, run: 60 }, enough: { ride: 45, run: 30 }, leastWeeks: 6, specificWeeks: 4, longTaper: false, recoveryWeeks: 1 }),
    olympic: triathlon({ longest: { ride: 150, run: 90 }, enough: { ride: 90, run: 60 }, leastWeeks: 8, specificWeeks: 6, longTaper: false, recoveryWeeks: 1 }),
    half: triathlon({ longest: { ride: 210, run: 120 }, enough: { ride: 150, run: 90 }, leastWeeks: 8, specificWeeks: 6, longTaper: true, recoveryWeeks: 2 }),
    full: triathlon(
      { longest: { ride: 300, run: 150 }, enough: { ride: 240, run: 120 }, leastWeeks: 12, specificWeeks: 8, longTaper: true, recoveryWeeks: 4 },
      { swim: 0.2, ride: 0.5, run: 0.3 },
    ),
    tenK: running({ longest: { ride: 90, run: 75 }, enough: { ride: 0, run: 45 }, leastWeeks: 6, specificWeeks: 4, longTaper: false, recoveryWeeks: 1 }),
    halfMarathon: running({ longest: { ride: 120, run: 120 }, enough: { ride: 0, run: 90 }, leastWeeks: 8, specificWeeks: 6, longTaper: false, recoveryWeeks: 1 }),
    marathon: running({ longest: { ride: 120, run: 180 }, enough: { ride: 0, run: 150 }, leastWeeks: 10, specificWeeks: 6, longTaper: true, recoveryWeeks: 3 }),
  },
};

/**
 * The settings that may be changed, each with its least, its most and the step it is rounded to. The limits keep a
 * changed plan inside the published findings: a long run never grows faster, and no more of a week is hard.
 */
export const PLAN_LIMITS: Readonly<Record<string, readonly [least: number, most: number, step: number]>> = {
  longRunStep: [1, 1.1, 0],
  'hardShare.base': [0, 0.22, 0],
  'hardShare.build': [0, 0.22, 0],
  'hardShare.specific': [0, 0.22, 0],
  'hardShare.taper': [0, 0.22, 0],
  legDayGap: [1, 3, 1],
  easierEvery: [3, 5, 1],
  easier: [0.5, 0.8, 0],
  easierLongRun: [0.5, 0.9, 0],
  'most.swim': [30, 90, 5],
  'most.ride': [45, 120, 5],
  'most.run': [30, 90, 5],
  brick: [20, 30, 5],
  brickWeeksWhenRaced: [3, 12, 1],
  steep: [0.05, 0.15, 0],
  runGrowth: [0.03, 0.1, 0],
  weakShift: [0, 0.1, 0],
  carry: [0.5, 0.9, 0],
  liftMinutes: [20, 90, 5],
  'distance.longest.ride': [30, 360, 5],
  'distance.longest.run': [30, 180, 5],
  'distance.sessions.swim': [1, 4, 1],
  'distance.sessions.ride': [1, 4, 1],
  'distance.sessions.run': [1, 4, 1],
  'distance.leastWeeks': [6, 16, 1],
  'distance.specificWeeks': [2, 12, 1],
  'distance.recoveryWeeks': [0, 6, 1],
};

export type PlanSettingsChanges = { [K in keyof PlanSettings]?: PlanSettings[K] extends number ? number : PlanSettingsPart<PlanSettings[K]> };
type PlanSettingsPart<T> = T extends readonly unknown[] ? never : T extends object ? { [K in keyof T]?: PlanSettingsPart<T[K]> } : T;

/** `from` with `changes`, each held to its limits. A setting with no limit keeps its value. */
export function planSettings(changes: PlanSettingsChanges, from: PlanSettings = TRAINING_PLAN): PlanSettings {
  return changed(from, changes, '') as PlanSettings;
}

function changed(value: unknown, change: unknown, path: string): unknown {
  const limit = PLAN_LIMITS[path.replace(/^distances\.\w+/, 'distance')];
  if (typeof value === 'number') {
    if (!limit || typeof change !== 'number' || Number.isNaN(change)) return value;
    const stepped = limit[2] > 0 ? Math.round(change / limit[2]) * limit[2] : change;
    return Math.min(limit[1], Math.max(limit[0], stepped));
  }
  if (typeof value === 'boolean') return typeof change === 'boolean' ? change : value;
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return value;
  const changes = (change ?? {}) as Record<string, unknown>;
  return Object.fromEntries(Object.entries(value).map(([key, part]) => [key, changed(part, changes[key], path ? `${path}.${key}` : key)]));
}

/**
 * The same, from changes kept by their path, as a saved plan keeps them: `hardShare.base`, or
 * `distances.half.longest.ride`. `distance.longest.ride` changes every distance. A path that isn't a setting is ignored.
 */
export function planSettingsAt(paths: Readonly<Record<string, number>>, from: PlanSettings = TRAINING_PLAN): PlanSettings {
  const names = Object.keys(from.distances);
  const changes: Record<string, unknown> = {};
  // A change to every distance comes first, so that one distance's own wins.
  const isEvery = (path: string) => path.startsWith('distance.');
  const sorted = Object.keys(paths).sort((a, b) => Number(isEvery(b)) - Number(isEvery(a)));
  for (const path of sorted) {
    for (const full of isEvery(path) ? names.map((name) => path.replace('distance', `distances.${name}`)) : [path]) {
      const keys = full.split('.');
      const last = keys.pop()!;
      const at = keys.reduce((part, key) => (part[key] ??= {}) as Record<string, unknown>, changes);
      at[last] = paths[path];
    }
  }
  return planSettings(changes as PlanSettingsChanges, from);
}

const everyDistance = (change: (d: DistanceSettings) => PlanSettingsPart<DistanceSettings>): PlanSettingsChanges['distances'] =>
  Object.fromEntries(Object.entries(TRAINING_PLAN.distances).map(([name, d]) => [name, change(d)]));

/** Settings to start from. Each can be changed further with `planSettings`. */
export const PLAN_PROFILES = {
  standard: TRAINING_PLAN,
  /** For a first race, or after an injury: an easier week every third, less hard work and slower growth. */
  gentle: planSettings({
    easierEvery: 3,
    hardShare: { base: 0.08, build: 0.12, specific: 0.16, taper: 0.16 },
    runGrowth: 0.07,
    longRunStep: 1.08,
  }),
  /** For a full week: one session fewer of each sport, each a little longer. */
  littleTime: planSettings({
    most: { swim: 60, ride: 100, run: 75 },
    distances: everyDistance((d) => ({ sessions: { swim: d.sessions.swim - 1, ride: d.sessions.ride - 1, run: d.sessions.run - 1 } })),
  }),
} as const satisfies Record<string, PlanSettings>;

export interface FixedSession {
  /** The weekday, from 1, Monday. */
  day: number;
  kind: PlanSport;
  minutes: number;
  effort: 'easy' | 'hard';
}

export interface TrainingPlanInput {
  /** The plan starts on the first Monday from this day. */
  from: string;
  raceDay: string;
  distance: RaceDistance;
  /** Training in a usual week now, in the sports the plan has, and in the biggest week that fits. */
  usualMinutes: number;
  mostMinutes: number;
  /** A usual week by sport, where it is known. It is used in place of `usualMinutes`. */
  usualBySport?: Record<PlanSport, number>;
  /** The longest of each in the last four weeks. */
  longest: Record<PlanSport, number>;
  longRideDay: number;
  longRunDay: number;
  poolDays: readonly number[];
  liftDays: readonly number[];
  restDays: readonly number[];
  /** `time` adds a second hard session once the first part is over. */
  goal: 'finish' | 'time';
  racedBefore: boolean;
  /** Sports that hurt: they stay at what is done now, and easy. */
  careful: readonly PlanSport[];
  /** After a week or more off, the first week is an easier one. */
  afterBreak: boolean;
  /** A sport that gets more of the week. */
  weakSport?: PlanSport | null;
  /** Sessions that happen every week whatever the plan says: a run club, a group ride, a swim squad. */
  fixed?: readonly FixedSession[];
  /** A plan for a running race keeps some riding and swimming. */
  crossTrain?: boolean;
  /** The sports of a plan without a race: one, two or all three. It is used only when there are no races. */
  sports?: readonly PlanSport[];
}

export interface PlanSession {
  day: string;
  kind: PlanSport | 'lift';
  effort: 'easy' | 'hard' | 'full' | 'light';
  minutes: number;
  isLong: boolean;
  /** A short run straight after the long ride. */
  isBrick: boolean;
  /** One of the sessions someone does every week. */
  isFixed: boolean;
}

export interface SeasonRace {
  day: string;
  distance: RaceDistance;
  /** A is a race the plan is written for. B gets a few easy days. C is raced in the middle of training. */
  priority: 'A' | 'B' | 'C';
}

export interface PlanWeek {
  number: number;
  monday: string;
  phase: PlanPhase;
  /** The distance of the race the week builds to. After a race, the next one's. Left out without a race. */
  toward?: RaceDistance;
  isEasier: boolean;
  /** Swimming, riding and running. Lifting and races are left out. */
  minutes: number;
  sessions: PlanSession[];
  races: SeasonRace[];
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

export type TrainingSeasonInput = Omit<TrainingPlanInput, 'raceDay' | 'distance'> & { races: readonly SeasonRace[] };

export interface SeasonBlock {
  /** Left out of a plan without a race, which is one block. */
  race?: SeasonRace;
  /** The number of the block's first week. */
  firstWeek: number;
  warnings: PlanWarning[];
}

export type SeasonWarning = 'raceTooSoon' | 'raceOutsidePlan';

export interface TrainingSeason {
  /** Every week from the start to the last main race, recovery weeks included. Without a race, a year of them. */
  weeks: PlanWeek[];
  /** One for each main race, in order. A block with `raceTooSoon` has no weeks. */
  blocks: SeasonBlock[];
  warnings: SeasonWarning[];
  legDay: number | null;
}

interface Amounts {
  swim: number;
  ride: number;
  run: number;
  longRide: number;
  longRun: number;
}

const five = (x: number) => Math.round(x / 5) * 5;
const downToFive = (x: number) => Math.floor(x / 5) * 5;
const between = (a: number, b: number, t: number) => a + (b - a) * t;
const unique = (days: readonly number[]) => [...new Set(days)].sort((a, b) => a - b);
const total = (a: Amounts) => a.swim + a.ride + a.run;

/** A plan for one race, worked out from what someone does now. The same answers and settings always give the same plan. */
export function trainingPlan(input: TrainingPlanInput, settings: PlanSettings = TRAINING_PLAN): TrainingPlan {
  return new Planner(input, settings, settings.distances[input.distance], { day: input.raceDay, distance: input.distance }).plan();
}

/**
 * One plan for every race of a season. Each main race has its own build, with easy weeks after it, and the next
 * build starts from what the last one reached. Other races are fitted into the weeks they fall in. With no race at all
 * it is a year of `sports`, or nothing where there are none.
 */
export function trainingSeason(input: TrainingSeasonInput, settings: PlanSettings = TRAINING_PLAN): TrainingSeason {
  const { races: given, ...answers } = input;
  const races = [...given].sort((a, b) => a.day.localeCompare(b.day));
  const last = races.at(-1);
  const legDay = bestLegDay(input, settings);
  if (!last) {
    const sports = input.sports ?? [];
    if (sports.length === 0) return { weeks: [], blocks: [], warnings: [], legDay };
    const plan = new Planner(answers, settings, ongoingSettings(sports, settings)).ongoing();
    return { weeks: plan.weeks, blocks: [{ firstWeek: 1, warnings: plan.warnings }], warnings: [], legDay };
  }
  const mains = mainRaces(races);
  const crossTrain = keepsCrossTraining(input, settings);

  const weeks: PlanWeek[] = [];
  const blocks: SeasonBlock[] = [];
  const warnings: SeasonWarning[] = [];
  let from = input.from;
  let carried: Partial<TrainingPlanInput> = {};
  mains.forEach((race, i) => {
    const planner = new Planner({ ...answers, ...carried, from, crossTrain }, settings, settings.distances[race.distance], race);
    const plan = planner.plan();
    blocks.push({ race, firstWeek: weeks.length + 1, warnings: plan.warnings });
    if (plan.weeks.length === 0) {
      warnings.push('raceTooSoon');
      return;
    }
    weeks.push(...plan.weeks);
    from = addDays(plan.weeks.at(-1)!.monday, 7);
    const next = mains[i + 1];
    if (!next) return;
    carried = carriedOn(input, plan.weeks, settings, settings.distances[race.distance].bricks);
    const after = new Planner({ ...answers, ...carried, from, crossTrain }, settings, settings.distances[next.distance], next);
    for (let k = 0; k < settings.distances[race.distance].recoveryWeeks && addDays(from, 6) < next.day; k++) {
      weeks.push(after.easyWeek(from, settings.recovery[Math.min(k, settings.recovery.length - 1)]!));
      from = addDays(from, 7);
    }
  });

  const numbered = weeks.map((week, i) => ({ ...week, number: i + 1 }));
  for (const race of races.filter((r) => !mains.includes(r))) {
    const at = numbered.findIndex((w) => race.day >= w.monday && race.day <= addDays(w.monday, 6));
    if (at < 0) warnings.push('raceOutsidePlan');
    else numbered[at] = aroundRace(numbered[at]!, race, settings);
  }
  return { weeks: numbered, blocks, warnings: unique2(warnings), legDay };
}

/** The races a season is written for: every A race, or the last race when there is none. */
export function mainRaces(races: readonly SeasonRace[]): SeasonRace[] {
  const sorted = [...races].sort((a, b) => a.day.localeCompare(b.day));
  const chosen = sorted.filter((r) => r.priority === 'A');
  return chosen.length > 0 ? chosen : sorted.slice(-1);
}

/** Whether a season's running plans keep some riding and swimming: as asked, or because it has a triathlon. */
export function keepsCrossTraining(input: Pick<TrainingSeasonInput, 'races' | 'crossTrain'>, settings: PlanSettings = TRAINING_PLAN): boolean {
  return input.crossTrain ?? mainRaces(input.races).some((r) => settings.distances[r.distance].bricks);
}

/**
 * What a plan without a race has in place of a distance's settings: an Olympic triathlon's split and longest sessions,
 * with the time of a sport it doesn't have shared among the others. Running alone has a half marathon's longest run, and
 * riding alone a 70.3's longest ride.
 */
function ongoingSettings(sports: readonly PlanSport[], P: PlanSettings): DistanceSettings {
  const isAlone = unique2(sports).length === 1;
  const D = P.distances[!isAlone ? 'olympic' : sports[0] === 'run' ? 'halfMarathon' : 'half'];
  const all = SPORTS.reduce((sum, sport) => sum + (sports.includes(sport) ? D.share[sport] : 0), 0);
  const part = (sport: PlanSport) => (sports.includes(sport) ? D.share[sport] / all : 0);
  return {
    ...D,
    share: { swim: part('swim'), ride: part('ride'), run: part('run') },
    crossShare: null,
    longShare: isAlone ? { ride: P.ongoing.aloneLongShare, run: P.ongoing.aloneLongShare } : D.longShare,
    enough: { ride: 0, run: 0 },
    bricks: false,
    hardFirst: sports.includes('ride') ? 'ride' : 'run',
  };
}

const SPORTS = ['swim', 'ride', 'run'] as const;
const unique2 = <T>(items: readonly T[]) => [...new Set(items)];

/** Where the next plan of a season starts: a share of the biggest week of the one before. */
function carriedOn(input: TrainingSeasonInput, weeks: readonly PlanWeek[], P: PlanSettings, hasRaced: boolean): Partial<TrainingPlanInput> {
  const top = weeks.findLast((w) => w.phase !== 'taper')!;
  const of = (kind: PlanSport) => top.sessions.filter((s) => s.kind === kind);
  const sum = (kind: PlanSport) => five(of(kind).reduce((all, s) => all + s.minutes, 0) * P.carry);
  const longest = (kind: PlanSport) => five(Math.max(0, ...of(kind).map((s) => s.minutes)) * P.carry);
  const usualBySport = { swim: sum('swim'), ride: sum('ride'), run: sum('run') };
  return {
    usualBySport,
    usualMinutes: usualBySport.swim + usualBySport.ride + usualBySport.run,
    longest: { swim: longest('swim'), ride: longest('ride'), run: longest('run') },
    afterBreak: false,
    racedBefore: input.racedBefore || hasRaced,
  };
}

/**
 * A week with a race that the plan is not written for. Nothing else is done on the day. Before a B race the two days
 * before are halved and the day after is off, and nothing that week is hard. Before a C race only the day before is easy.
 */
function aroundRace(week: PlanWeek, race: SeasonRace, P: PlanSettings): PlanWeek {
  const isB = race.priority === 'B';
  const sessions = week.sessions
    .filter((s) => s.day !== race.day && !(isB && s.day === addDays(race.day, 1)))
    .map((s): PlanSession => {
      const before = daysBetween(s.day, race.day);
      const eased: PlanSession = s.effort === 'hard' && (isB || before === 1) ? { ...s, effort: 'easy' } : s;
      return isB && s.kind !== 'lift' && (before === 1 || before === 2) ? { ...eased, minutes: downToFive(s.minutes / 2), isLong: false } : eased;
    })
    .filter((s) => s.minutes >= P.shortest);
  return { ...withSessions(week, sessions), races: [...week.races, race] };
}

function withSessions(week: PlanWeek, sessions: PlanSession[]): PlanWeek {
  return { ...week, sessions, minutes: sessions.reduce((sum, s) => sum + (s.kind === 'lift' ? 0 : s.minutes), 0) };
}

interface WeekFacts {
  n: number;
  count: number;
  phase: PlanPhase;
  isEasier: boolean;
  monday: string;
  /** The most minutes it may come to. */
  most: number;
}

/** A session before it has a day. */
type Loose = Omit<PlanSession, 'day'>;

/** The last days before a race: short, with two days off before the last easy day. No lifting. */
const RACE_WEEK: readonly { before: number; kind: PlanSport; share: number }[] = [
  { before: 5, kind: 'ride', share: 0.075 },
  { before: 4, kind: 'swim', share: 0.05 },
  { before: 4, kind: 'run', share: 0.05 },
  { before: 3, kind: 'ride', share: 0.045 },
  { before: 1, kind: 'swim', share: 0.03 },
  { before: 1, kind: 'run', share: 0.03 },
];
const RUNNING_RACE_WEEK: typeof RACE_WEEK = [
  { before: 5, kind: 'run', share: 0.11 },
  { before: 3, kind: 'run', share: 0.1 },
  { before: 1, kind: 'run', share: 0.07 },
];

type Answers = Omit<TrainingPlanInput, 'raceDay' | 'distance'>;
type Race = Pick<SeasonRace, 'day' | 'distance'>;

class Planner {
  private readonly input: Answers;
  private readonly race: Race | undefined;
  private readonly P: PlanSettings;
  private readonly D: DistanceSettings;
  private readonly share: Record<PlanSport, number>;
  private readonly legDay: number | null;

  constructor(input: Answers, settings: PlanSettings, distance: DistanceSettings, race?: Race) {
    this.input = input;
    this.P = settings;
    this.D = distance;
    this.race = race;
    this.share = withWeakSport((input.crossTrain && this.D.crossShare) || this.D.share, input.weakSport ?? null, settings.weakShift);
    this.legDay = bestLegDay(input, settings);
  }

  /** The first Monday from the day it starts. */
  private get start(): string {
    return addDays(this.input.from, (8 - isoWeekday(this.input.from)) % 7);
  }

  /** Every week to the race. */
  plan(): TrainingPlan {
    const { input, P, D, legDay, start } = this;
    const count = Math.floor(daysBetween(start, this.race!.day) / 7) + 1;
    if (count < D.leastWeeks) return { weeks: [], warnings: [], legDay };

    const taper = D.longTaper && count >= P.longTaperFrom ? P.longTaper : P.shortTaper;
    const lastFull = count - taper.length - 1;
    const isEasier = (n: number) =>
      (n === 1 && input.afterBreak) || (n > P.easierEvery - 1 && n <= lastFull - 2 && (lastFull - 2 - n) % P.easierEvery === 0);
    const full = Array.from({ length: lastFull }, (_, i) => i + 1).filter((n) => !isEasier(n));
    const specificFrom = lastFull - D.specificWeeks;
    const phase = (n: number): PlanPhase => (n > lastFull ? 'taper' : n > specificFrom ? 'specific' : n > Math.ceil(specificFrom / 2) ? 'build' : 'base');
    const now = this.now();
    const peak = this.peak(now, full.length - 2);

    const runs: number[] = [Math.max(input.longest.run, P.shortest)];
    const weeks: PlanWeek[] = [];
    for (let n = 1; n < count; n++) {
      // The first two full weeks are the same, and the last is the biggest.
      const step = Math.max(0, full.filter((f) => f <= n).length - 2) / (full.length - 2);
      let amounts = mix(now, peak, step);
      let most = this.fits(now);
      if (isEasier(n)) amounts = scale(amounts, P.easier, P.easierLongRun);
      const limit = this.longRunLimit(runs);
      if (n > lastFull) {
        // The taper is a share of the biggest week as it was reached, which a slow start can leave short of the aim.
        const left = taper[n - lastFull - 1]!;
        amounts = scale({ ...peak, longRun: runs[lastFull]! }, left, left);
        most *= left;
      }
      amounts.longRun = Math.min(Math.max(five(amounts.longRun), P.shortest), limit);
      runs.push(amounts.longRun);
      weeks.push(this.week({ n, count, phase: phase(n), isEasier: isEasier(n), monday: addDays(start, 7 * (n - 1)), most }, amounts));
    }
    this.endWithRace(weeks, addDays(start, 7 * (count - 1)), total(peak), Math.max(...runs));
    return { weeks, warnings: this.warnings(weeks, full.length - 2), legDay };
  }

  /**
   * The weeks of a plan without a race. They grow to the biggest week and stay there, with an easier one every few
   * weeks. Someone who gives no more than a usual week stays where they are, long sessions and all.
   */
  ongoing(): TrainingPlan {
    const { input, P, legDay, start } = this;
    const O = P.ongoing;
    const isEasier = (n: number) => (n === 1 && input.afterBreak) || n % P.easierEvery === 0;
    const now = this.now();
    const wanted = Math.ceil((this.fits(now) - total(now)) / (O.growth * total(now)) - 1e-9);
    // Someone who wants many times what they do now still gets there within the year, and is told that it is fast.
    const steps = Math.min(Math.max(wanted, O.leastSteps), Math.floor(O.weeks / 2));
    const peak = input.mostMinutes > this.usual ? this.peak(now, steps) : now;

    const runs: number[] = [Math.max(input.longest.run, P.shortest)];
    const weeks: PlanWeek[] = [];
    let full = 0;
    for (let n = 1; n <= O.weeks; n++) {
      if (!isEasier(n)) full += 1;
      // The first two full weeks are the same, as in a plan for a race.
      let amounts = mix(now, peak, Math.min(1, Math.max(0, full - 2) / steps));
      if (isEasier(n)) amounts = scale(amounts, P.easier, P.easierLongRun);
      if (this.has('run')) {
        amounts.longRun = Math.min(Math.max(five(amounts.longRun), P.shortest), this.longRunLimit(runs));
        runs.push(amounts.longRun);
      }
      const phase = n > O.baseWeeks ? 'build' : 'base';
      weeks.push(this.week({ n, count: O.weeks, phase, isEasier: isEasier(n), monday: addDays(start, 7 * (n - 1)), most: this.fits(now) }, amounts));
    }
    return { weeks, warnings: this.warnings(weeks, steps), legDay };
  }

  /** The longest run the last few weeks allow. */
  private longRunLimit(runs: readonly number[]): number {
    return Math.floor(Math.max(...runs.slice(-this.P.longRunWeeks)) * this.P.longRunStep + 1e-9);
  }

  /** A week after a race: a share of where the plan starts, all of it easy. */
  easyWeek(monday: string, share: number): PlanWeek {
    const amounts = scale(this.now(), share, share);
    amounts.longRun = Math.max(five(amounts.longRun), this.P.shortest);
    return this.week({ n: 0, count: 0, phase: 'recovery', isEasier: true, monday, most: this.fits(this.now()) }, amounts);
  }

  private has(sport: PlanSport): boolean {
    return this.share[sport] > 0;
  }

  /** Minutes in a usual week, by whichever answer says it best. */
  private get usual(): number {
    const by = this.input.usualBySport;
    return by ? by.swim + by.ride + by.run : this.input.usualMinutes;
  }

  /** The swims a week has room for: one on each day with a pool or a swim that is fixed. */
  private pools(): number {
    const fixed = (this.input.fixed ?? []).filter((f) => f.kind === 'swim').map((f) => f.day);
    return this.has('swim') ? Math.min(unique([...this.input.poolDays, ...fixed]).length, this.D.sessions.swim) : 0;
  }

  private now(): Amounts {
    const { input, P, D, share } = this;
    const by = input.usualBySport;
    const all = Math.max(this.usual, 3 * P.shortest);
    const pools = this.pools();
    const long = (sport: 'ride' | 'run') => {
      const room = by ? by[sport] : all * (D.longShare[sport] + P.longShareStartExtra);
      return this.has(sport) ? Math.max(P.shortest, Math.min(input.longest[sport], room)) : 0;
    };
    const longRun = long('run');
    const longRide = long('ride');
    const swim = by
      ? Math.min(by.swim, pools * P.most.swim)
      : pools * Math.min(Math.max(input.longest.swim, P.shortest), (all * share.swim) / Math.max(pools, 1));
    const run = Math.max(by ? by.run : all * share.run, longRun);
    const ride = this.has('ride') ? Math.max(by ? by.ride : all - swim - run, longRide) : 0;
    return this.fitted({ swim, ride, run, longRide, longRun });
  }

  /** The biggest week. `steps` is how many weeks grow on the way to it. */
  private peak(now: Amounts, steps: number): Amounts {
    const { input, P, D, share } = this;
    const all = this.fits(now);
    const still = (sport: PlanSport) => input.careful.includes(sport) || !this.has(sport);
    const swim = still('swim') ? now.swim : Math.max(now.swim, Math.min(all * share.swim, this.pools() * P.most.swim));
    const run = still('run') ? now.run : Math.max(now.run, Math.min(all * share.run, now.run * (1 + P.runGrowth * steps)));
    const ride = still('ride') ? now.ride : Math.max(now.ride, all - run - swim);
    // A sport that is already past its share stays there, and the others then grow less, so that the week still fits.
    const grown = swim + ride + run - total(now);
    const kept = grown > 0 ? Math.max(0, 1 - Math.max(0, swim + ride + run - all) / grown) : 1;
    const fit = (to: number, from: number) => from + (to - from) * kept;
    const long = (sport: 'ride' | 'run', from: number) => (still(sport) ? from : Math.max(from, Math.min(D.longest[sport], all * D.longShare[sport])));
    return this.fitted({ swim: fit(swim, now.swim), ride: fit(ride, now.ride), run: fit(run, now.run), longRide: long('ride', now.longRide), longRun: long('run', now.longRun) });
  }

  /** The biggest week that fits: what was asked for, or what is done already where that is more. */
  private fits(now: Amounts): number {
    return Math.max(this.input.mostMinutes, total(now));
  }

  /** Takes five minutes at a time off the longest of `loose`, the last of them first, until `minutes` are gone or none can give. */
  private trim(loose: Loose[], minutes: number): void {
    for (let over = minutes; over > 0; over -= 5) {
      const longest = loose.reduce<Loose | undefined>((most, s) => (most && most.minutes > s.minutes ? most : s), undefined);
      if (!longest || longest.minutes - 5 < this.P.shortest) return;
      longest.minutes -= 5;
    }
  }

  /** No more riding and running than the long one and the other sessions can hold. */
  private fitted(a: Amounts): Amounts {
    const { P, D } = this;
    const room = (long: number, sport: 'ride' | 'run') => long + D.sessions[sport] * Math.min(P.most[sport], long);
    return { ...a, ride: Math.min(a.ride, room(a.longRide, 'ride')), run: Math.min(a.run, room(a.longRun, 'run')) };
  }

  /** `minutes` in as few sessions as `most` allows. What is under the shortest session is dropped, not padded. */
  private split(minutes: number, most: number, sessions: number): number[] {
    if (minutes < this.P.shortest || sessions < 1) return [];
    const count = Math.min(sessions, Math.ceil(minutes / most));
    return Array.from({ length: count }, () => Math.min(most, Math.max(this.P.shortest, five(minutes / count))));
  }

  private week(week: WeekFacts, a: Amounts): PlanWeek {
    const { input, P, D } = this;
    const careful = (sport: PlanSport) => input.careful.includes(sport);
    const easy = (kind: PlanSport, minutes: number): Loose => ({ kind, effort: 'easy', minutes, isLong: false, isBrick: false, isFixed: false });
    const longRide = this.has('ride') ? Math.max(five(a.longRide), P.shortest) : 0;
    const toRace = week.count - week.n;
    // The run off the bike is never longer than the long run.
    const brick = Math.min(P.brick, a.longRun);
    const hasBrick =
      (week.phase === 'build' || week.phase === 'specific') &&
      D.bricks &&
      !week.isEasier &&
      toRace % 2 === 1 &&
      (!input.racedBefore || toRace < P.brickWeeksWhenRaced) &&
      !careful('run') &&
      a.run - a.longRun >= 2 * brick;

    // The sessions someone does anyway come out of the week first.
    const left: Record<PlanSport, number> = { swim: a.swim, ride: a.ride - longRide, run: a.run - a.longRun - (hasBrick ? brick : 0) };
    const fixed: { day: number; session: Loose }[] = [];
    for (const f of input.fixed ?? []) {
      const minutes = downToFive(Math.min(f.minutes, left[f.kind], f.kind === 'run' ? Math.max(a.longRun, P.shortest) : Infinity));
      if (!this.has(f.kind) || minutes < P.shortest) continue;
      left[f.kind] -= minutes;
      const effort = f.effort === 'hard' && !week.isEasier && !careful(f.kind) ? 'hard' : 'easy';
      fixed.push({ day: f.day, session: { ...easy(f.kind, minutes), effort, isFixed: true } });
    }
    const room = (kind: PlanSport) => D.sessions[kind] - fixed.filter((f) => f.session.kind === kind).length;
    const rides = this.split(left.ride, Math.min(P.most.ride, longRide), room('ride')).map((m) => easy('ride', m));
    const runs = this.split(left.run, Math.min(P.most.run, Math.max(a.longRun, P.shortest)), room('run')).map((m) => easy('run', m));
    const pools = unique(input.poolDays);
    const swimCount = this.has('swim') ? Math.max(0, Math.min(pools.length, room('swim'), Math.floor(left.swim / P.shortest))) : 0;
    const swims = Array.from({ length: swimCount }, () => easy('swim', five(left.swim / swimCount)));

    const loose = [...rides, ...runs, ...swims, ...fixed.map((f) => f.session)];
    const sum = () => loose.reduce((minutes, s) => minutes + s.minutes, longRide + a.longRun + (hasBrick ? brick : 0));
    // Each session is rounded by itself, and together they can come to more than the person has.
    this.trim([...rides, ...runs, ...swims], sum() - week.most);
    const all = sum();
    let hard = fixed.reduce((rest, f) => rest - (f.session.effort === 'hard' ? f.session.minutes * P.hardPart : 0), P.hardShare[week.phase] * all);
    const harden = (session: Loose | undefined, sport: PlanSport) => {
      if (!session || week.isEasier || careful(sport) || session.minutes * P.hardPart > hard) return;
      session.effort = 'hard';
      hard -= session.minutes * P.hardPart;
    };
    const lists = { ride: rides, run: runs };
    const second = D.hardFirst === 'ride' || !this.has('ride') ? 'run' : 'ride';
    harden(lists[D.hardFirst][0], D.hardFirst);
    if (input.goal === 'time' && week.phase !== 'base') harden(lists[second].find((s) => s.effort === 'easy'), second);
    // The pool comes last: a hard swim is the least risky, and takes only what the ride and the run have left.
    if (this.D.share.swim > 0) harden(swims[0], 'swim');

    const days = new Days(input, week.monday, this.legDay);
    for (const day of unique(input.liftDays).slice(0, week.phase === 'taper' ? 1 : 7)) {
      const effort = week.phase === 'taper' || week.isEasier ? 'light' : 'full';
      days.put({ kind: 'lift', effort, minutes: P.liftMinutes, isLong: false, isBrick: false, isFixed: false }, day);
    }
    if (this.has('ride')) days.put({ ...easy('ride', longRide), isLong: true }, input.longRideDay);
    if (this.has('run')) days.put({ ...easy('run', a.longRun), isLong: true }, input.longRunDay);
    if (hasBrick) days.put({ ...easy('run', brick), isBrick: true }, input.longRideDay);
    for (const f of fixed) days.put(f.session, f.day);
    for (const swim of swims) days.place(swim, pools);
    // Hard ones first, while there is the most room.
    for (const session of [...rides, ...runs].sort((x, y) => Number(y.effort === 'hard') - Number(x.effort === 'hard'))) {
      days.place(session);
    }
    return { number: week.n, monday: week.monday, phase: week.phase, ...this.toward, isEasier: week.isEasier, minutes: all, sessions: days.sorted(), races: [] };
  }

  private get toward(): Pick<PlanWeek, 'toward'> {
    return this.race ? { toward: this.race.distance } : {};
  }

  /** Adds race week. Before a midweek race its first days fall in the week before, and take their place there. */
  private endWithRace(weeks: PlanWeek[], monday: string, biggest: number, longestRun: number): void {
    const { input, P } = this;
    const { day: raceDay, distance } = this.race!;
    const last = (this.has('ride') ? RACE_WEEK : RUNNING_RACE_WEEK)
      .map(
        (s): PlanSession => ({
          day: addDays(raceDay, -s.before),
          kind: s.kind,
          effort: 'easy',
          minutes: Math.min(five(biggest * s.share), s.kind === 'run' ? longestRun : Infinity),
          isLong: false,
          isBrick: false,
          isFixed: false,
        }),
      )
      .filter((s) => s.minutes >= P.shortest / 2 && (s.kind !== 'swim' || (this.has('swim') && input.poolDays.length > 0)));
    const before = weeks.pop()!;
    const firstDay = addDays(raceDay, -RACE_WEEK[0]!.before);
    const kept = before.sessions.filter((s) => s.day < firstDay);
    weeks.push(withSessions(before, [...kept, ...last.filter((s) => s.day < monday)]));
    const race: PlanWeek = { number: before.number + 1, monday, phase: 'taper', toward: distance, isEasier: false, minutes: 0, sessions: [], races: [] };
    weeks.push({ ...withSessions(race, last.filter((s) => s.day >= monday)), races: [{ day: raceDay, distance, priority: 'A' }] });
  }

  /** What the answers leave short. `steps` is how many weeks grow. */
  private warnings(weeks: readonly PlanWeek[], steps: number): PlanWarning[] {
    const { input, P, D, legDay } = this;
    const longest = (kind: PlanSport) =>
      Math.max(...weeks.flatMap((w) => w.sessions.filter((s) => s.kind === kind && s.isLong).map((s) => s.minutes)));
    const usual = Math.max(this.usual, 3 * P.shortest);
    const found: [PlanWarning, boolean][] = [
      ['longRunStaysShort', this.has('run') && longest('run') < D.enough.run],
      ['longRideStaysShort', this.has('ride') && longest('ride') < D.enough.ride],
      ['hoursGrowFast', (input.mostMinutes - usual) / steps > P.steep * usual],
      ['hoursLeftOver', input.mostMinutes - Math.max(...weeks.map((w) => w.minutes)) > P.leftOver],
      ['fewPoolDays', this.has('swim') && this.pools() < 2],
      ['legDayNearLongRun', this.has('run') && input.liftDays.length > 0 && legDay === null],
      ['longDaysTogether', this.has('ride') && this.has('run') && input.longRideDay === input.longRunDay],
    ];
    return found.filter(([, is]) => is).map(([warning]) => warning);
  }
}

/** `share` with some of the week moved to a weak sport, taken from the others in proportion. */
function withWeakSport(share: Record<PlanSport, number>, weak: PlanSport | null, shift: number): Record<PlanSport, number> {
  const others = weak === null ? 0 : 1 - share[weak];
  if (weak === null || share[weak] === 0 || others <= 0) return share;
  const moved = Math.min(shift, others);
  const part = (sport: PlanSport) => (sport === weak ? share[sport] + moved : share[sport] - (moved * share[sport]) / others);
  return { swim: part('swim'), ride: part('ride'), run: part('run') };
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

/** Puts a week's sessions on days: the days someone chose first, then wherever it costs least. */
class Days {
  private readonly placed: { weekday: number; session: Loose }[] = [];
  private readonly input: Pick<TrainingPlanInput, 'restDays'>;
  private readonly monday: string;
  private readonly legDay: number | null;

  constructor(input: Pick<TrainingPlanInput, 'restDays'>, monday: string, legDay: number | null) {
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

function bestLegDay(input: Pick<TrainingPlanInput, 'liftDays' | 'longRunDay'>, P: PlanSettings): number | null {
  const far = unique(input.liftDays).filter((day) => beforeLongRun(day, input.longRunDay) >= P.legDayGap);
  return far.length === 0 ? null : far.reduce((a, b) => (beforeLongRun(b, input.longRunDay) > beforeLongRun(a, input.longRunDay) ? b : a));
}
