import assert from 'node:assert/strict';
import { test } from 'node:test';
import { addDays, daysBetween, isoWeekday } from '../src/dayKey.ts';
import { PLAN_LIMITS, PLAN_PROFILES, TRAINING_PLAN as P, planSettings, trainingPlan, trainingSeason } from '../src/trainingPlan.ts';
import type {
  FixedSession,
  PlanSession,
  PlanSettings,
  PlanSettingsChanges,
  PlanWeek,
  RaceDistance,
  SeasonRace,
  TrainingPlanInput,
  TrainingSeasonInput,
} from '../src/trainingPlan.ts';

const base: TrainingPlanInput = {
  from: '2027-01-01',
  raceDay: '2027-07-11',
  distance: 'half',
  usualMinutes: 385,
  mostMinutes: 600,
  longest: { swim: 45, ride: 120, run: 75 },
  longRideDay: 6,
  longRunDay: 7,
  poolDays: [2, 4],
  liftDays: [1, 4],
  restDays: [5],
  goal: 'time',
  racedBefore: false,
  careful: [],
  afterBreak: false,
};
const plan = (change: Partial<TrainingPlanInput> = {}, settings?: PlanSettings) => trainingPlan({ ...base, ...change }, settings);
const cardio = (w: PlanWeek) => w.sessions.filter((s) => s.kind !== 'lift');
const long = (w: PlanWeek, kind: 'ride' | 'run') => w.sessions.find((s) => s.kind === kind && s.isLong)?.minutes ?? 0;
const of = (w: PlanWeek, kind: PlanSession['kind']) => w.sessions.filter((s) => s.kind === kind).reduce((sum, s) => sum + s.minutes, 0);
const hardMinutes = (w: PlanWeek, S: PlanSettings, isFixed: boolean) =>
  w.sessions.filter((s) => s.effort === 'hard' && s.isFixed === isFixed).reduce((sum, s) => sum + s.minutes * S.hardPart, 0);
const bricks = (weeks: PlanWeek[]) => weeks.filter((w) => w.sessions.some((s) => s.isBrick)).map((w) => w.number);
const phases = (weeks: PlanWeek[], phase: PlanWeek['phase']) => weeks.filter((w) => w.phase === phase).map((w) => w.number);
const RUNNING: readonly RaceDistance[] = ['tenK', 'halfMarathon', 'marathon'];

/** The rules that hold for every week of one plan, whatever the answers and the settings. `runs` carries the long runs so far. */
function weeksHold(input: TrainingPlanInput, S: PlanSettings, weeks: readonly PlanWeek[], runs: number[], why: string, hasRace = true): void {
  const swims = RUNNING.includes(input.distance) && !input.crossTrain;
  weeks.forEach((w, i) => {
    const isRaceWeek = hasRace && i === weeks.length - 1;
    assert.equal(isoWeekday(w.monday), 1, why);
    assert.equal(cardio(w).reduce((sum, s) => sum + s.minutes, 0), w.minutes, why);
    for (const s of w.sessions) {
      const into = daysBetween(w.monday, s.day);
      assert.ok(into >= 0 && into < 7 && s.day < input.raceDay, why);
      assert.ok(Number.isInteger(s.minutes) && s.minutes >= (s.day >= addDays(input.raceDay, -5) ? 10 : S.shortest), `${why} ${JSON.stringify(s)}`);
      if (swims) assert.ok(s.kind === 'run' || s.kind === 'lift', why);
    }
    if (isRaceWeek) return;
    // Nothing is over what the person said they have. Short sessions, and the ones they fixed, can't be made shorter.
    // A usual week counts as more where a sport in it is under its shortest session.
    const canGive = cardio(w).some((s) => !s.isLong && !s.isBrick && !s.isFixed && s.minutes >= S.shortest + 5);
    const usual = input.usualBySport ? input.usualBySport.swim + input.usualBySport.ride + input.usualBySport.run : input.usualMinutes;
    if (canGive) assert.ok(w.minutes <= Math.max(input.mostMinutes, usual + 2 * S.shortest) + 1e-9, `${why} ${w.minutes} minutes in week ${w.number}`);
    // A midweek race takes the end of the week before, long run and all.
    const longRun = long(w, 'run') || runs.at(-1)!;
    assert.ok(longRun <= Math.max(...runs.slice(-S.longRunWeeks)) * S.longRunStep + 1e-9, `${why} long run in week ${w.number}`);
    runs.push(longRun);
    for (const s of cardio(w)) {
      if (input.careful.includes(s.kind as 'run')) assert.equal(s.effort, 'easy', why);
      const weekday = isoWeekday(s.day);
      if (s.day >= addDays(input.raceDay, -5)) {
        assert.ok(s.kind !== 'run' || s.minutes <= Math.max(...runs), why);
        continue;
      }
      if (s.kind === 'run') assert.ok(s.minutes <= Math.max(longRun, S.shortest), `${why} ${JSON.stringify(s)}`);
      if (s.isFixed) assert.ok(input.fixed!.some((f) => f.day === weekday && f.kind === s.kind && f.minutes >= s.minutes), why);
      else if (s.kind === 'swim') assert.ok(input.poolDays.includes(weekday), why);
      else if (!s.isLong && !s.isBrick && input.restDays.length < 7) assert.ok(!input.restDays.includes(weekday), why);
    }
    // The week that a midweek race cuts short keeps the share it was planned with, and gains race week's first days.
    const isCut = w.sessions.some((s) => s.day >= addDays(input.raceDay, -5));
    for (const kind of ['swim', 'ride', 'run'] as const) {
      const others = cardio(w).filter((s) => s.kind === kind && !s.isLong && !s.isBrick);
      const planned = others.filter((s) => !s.isFixed).length;
      const room = Math.max(0, S.distances[input.distance].sessions[kind] - (others.length - planned));
      assert.ok(isCut || planned <= room, `${why} ${kind} sessions in week ${w.number}`);
    }
    const room = Math.max(0, S.hardShare[w.phase] * w.minutes - hardMinutes(w, S, true));
    assert.ok(isCut || hardMinutes(w, S, false) <= room + 1e-9, `${why} hard in week ${w.number}`);
    if (w.isEasier) assert.equal(hardMinutes(w, S, true) + hardMinutes(w, S, false), 0, why);
  });
}

