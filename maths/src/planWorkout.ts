import type { PlanPhase, PlanSession, PlanSettings, PlanSport, PlanWeek, RaceDistance } from './trainingPlan.ts';
import { TRAINING_PLAN } from './trainingPlan.ts';

/**
 * What a planned session is made of, and how hard each part is for one person. Zone 1 and 2 are easy, 3 is steady,
 * 4 is at the threshold and 5 is above it. `docs/specs/training-plan.md` has the sources.
 */
export type Zone = 1 | 2 | 3 | 4 | 5;

/** What someone can hold for about an hour. Each is optional: without any, a target is an effort from 1 to 10. */
export interface PlanThresholds {
  /** Seconds for a kilometre. */
  runPace?: number;
  /** Watts. */
  ftp?: number;
  /** Seconds for 100 m. */
  swimPace?: number;
  heartRate?: { rest: number; max: number };
}

export interface ZoneTarget {
  /** How hard it feels, from 1 to 10. Always given. */
  effort: readonly [number, number];
  /** Seconds for a kilometre, or for 100 m in the pool, slower end first. */
  pace?: [number, number];
  watts?: [number, number];
  heartRate?: [number, number];
}

type Band = readonly [least: number, most: number];
type Bands = Readonly<Record<Zone, Band>>;

/**
 * Where each zone starts and ends. The three thresholds come from tests with published methods. The shares of them are
 * Compound's own choice, close to the tables coaches use: no trial sets them.
 */
export const PLAN_ZONES = {
  effort: { 1: [2, 3], 2: [3, 4], 3: [5, 6], 4: [7, 8], 5: [9, 9] } as Bands,
  /** Shares of threshold power. */
  ride: { 1: [0.45, 0.55], 2: [0.56, 0.75], 3: [0.76, 0.9], 4: [0.91, 1.05], 5: [1.06, 1.2] } as Bands,
  /** Shares of threshold speed. */
  run: { 1: [0.65, 0.78], 2: [0.78, 0.88], 3: [0.88, 0.95], 4: [0.95, 1.02], 5: [1.02, 1.12] } as Bands,
  swim: { 1: [0.8, 0.88], 2: [0.88, 0.94], 3: [0.94, 0.98], 4: [0.98, 1.02], 5: [1.02, 1.08] } as Bands,
  /** Shares of the way from resting to the highest heart rate (Karvonen). */
  heartRate: { 1: [0.5, 0.6], 2: [0.6, 0.7], 3: [0.7, 0.8], 4: [0.8, 0.9], 5: [0.9, 1] } as Bands,
} as const;

/** What to hold in a zone: a pace or power where the threshold is known, a heart rate where that is, and always an effort. */
export function zoneTarget(kind: PlanSport, zone: Zone, thresholds: PlanThresholds = {}): ZoneTarget {
  const target: ZoneTarget = { effort: PLAN_ZONES.effort[zone] };
  const [least, most] = PLAN_ZONES[kind][zone];
  const threshold = kind === 'run' ? thresholds.runPace : kind === 'swim' ? thresholds.swimPace : undefined;
  // A pace is time for a distance, so a share of the speed divides it.
  if (threshold && threshold > 0) target.pace = [Math.round(threshold / least), Math.round(threshold / most)];
  if (kind === 'ride' && thresholds.ftp && thresholds.ftp > 0) target.watts = [Math.round(thresholds.ftp * least), Math.round(thresholds.ftp * most)];
  const heart = thresholds.heartRate;
  if (heart && heart.max > heart.rest && heart.rest > 0) {
    const at = (share: number) => Math.round(heart.rest + (heart.max - heart.rest) * share);
    target.heartRate = [at(PLAN_ZONES.heartRate[zone][0]), at(PLAN_ZONES.heartRate[zone][1])];
  }
  return target;
}

export type WorkoutName = 'easy' | 'long' | 'offTheBike' | 'steady' | 'threshold' | 'short' | 'racePace' | 'longRacePace' | 'test';
export type WorkoutStepKind = 'warmUp' | 'steady' | 'work' | 'recover' | 'allOut' | 'coolDown';

export interface WorkoutStep {
  kind: WorkoutStepKind;
  minutes: number;
  zone: Zone;
}

export interface WorkoutPart {
  /** How many times the steps are done in a row. */
  repeat: number;
  steps: WorkoutStep[];
}

export interface Workout {
  name: WorkoutName;
  parts: WorkoutPart[];
  /** The minutes at zone 3 or above. */
  hardMinutes: number;
}