function holds(input: TrainingPlanInput, S: PlanSettings = P, slack = 0): void {
  const { weeks } = trainingPlan(input, S);
  const why = JSON.stringify(input);
  weeks.forEach((w, i) => assert.equal(w.number, i + 1, why));
  weeksHold(input, S, weeks, [Math.max(input.longest.run, S.shortest)], why);
  if (weeks.length === 0) return;
  const lastFull = weeks.findLastIndex((w) => w.phase !== 'taper');
  assert.deepEqual(weeks.at(-1)!.races, [{ day: input.raceDay, distance: input.distance, priority: 'A' }], why);
  // Under five hours, leaving out what is shorter than twenty minutes moves the total too much to hold it to this.
  // A midweek race leaves race week too short to compare.
  // With no pool, race week loses its swims too.
  // A fixed session keeps its length in the taper.
  if (weeks[lastFull]!.minutes < 300 || isoWeekday(input.raceDay) < 6 || input.poolDays.length === 0 || input.fixed?.length) return;
  const taper = weeks.filter((w) => w.phase === 'taper');
  const cut = 1 - taper.reduce((sum, w) => sum + w.minutes, 0) / taper.length / weeks[lastFull]!.minutes;
  assert.ok(cut >= 0.41 - slack && cut <= 0.6 + slack, `${why} taper cut ${cut}`);
}

let seed = 7;
const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
const upTo = (a: number, b: number, step = 5) => a + step * Math.floor(random() * ((b - a) / step + 1));
const some = <T>(from: readonly T[], most: number) => from.filter(() => random() < most / from.length);
const oneOf = <T>(from: readonly T[]) => from[Math.floor(random() * from.length)]!;
const week = [1, 2, 3, 4, 5, 6, 7];
const DISTANCES = Object.keys(P.distances) as RaceDistance[];
const SPORTS = ['swim', 'ride', 'run'] as const;

function someone(): Omit<TrainingPlanInput, 'raceDay' | 'distance'> {
  const usualMinutes = upTo(120, 720);
  const fixed: FixedSession[] = some([0, 1, 2], 0.6).map(() => ({ day: upTo(1, 7, 1), kind: oneOf(SPORTS), minutes: upTo(20, 120), effort: oneOf(['easy', 'hard'] as const) }));
  return {
    from: addDays('2027-01-01', upTo(0, 130, 1)),
    usualMinutes,
    mostMinutes: usualMinutes + upTo(0, 360),
    ...(random() < 0.2 ? { usualBySport: { swim: upTo(0, 150), ride: upTo(0, 360), run: upTo(0, 240) } } : {}),
    longest: { swim: upTo(0, 90), ride: upTo(0, 240), run: upTo(0, 150) },
    longRideDay: upTo(1, 7, 1),
    longRunDay: upTo(1, 7, 1),
    poolDays: some(week, 3),
    liftDays: some(week, 2),
    restDays: some(week, 1),
    goal: random() < 0.5 ? 'finish' : 'time',
    racedBefore: random() < 0.5,
    careful: SPORTS.filter(() => random() < 0.15),
    afterBreak: random() < 0.2,
    weakSport: random() < 0.3 ? oneOf(SPORTS) : null,
    fixed,
    crossTrain: random() < 0.5,
  };
}

/** Settings changed at random, some of them to values far outside their limits. */
function someSettings(): PlanSettings {
  const changes: Record<string, unknown> = {};
  for (const [path, [least, most]] of Object.entries(PLAN_LIMITS)) {
    if (random() < 0.6) continue;
    const value = between(least - (most - least), most + (most - least), random());
    const keys = path.split('.');
    for (const name of keys[0] === 'distance' ? DISTANCES : [null]) {
      let at = name ? ((changes.distances ??= {}) as Record<string, Record<string, unknown>>)[name] ??= {} : changes;
      for (const key of keys.slice(name ? 1 : 0, -1)) at = (at[key] ??= {}) as Record<string, unknown>;
      at[keys.at(-1)!] = value;
    }
  }
  const distances = Object.fromEntries(DISTANCES.map((d) => [d, { ...(changes.distances as Record<string, object> | undefined)?.[d], longTaper: random() < 0.5, bricks: random() < 0.5 }]));
  return planSettings({ ...changes, distances } as PlanSettingsChanges, oneOf(Object.values(PLAN_PROFILES)));
}
const between = (a: number, b: number, t: number) => a + (b - a) * t;

test('the rules hold for four thousand different people, at every distance', () => {
  for (let i = 0; i < 4000; i++) holds({ ...someone(), raceDay: addDays('2027-07-05', upTo(0, 200, 1)), distance: i % 2 ? 'half' : oneOf(DISTANCES) });
});

// With few or short sessions, rounding each to five minutes moves the taper's share by a few points.
test('the rules hold under two thousand different settings', () => {
  for (let i = 0; i < 2000; i++) holds({ ...someone(), raceDay: addDays('2027-07-05', upTo(0, 200, 1)), distance: oneOf(DISTANCES) }, someSettings(), 0.03);
});

test('the plan runs from the next Monday to race week, and the same answers give the same plan', () => {
  const { weeks, warnings, legDay } = plan();
  assert.equal(weeks.length, 27);
  assert.equal(weeks[0]!.monday, '2027-01-04');
  assert.equal(weeks[26]!.monday, '2027-07-05');
  assert.equal(plan({ from: '2027-01-04' }).weeks[0]!.monday, '2027-01-04');
  assert.deepEqual(warnings, []);
  assert.equal(legDay, 1);
  assert.deepEqual(plan(), { weeks, warnings, legDay });
});

test('it starts at the usual week and ends at the biggest', () => {
  const { weeks } = plan();
  assert.deepEqual([weeks[0]!.minutes, long(weeks[0]!, 'ride'), long(weeks[0]!, 'run')], [385, 120, 75]);
  assert.deepEqual([weeks[23]!.minutes, long(weeks[23]!, 'ride'), long(weeks[23]!, 'run')], [600, 210, 120]);
  assert.deepEqual(weeks.filter((w) => w.isEasier).map((w) => w.number), [6, 10, 14, 18, 22]);
  assert.deepEqual([phases(weeks, 'base'), phases(weeks, 'build')], [[1, 2, 3, 4, 5, 6, 7, 8, 9], [10, 11, 12, 13, 14, 15, 16, 17, 18]]);
  assert.deepEqual([phases(weeks, 'specific'), phases(weeks, 'taper')], [[19, 20, 21, 22, 23, 24], [25, 26, 27]]);
});

test('each day someone chose is kept', () => {
  const first = plan().weeks[0]!;
  const on = (s: PlanSession) => isoWeekday(s.day);
  assert.deepEqual(first.sessions.filter((s) => s.kind === 'lift').map(on), [1, 4]);
  assert.deepEqual(first.sessions.filter((s) => s.kind === 'swim').map(on), [2, 4]);
  assert.deepEqual(first.sessions.filter((s) => s.isLong).map((s) => [s.kind, on(s)]), [['ride', 6], ['run', 7]]);
  // With every day off but the chosen ones, the other sessions still go somewhere.
  assert.ok(plan({ restDays: [1, 2, 3, 4, 5, 6, 7] }).weeks[0]!.sessions.some((s) => s.kind === 'run' && !s.isLong));
});

test('lifting goes light in the taper and stops in race week', () => {
  const lifts = (w: PlanWeek) => w.sessions.filter((s) => s.kind === 'lift').map((s) => s.effort);
  const { weeks } = plan();
  assert.deepEqual([23, 24, 25, 26].map((i) => lifts(weeks[i]!)), [['full', 'full'], ['light'], ['light'], []]);
  assert.deepEqual(lifts(weeks[5]!), ['light', 'light']);
});

test('before a midweek race the last days are still easy', () => {
  const { weeks } = plan({ raceDay: '2027-07-13' });
  const near = weeks.flatMap((w) => w.sessions).filter((s) => s.day >= '2027-07-08');
  assert.deepEqual(near.map((s) => [s.day, s.kind]), [['2027-07-08', 'ride'], ['2027-07-09', 'swim'], ['2027-07-09', 'run'], ['2027-07-10', 'ride'], ['2027-07-12', 'swim'], ['2027-07-12', 'run']]);
  assert.ok(near.every((s) => s.effort === 'easy' && !s.isLong));
});