/** Everything here is Compound's own choice, except where a comment names a source. */
export const PLAN_WORKOUTS = {
  warmUp: 10,
  /** Minutes of one repeat. The threshold ride and run are the 8 minutes that did best in Seiler 2013. */
  repeat: {
    steady: { swim: 6, ride: 10, run: 8 },
    threshold: { swim: 4, ride: 8, run: 8 },
    short: { swim: 2, ride: 3, run: 3 },
    racePace: { swim: 8, ride: 15, run: 12 },
  },
  zone: { steady: 3, threshold: 4, short: 5 } as Record<'steady' | 'threshold' | 'short', Zone>,
  /** The zone someone races in. The short races are at the threshold and the long ones under it. */
  raceZone: { sprint: 4, olympic: 4, tenK: 4, half: 3, halfMarathon: 3, full: 3, marathon: 3 } as Record<RaceDistance, Zone>,
  /** Easy minutes between repeats. After a short repeat, as long as the repeat. */
  recover: { swim: 1, ride: 2, run: 2 },
  /** Before a 70.3, a full distance, a half marathon or a marathon: how often the long session carries the race effort, and the room it needs. */
  longRaceEvery: 2,
  longRaceRoom: 3,
  longRaceCoolDown: 5,
  /** Weeks between tests of the thresholds. */
  testEvery: 6,
  /**
   * A test, in minutes. Riding: 20 all out, and 95% of its power is the threshold (Karsten 2021 found that close to
   * critical power on average, and up to about 30 W off for one rider). Running and swimming: a long and a short
   * effort, which give the critical speed (Wakayoshi 1992; the runs are 12 and 3 minutes, as in the tests reviewed
   * in 2025, with half an hour between them).
   */
  test: {
    ride: { least: 50, warmUp: 15, efforts: [20], between: 0 },
    run: { least: 60, warmUp: 10, efforts: [12, 3], between: 30 },
    swim: { least: 30, warmUp: 8, efforts: [8, 4], between: 5 },
  },
} as const;

const step = (kind: WorkoutStepKind, minutes: number, zone: Zone): WorkoutPart => ({ repeat: 1, steps: [{ kind, minutes, zone }] });
const minutesOf = (parts: readonly WorkoutPart[]) => parts.reduce((sum, p) => sum + p.repeat * p.steps.reduce((all, s) => all + s.minutes, 0), 0);
const hardOf = (parts: readonly WorkoutPart[]) =>
  parts.reduce((sum, p) => sum + p.repeat * p.steps.reduce((all, s) => all + (s.zone >= 3 ? s.minutes : 0), 0), 0);
const finished = (name: WorkoutName, parts: WorkoutPart[]): Workout => ({ name, parts: parts.filter((p) => minutesOf([p]) > 0), hardMinutes: hardOf(parts) });

function easy(name: WorkoutName, minutes: number): Workout {
  const warmUp = Math.min(PLAN_WORKOUTS.warmUp, Math.floor(minutes / 4));
  return finished(name, [step('warmUp', warmUp, 1), step('steady', minutes - warmUp, 2)]);
}

/** Repeats that add up to the hard part of the session, with a warm-up before and a cool-down after in what is left. */
function repeats(kind: PlanSport, minutes: number, name: 'steady' | 'threshold' | 'short' | 'racePace', zone: Zone, hardPart: number): Workout {
  const W = PLAN_WORKOUTS;
  const work = Math.floor(minutes * hardPart);
  const count = Math.max(1, Math.floor(work / W.repeat[name][kind]));
  const each = Math.floor(work / count);
  const rest = name === 'short' ? each : W.recover[kind];
  const around = minutes - count * each - (count - 1) * rest;
  const warmUp = Math.ceil(around * 0.6);
  const set: WorkoutPart = { repeat: count - 1, steps: [{ kind: 'work', minutes: each, zone }, { kind: 'recover', minutes: rest, zone: 1 }] };
  return finished(name, [step('warmUp', warmUp, 2), set, step('work', each, zone), step('coolDown', around - warmUp, 1)]);
}

function test(kind: PlanSport, minutes: number): Workout {
  const { warmUp, efforts, between } = PLAN_WORKOUTS.test[kind];
  const parts = [step('warmUp', warmUp, 2)];
  efforts.forEach((effort, i) => {
    if (i > 0) parts.push(step('recover', between, 1));
    parts.push(step('allOut', effort, 5));
  });
  return finished('test', [...parts, step('coolDown', minutes - minutesOf(parts), 1)]);
}