test('a time goal adds hard runs, and only once the first part is over', () => {
  const hardRuns = (weeks: PlanWeek[]) => weeks.filter((w) => w.sessions.some((s) => s.kind === 'run' && s.effort === 'hard')).map((w) => w.number);
  assert.equal(hardRuns(plan().weeks)[0], 11);
  assert.deepEqual(hardRuns(plan({ goal: 'finish' }).weeks), []);
});

test('the run off the bike comes every other week, and later for someone who has raced', () => {
  assert.deepEqual(bricks(plan().weeks), [12, 16, 20, 24]);
  assert.deepEqual(bricks(plan({ racedBefore: true }).weeks), [24]);
  assert.deepEqual(bricks(plan({ careful: ['run'] }).weeks), []);
});

test('a sport that hurts stays where it is, and easy', () => {
  const { weeks } = plan({ careful: ['run'] });
  assert.equal(Math.max(...weeks.map((w) => long(w, 'run'))), 75);
  assert.equal(Math.max(...plan({ careful: ['ride'] }).weeks.map((w) => long(w, 'ride'))), 120);
  const swims = (i: number) => plan({ careful: ['swim'] }).weeks[i]!.sessions.filter((s) => s.kind === 'swim').map((s) => s.minutes);
  assert.deepEqual(swims(23), swims(0));
});

test('after a break the first week is an easier one', () => {
  const first = plan({ afterBreak: true }).weeks[0]!;
  assert.ok(first.isEasier && first.minutes < 300);
});

test('a race under eight weeks away gets no plan, and one under twelve a shorter taper', () => {
  assert.deepEqual(plan({ from: '2027-05-18' }).weeks, []);
  const short = plan({ from: '2027-05-17' }).weeks;
  assert.equal(short.length, 8);
  assert.equal(short.filter((w) => w.phase === 'taper').length, 2);
});

test('warnings say what the plan cannot do', () => {
  const warnings = (change: Partial<TrainingPlanInput>) => plan(change).warnings;
  assert.deepEqual(warnings({ usualMinutes: 180, mostMinutes: 240, longest: { swim: 20, ride: 60, run: 30 } }), ['longRunStaysShort', 'longRideStaysShort']);
  assert.deepEqual(warnings({ from: '2027-05-10', usualMinutes: 300, mostMinutes: 600 }), ['hoursGrowFast']);
  assert.deepEqual(warnings({ poolDays: [] }), ['fewPoolDays']);
  assert.deepEqual(warnings({ careful: ['ride'] }), ['longRideStaysShort', 'hoursLeftOver']);
  assert.deepEqual(warnings({ liftDays: [6] }), ['legDayNearLongRun']);
  assert.equal(plan({ liftDays: [6, 7] }).legDay, null);
  assert.deepEqual(warnings({ liftDays: [] }), []);
  assert.deepEqual(warnings({ longRideDay: 7 }), ['longDaysTogether']);
});

test('a setting is held to its limits, and one with no limit cannot be changed', () => {
  const S = planSettings({
    longRunStep: 1.5,
    easierEvery: 3.4,
    easier: Number.NaN,
    shortest: 5,
    hardShare: { base: -1, specific: 0.9, recovery: 0.5 },
    most: { run: 52 },
    distances: { half: { longest: { run: 500 }, sessions: { run: 9 }, longTaper: false, recoveryWeeks: 2.6 } },
  });
  assert.deepEqual([S.longRunStep, S.easierEvery, S.easier, S.shortest], [1.1, 3, P.easier, P.shortest]);
  assert.deepEqual(S.hardShare, { ...P.hardShare, base: 0, specific: 0.22 });
  assert.deepEqual(S.most, { ...P.most, run: 50 });
  const half = S.distances.half;
  assert.deepEqual([half.longest.run, half.sessions.run, half.longTaper, half.recoveryWeeks], [180, 4, false, 3]);
  assert.deepEqual([half.share, half.crossShare, S.longTaper], [P.distances.half.share, null, P.longTaper]);
  assert.deepEqual(S.distances.full, P.distances.full);
  assert.deepEqual(planSettings({}), P);
  // Changes go on top of the settings they are given.
  assert.equal(planSettings({ brick: 25 }, PLAN_PROFILES.gentle).easierEvery, 3);
  for (const [least, most, step] of Object.values(PLAN_LIMITS)) assert.ok(least < most && step >= 0);
});

test('the gentle profile rests more often and the little-time one has fewer sessions', () => {
  const gentle = plan({}, PLAN_PROFILES.gentle).weeks;
  assert.deepEqual(gentle.filter((w) => w.isEasier).map((w) => w.number), [4, 7, 10, 13, 16, 19, 22]);
  const rides = (settings: PlanSettings) => plan({ mostMinutes: 900 }, settings).weeks[23]!.sessions.filter((s) => s.kind === 'ride').length;
  assert.deepEqual([rides(P), rides(PLAN_PROFILES.littleTime)], [4, 3]);
  assert.deepEqual(PLAN_PROFILES.littleTime.distances.marathon.sessions, { swim: 1, ride: 1, run: 3 });
  assert.equal(PLAN_PROFILES.standard, P);
});

test('each distance has its own longest sessions and its own least weeks', () => {
  const top = (distance: RaceDistance, change: Partial<TrainingPlanInput> = {}) => {
    const { weeks } = plan({ distance, mostMinutes: 900, ...change });
    return [Math.max(...weeks.map((w) => long(w, 'ride'))), Math.max(...weeks.map((w) => long(w, 'run')))];
  };
  assert.deepEqual(top('sprint'), [120, 75]);
  assert.deepEqual(top('olympic'), [150, 90]);
  assert.deepEqual(top('half'), [210, 120]);
  assert.deepEqual(top('full'), [300, 150]);
  assert.deepEqual(top('marathon'), [0, 180]);
  // Six weeks is enough for a sprint and too few for an Olympic race.
  assert.equal(plan({ distance: 'sprint', from: '2027-05-31' }).weeks.length, 6);
  assert.equal(plan({ distance: 'olympic', from: '2027-05-31' }).weeks.length, 0);
  // Only the longer races have the three-week taper.
  assert.deepEqual(phases(plan({ distance: 'olympic' }).weeks, 'taper'), [26, 27]);
});

test('a running plan has only runs, its hard session is a run, and it can keep some riding and swimming', () => {
  const runner = { distance: 'marathon', raceDay: '2027-04-25', usualMinutes: 180, mostMinutes: 330, longest: { swim: 0, ride: 0, run: 80 } } as const;
  const { weeks, warnings } = plan(runner);
  assert.ok(weeks.every((w) => cardio(w).every((s) => s.kind === 'run')));
  assert.deepEqual([weeks[0]!.minutes, long(weeks[0]!, 'run'), weeks[12]!.minutes, long(weeks[12]!, 'run')], [180, 80, 325, 130]);
  assert.deepEqual(warnings, ['longRunStaysShort']);
  assert.equal(weeks[0]!.sessions.filter((s) => s.effort === 'hard').length, 1);
  assert.equal(weeks[7]!.sessions.filter((s) => s.effort === 'hard' && s.kind === 'run').length, 2);
  assert.deepEqual(weeks.at(-1)!.sessions.map((s) => [isoWeekday(s.day), s.kind]), [[2, 'run'], [4, 'run'], [6, 'run']]);
  assert.deepEqual(bricks(weeks), []);

  const crossed = plan({ ...runner, crossTrain: true, usualMinutes: 385, mostMinutes: 600 }).weeks;
  assert.ok(of(crossed[12]!, 'ride') > 0 && of(crossed[12]!, 'swim') > 0 && of(crossed[12]!, 'run') > of(crossed[12]!, 'ride'));
  assert.deepEqual(bricks(crossed), []);
  // With a time goal the second hard session is then a ride.
  assert.deepEqual(crossed[7]!.sessions.filter((s) => s.effort === 'hard').map((s) => s.kind).sort(), ['ride', 'run']);
  // A triathlon plan is the same with or without it.
  assert.deepEqual(plan({ crossTrain: true }), plan());
});

test('weekly running grows by a tenth of the first week at most', () => {
  const { weeks } = plan({ from: '2027-04-26', usualMinutes: 300, mostMinutes: 720 });
  assert.equal(weeks.length, 11);
  // Nine weeks to the biggest, one of them easier and the first two the same: six that grow. The riding takes the rest.
  assert.deepEqual([of(weeks[8]!, 'run'), of(weeks[8]!, 'ride')], [145, 420]);
  // The long run has its own rule. Growing more slowly, it becomes all the running there is.
  assert.equal(of(plan({ from: '2027-04-26', usualMinutes: 300, mostMinutes: 720 }, planSettings({ runGrowth: 0.03 })).weeks[8]!, 'run'), 120);
});

test('a weak sport gets more of the week', () => {
  const swim = (change: Partial<TrainingPlanInput>) => of(plan({ poolDays: [1, 2, 4], ...change }).weeks[23]!, 'swim');
  assert.deepEqual([swim({}), swim({ weakSport: 'swim' }), swim({ weakSport: 'run' })], [150, 180, 135]);
  // It changes nothing in a plan that has only that sport, or does not have it.
  const runner = { distance: 'tenK', usualMinutes: 180, mostMinutes: 300 } as const;
  assert.deepEqual(plan({ ...runner, weakSport: 'run' }), plan(runner));
  assert.deepEqual(plan({ ...runner, weakSport: 'swim' }), plan(runner));
});