/** The weeks that test the thresholds: the second week of each plan, then the week after an easier one, every six weeks or so. */
export function testWeeks(weeks: readonly PlanWeek[]): boolean[] {
  let since = 0;
  let inPlan = 0;
  return weeks.map((week, i) => {
    const before = weeks[i - 1];
    inPlan = !before || before.phase === 'recovery' || before.races.some((r) => r.priority === 'A') ? 1 : inPlan + 1;
    if (inPlan === 1) since = PLAN_WORKOUTS.testEvery;
    since += 1;
    const isBuilding = week.phase !== 'taper' && week.phase !== 'recovery' && !week.isEasier && week.races.length === 0;
    const isDue = inPlan === 2 || (inPlan > 2 && since > PLAN_WORKOUTS.testEvery && before!.isEasier);
    if (!isBuilding || !isDue) return false;
    since = 0;
    return true;
  });
}

const HARD_BY_PHASE: Record<PlanPhase, readonly ('steady' | 'threshold' | 'short' | 'racePace')[]> = {
  base: ['steady'],
  build: ['threshold', 'short'],
  specific: ['racePace'],
  taper: ['racePace'],
  recovery: ['steady'],
};

/**
 * What each session of a week is made of, in the order of the week's sessions. A lift has none. In a test week the
 * hard sessions become tests.
 */
export function weekWorkouts(weeks: readonly PlanWeek[], index: number, settings: PlanSettings = TRAINING_PLAN): (Workout | null)[] {
  const week = weeks[index]!;
  const isTestWeek = testWeeks(weeks)[index]!;
  const T = PLAN_WORKOUTS.test;
  const tested = new Set<PlanSport>();
  const names = HARD_BY_PHASE[week.phase];
  const name = names[week.number % names.length]!;
  const zone = name === 'racePace' ? PLAN_WORKOUTS.raceZone[week.toward!] : PLAN_WORKOUTS.zone[name];
  const isTest = (s: PlanSession, kind: PlanSport) => isTestWeek && !s.isFixed && !tested.has(kind) && s.minutes >= T[kind].least;

  const workouts = week.sessions.map((s): Workout | null => {
    if (s.kind === 'lift') return null;
    if (s.effort !== 'hard') return s.isBrick ? easy('offTheBike', s.minutes) : easy(s.isLong ? 'long' : 'easy', s.minutes);
    if (isTest(s, s.kind)) {
      tested.add(s.kind);
      return test(s.kind, s.minutes);
    }
    return repeats(s.kind, s.minutes, name, zone, settings.hardPart);
  });

  // Every other week of the last phase before a long race, the race effort moves from the midweek session into the
  // long one, which is where the race is. The week's hard minutes stay the same.
  if (week.phase === 'specific' && zone === 3 && week.number % PLAN_WORKOUTS.longRaceEvery === 0) {
    for (const kind of ['ride', 'run'] as const) {
      const hard = week.sessions.findIndex((s, i) => s.kind === kind && workouts[i]?.name === 'racePace');
      const long = week.sessions.findIndex((s) => s.kind === kind && s.isLong && s.effort === 'easy' && !s.isFixed);
      if (hard < 0 || long < 0) continue;
      const block = workouts[hard]!.hardMinutes;
      const minutes = week.sessions[long]!.minutes;
      if (minutes < block * PLAN_WORKOUTS.longRaceRoom) continue;
      const end = PLAN_WORKOUTS.longRaceCoolDown;
      workouts[hard] = easy('easy', week.sessions[hard]!.minutes);
      workouts[long] = finished('longRacePace', [
        step('warmUp', PLAN_WORKOUTS.warmUp, 1),
        step('steady', minutes - PLAN_WORKOUTS.warmUp - block - end, 2),
        step('work', block, zone),
        step('coolDown', end, 1),
      ]);
    }
  }
  return workouts;
}

/** The threshold power that a 20-minute all-out ride gives: 95% of its average power. */
export function ftpFromTwentyMinutes(watts: number): number {
  return Math.round(watts * 0.95);
}

export interface TestEffort {
  meters: number;
  seconds: number;
}

/**
 * The threshold pace that two all-out efforts give, as seconds for `per` metres: the critical speed is the extra
 * distance of the longer one over its extra time. `null` when the efforts cannot give one.
 */
export function thresholdPace(longer: TestEffort, shorter: TestEffort, per: 100 | 1000): number | null {
  const speed = (longer.meters - shorter.meters) / (longer.seconds - shorter.seconds);
  return Number.isFinite(speed) && speed > 0 && shorter.meters > 0 && shorter.seconds > 0 ? Math.round(per / speed) : null;
}