test('a usual week by sport is where the plan starts', () => {
  const first = plan({ usualBySport: { swim: 60, ride: 240, run: 60 } }).weeks[0]!;
  assert.deepEqual([of(first, 'swim'), of(first, 'ride'), of(first, 'run'), long(first, 'run')], [60, 240, 60, 60]);
  // Riding is already past its share of the biggest week, so it stays and the others grow less.
  const top = plan({ usualBySport: { swim: 60, ride: 240, run: 60 }, mostMinutes: 420 }).weeks[23]!;
  assert.deepEqual([top.minutes, of(top, 'ride')], [420, 235]);
});

test('a session someone does every week keeps its day and comes out of the plan', () => {
  const club: FixedSession = { day: 3, kind: 'run', minutes: 60, effort: 'hard' };
  const { weeks } = plan({ fixed: [club] });
  const clubRun = (w: PlanWeek) => w.sessions.find((s) => s.isFixed)!;
  const withClub = weeks.filter((w) => w.sessions.some((s) => s.isFixed));
  assert.ok(withClub.every((w) => isoWeekday(clubRun(w).day) === 3 && clubRun(w).kind === 'run'));
  // It is left out of race week, and of a week whose long run is all its running.
  assert.deepEqual(weeks.filter((w) => !withClub.includes(w)).map((w) => w.number), [10, 27]);
  // It is as long as the week has room for, and easy in an easier week or where running hurts.
  assert.deepEqual([clubRun(weeks[0]!).minutes, clubRun(weeks[23]!).minutes, clubRun(weeks[0]!).effort, clubRun(weeks[5]!).effort], [40, 40, 'hard', 'easy']);
  assert.equal(clubRun(plan({ fixed: [club], careful: ['run'] }).weeks[0]!).effort, 'easy');
  assert.equal(weeks[23]!.minutes, plan().weeks[23]!.minutes);
  assert.equal(weeks.at(-1)!.sessions.some((s) => s.isFixed), false);
  // A swim squad counts as a pool day, and a sport the plan does not have is left out.
  const squad = plan({ poolDays: [], fixed: [{ day: 2, kind: 'swim', minutes: 45, effort: 'easy' }] });
  assert.deepEqual(squad.weeks[3]!.sessions.filter((s) => s.kind === 'swim').map((s) => [isoWeekday(s.day), s.minutes, s.isFixed]), [[2, 45, true]]);
  assert.ok(plan({ distance: 'tenK', fixed: [{ day: 2, kind: 'swim', minutes: 45, effort: 'easy' }] }).weeks.every((w) => of(w, 'swim') === 0));
  // As many fixed sessions as the plan has of that sport leave none to place.
  const three = plan({ fixed: [1, 2, 3].map((day) => ({ ...club, day, minutes: 20 })) }).weeks[23]!;
  assert.equal(three.sessions.filter((s) => s.kind === 'run' && !s.isFixed && !s.isLong && !s.isBrick).length, 0);
});

const season = (races: SeasonRace[], change: Partial<TrainingSeasonInput> = {}, settings?: PlanSettings) => {
  const { raceDay: _day, distance: _distance, ...answers } = base;
  return trainingSeason({ ...answers, races, ...change }, settings);
};
const half: SeasonRace = { day: '2027-07-11', distance: 'half', priority: 'A' };
const marathon: SeasonRace = { day: '2027-10-24', distance: 'marathon', priority: 'A' };

test('a season is one plan for each main race, with easy weeks between', () => {
  const { weeks, blocks, warnings, legDay } = season([marathon, half]);
  assert.deepEqual(blocks.map((b) => [b.race!.distance, b.firstWeek, b.warnings]), [['half', 1, []], ['marathon', 30, []]]);
  assert.deepEqual([weeks.length, warnings, legDay], [42, [], 1]);
  assert.deepEqual(weeks.map((w) => w.number), Array.from({ length: 42 }, (_, i) => i + 1));
  assert.deepEqual(weeks.slice(0, 27).map((w) => ({ ...w, races: [] })), plan().weeks.map((w) => ({ ...w, races: [] })));
  assert.deepEqual([weeks[26]!.races, weeks[41]!.races], [[half], [marathon]]);
  // Two easy weeks after a half, at 40% and 60% of where the next plan starts.
  assert.deepEqual(weeks.slice(27, 30).map((w) => [w.monday, w.phase, w.minutes]), [['2027-07-12', 'recovery', 150], ['2027-07-19', 'recovery', 275], ['2027-07-26', 'base', 460]]);
  assert.ok(weeks.slice(27, 29).every((w) => w.isEasier && w.sessions.every((s) => s.effort === 'easy' || s.effort === 'light')));
  // The marathon's plan starts at three quarters of the biggest week, keeps the riding and swimming, and builds the long run.
  assert.deepEqual([of(weeks[29]!, 'swim'), of(weeks[29]!, 'ride'), of(weeks[29]!, 'run'), long(weeks[29]!, 'run')], [120, 205, 135, 90]);
  assert.deepEqual([long(weeks[38]!, 'run'), bricks(weeks.slice(29))], [155, []]);
  // Someone who only runs gets no riding after all.
  assert.ok(season([marathon, half], { crossTrain: false }).weeks.slice(29).every((w) => of(w, 'ride') === 0));
});

test('with no main race the last one is planned for, and with no race there is no plan', () => {
  const late = season([{ ...half, priority: 'B' }, { day: '2027-04-18', distance: 'tenK', priority: 'C' }]);
  assert.deepEqual([late.blocks.length, late.blocks[0]!.race!.distance, late.weeks.length], [1, 'half', 27]);
  assert.deepEqual(season([]), { weeks: [], blocks: [], warnings: [], legDay: 1 });
});

test('a main race too soon after another gets no plan, and says so', () => {
  const soon = season([half, { day: '2027-08-22', distance: 'olympic', priority: 'A' }, marathon]);
  assert.deepEqual(soon.warnings, ['raceTooSoon']);
  assert.deepEqual(soon.blocks.map((b) => b.firstWeek), [1, 30, 30]);
  assert.deepEqual([soon.weeks.length, soon.weeks[29]!.phase], [42, 'base']);
  // Recovery stops where the next race's week begins.
  const close = season([half, { day: '2027-07-24', distance: 'sprint', priority: 'A' }]);
  assert.deepEqual([close.weeks.length, close.weeks[27]!.phase, close.warnings], [28, 'recovery', ['raceTooSoon']]);
  assert.deepEqual(season([{ ...half, day: '2027-02-07' }, { ...half, day: '2027-02-14' }]).warnings, ['raceTooSoon']);
});

test('other races are fitted into the week they fall in', () => {
  const tenK: SeasonRace = { day: '2027-04-18', distance: 'tenK', priority: 'C' };
  const olympic: SeasonRace = { day: '2027-05-29', distance: 'olympic', priority: 'B' };
  const { weeks, warnings } = season([half, tenK, olympic, { day: '2028-01-01', distance: 'tenK', priority: 'C' }]);
  const plain = plan().weeks;
  assert.deepEqual(warnings, ['raceOutsidePlan']);
  // A C race takes its day, and the day before is easy.
  assert.deepEqual(weeks[14]!.races, [tenK]);
  assert.equal(weeks[14]!.sessions.some((s) => s.day === tenK.day), false);
  assert.equal(weeks[14]!.minutes, plain[14]!.minutes - long(plain[14]!, 'run'));
  assert.ok(weeks[14]!.sessions.some((s) => s.effort === 'hard'));
  // A B race also gets two shorter days before it, a day off after it, and a week with nothing hard.
  const around = (day: string) => weeks[20]!.sessions.filter((s) => s.day === day);
  assert.deepEqual(weeks[20]!.races, [olympic]);
  assert.deepEqual([around('2027-05-29'), around('2027-05-30')], [[], []]);
  assert.ok(weeks[20]!.sessions.every((s) => s.effort !== 'hard' && !s.isLong));
  const before = (of: PlanWeek[]) => of[20]!.sessions.filter((s) => s.day === '2027-05-27' && s.kind !== 'lift').map((s) => s.minutes);
  assert.deepEqual(before(weeks), before(plain).map((m) => Math.floor(m / 10) * 5));
  // A hard session the day before a C race is made easy.
  const day = plain[15]!.sessions.find((s) => s.effort === 'hard')!.day;
  const eased = season([half, { day: addDays(day, 1), distance: 'tenK', priority: 'C' }]).weeks[15]!;
  assert.ok(eased.sessions.filter((s) => s.day === day).every((s) => s.effort !== 'hard'));
});

test('the rules hold for a thousand different seasons', () => {
  for (let i = 0; i < 1000; i++) {
    const S = i % 2 ? P : someSettings();
    const person = someone();
    const days = [upTo(60, 200, 1), upTo(210, 330, 1), upTo(340, 420, 1)].map((d) => addDays('2027-01-01', d));
    const races: SeasonRace[] = some(days, 2.4).map((day) => ({ day, distance: oneOf(DISTANCES), priority: 'A' }));
    for (const priority of ['B', 'C'] as const) if (random() < 0.6) races.push({ day: addDays('2027-01-20', upTo(0, 380, 1)), distance: oneOf(DISTANCES), priority });
    const { weeks, blocks } = trainingSeason({ ...person, races }, S);
    const why = JSON.stringify({ person, races });
    weeks.forEach((w, n) => {
      assert.equal(w.number, n + 1, why);
      assert.ok(n === 0 || daysBetween(weeks[n - 1]!.monday, w.monday) >= 7, why);
      assert.equal(cardio(w).reduce((sum, s) => sum + s.minutes, 0), w.minutes, why);
      assert.ok(w.sessions.every((s) => !w.races.some((r) => r.day === s.day)), why);
      assert.ok(w.phase !== 'recovery' || w.sessions.every((s) => s.effort === 'easy' || s.effort === 'light'), why);
    });
    // The first main race's weeks hold every rule of a plan for that race alone.
    const first = blocks.find((b) => b.race?.priority === 'A');
    if (!first || first.firstWeek !== 1) continue;
    const end = weeks.findIndex((w) => w.races.includes(first.race!));
    const crossTrain = person.crossTrain ?? false;
    const input = { ...person, raceDay: first.race!.day, distance: first.race!.distance, crossTrain };
    if (end >= 0) weeksHold(input, S, weeks.slice(0, end + 1), [Math.max(person.longest.run, S.shortest)], why);
  }
});

const year = (sports: readonly ('swim' | 'ride' | 'run')[], change: Partial<TrainingSeasonInput> = {}, settings?: PlanSettings) =>
  season([], { goal: 'finish', sports, ...change }, settings);

test('without a race the plan is a year that builds to the most someone gives, and stays there', () => {
  const { weeks, blocks, warnings } = year(SPORTS);
  assert.deepEqual([weeks.length, weeks[0]!.monday, blocks, warnings], [52, '2027-01-04', [{ firstWeek: 1, warnings: [] }], []]);
  assert.ok(weeks.every((w) => w.toward === undefined && w.races.length === 0));
  assert.deepEqual(weeks.filter((w) => w.isEasier).map((w) => w.number), [4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52]);
  assert.deepEqual([phases(weeks, 'base').length, phases(weeks, 'build').length, bricks(weeks)], [8, 44, []]);
  const full = weeks.filter((w) => !w.isEasier).map((w) => w.minutes);
  assert.equal(full[0], full[1]);
  // Twelve weeks that grow by about 5% of a usual week, and then the same week again and again.
  assert.ok(full.slice(13).every((minutes) => minutes === full[13]) && full[12]! < full[13]!);
  assert.ok(full[13]! <= 600 && full[13]! >= 570);
  assert.deepEqual([long(weeks[0]!, 'ride'), long(weeks[20]!, 'ride'), long(weeks[0]!, 'run'), long(weeks[20]!, 'run')], [120, 150, 75, 90]);
});

test('someone who gives no more than a usual week stays where they are', () => {
  const { weeks } = year(SPORTS, { mostMinutes: base.usualMinutes });
  const full = weeks.filter((w) => !w.isEasier);
  assert.ok(full.every((w) => w.minutes === full[0]!.minutes && long(w, 'ride') === 120 && long(w, 'run') === 75));
  // Something hard stays in every full week: fitness is held by how hard the training is.
  assert.ok(full.every((w) => w.sessions.some((s) => s.effort === 'hard')));
});

test('a plan without a race has only the sports asked for', () => {
  const kinds = (sports: readonly ('swim' | 'ride' | 'run')[]) => [...new Set(year(sports).weeks.flatMap((w) => cardio(w).map((s) => s.kind)))].sort();
  for (const sports of [['run'], ['ride'], ['swim'], ['ride', 'run'], ['ride', 'swim'], ['run', 'swim'], ['ride', 'run', 'swim']] as const) {
    assert.deepEqual(kinds(sports), sports);
  }
  assert.deepEqual(year([]).weeks, []);
  // Alone, the longest run is a half marathon plan's and the longest ride a 70.3 plan's.
  assert.equal(Math.max(...year(['run']).weeks.map((w) => long(w, 'run'))), 120);
  assert.equal(Math.max(...year(['ride']).weeks.map((w) => long(w, 'ride'))), 210);
  // The long run's day says nothing about the other two.
  assert.deepEqual(year(['ride', 'swim'], { longRideDay: 7, liftDays: [6] }).blocks[0]!.warnings, []);
  // A race comes first.
  assert.deepEqual(season([half], { sports: ['swim'] }), season([half]));
});

test('a plan without a race that grows fast says so', () => {
  assert.deepEqual(year(SPORTS, { usualMinutes: 120, mostMinutes: 900 }).blocks[0]!.warnings, ['hoursGrowFast', 'hoursLeftOver']);
});

test('the rules hold for two thousand people without a race', () => {
  for (let i = 0; i < 2000; i++) {
    const S = i % 2 ? P : someSettings();
    const person = someone();
    const sports = SPORTS.filter(() => random() < 0.6);
    const why = JSON.stringify({ person, sports });
    const { weeks } = trainingSeason({ ...person, races: [], sports }, S);
    assert.equal(weeks.length, sports.length > 0 ? 52 : 0, why);
    assert.ok(weeks.every((w, n) => w.number === n + 1 && cardio(w).every((s) => sports.includes(s.kind as 'run'))), why);
    // Nothing here is near a race, so every rule for a plan's ordinary weeks holds for all of them.
    const like: RaceDistance = sports.length > 1 ? 'olympic' : sports[0] === 'run' ? 'halfMarathon' : 'half';
    weeksHold({ ...person, crossTrain: true, distance: like, raceDay: '2099-01-01' }, S, weeks, [Math.max(person.longest.run, S.shortest)], why, false);
  }
});
