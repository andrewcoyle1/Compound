import assert from 'node:assert/strict';
import { test } from 'node:test';
import { addDays, daysBetween, isoWeekday } from '../src/dayKey.ts';
import { TRAINING_PLAN as P, trainingPlan } from '../src/trainingPlan.ts';
import type { PlanSession, PlanWeek, TrainingPlanInput } from '../src/trainingPlan.ts';

const base: TrainingPlanInput = {
  from: '2027-01-01',
  raceDay: '2027-07-11',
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
const plan = (change: Partial<TrainingPlanInput> = {}) => trainingPlan({ ...base, ...change });
const cardio = (w: PlanWeek) => w.sessions.filter((s) => s.kind !== 'lift');
const long = (w: PlanWeek, kind: 'ride' | 'run') => w.sessions.find((s) => s.kind === kind && s.isLong)?.minutes ?? 0;
const hardMinutes = (w: PlanWeek) => w.sessions.filter((s) => s.effort === 'hard').reduce((sum, s) => sum + s.minutes * P.hardPart, 0);
const bricks = (weeks: PlanWeek[]) => weeks.filter((w) => w.sessions.some((s) => s.isBrick)).map((w) => w.number);

/** The rules that hold for every plan, whatever the answers. */
function holds(input: TrainingPlanInput): void {
  const { weeks } = trainingPlan(input);
  const why = JSON.stringify(input);
  const lastFull = weeks.findLastIndex((w) => w.part !== 'taper');
  const runs = [Math.max(input.longest.run, P.shortest)];
  weeks.forEach((w, i) => {
    const isRaceWeek = i === weeks.length - 1;
    assert.equal(w.number, i + 1, why);
    assert.equal(isoWeekday(w.monday), 1, why);
    assert.equal(cardio(w).reduce((sum, s) => sum + s.minutes, 0), w.minutes, why);
    for (const s of w.sessions) {
      const into = daysBetween(w.monday, s.day);
      assert.ok(into >= 0 && into < 7 && s.day < input.raceDay, why);
      assert.ok(Number.isInteger(s.minutes) && s.minutes >= (s.day >= addDays(input.raceDay, -5) ? 10 : P.shortest), `${why} ${JSON.stringify(s)}`);
    }
    if (isRaceWeek) return;
    // A midweek race takes the end of the week before, long run and all.
    const longRun = long(w, 'run') || runs.at(-1)!;
    assert.ok(longRun <= Math.max(...runs.slice(-P.longRunWeeks)) * P.longRunStep + 1e-9, `${why} long run in week ${w.number}`);
    runs.push(longRun);
    for (const s of cardio(w)) {
      if (input.careful.includes(s.kind as 'run')) assert.equal(s.effort, 'easy', why);
      const weekday = isoWeekday(s.day);
      if (s.day >= addDays(input.raceDay, -5)) {
        assert.ok(s.kind !== 'run' || s.minutes <= Math.max(...runs), why);
        continue;
      }
      if (s.kind === 'run') assert.ok(s.minutes <= Math.max(longRun, P.shortest), `${why} ${JSON.stringify(s)}`);
      if (s.kind === 'swim') assert.ok(input.poolDays.includes(weekday), why);
      else if (!s.isLong && !s.isBrick && input.restDays.length < 7) assert.ok(!input.restDays.includes(weekday), why);
    }
    // The week that a midweek race cuts short keeps the share it was planned with.
    const isCut = w.sessions.some((s) => s.day >= addDays(input.raceDay, -5));
    assert.ok(isCut || hardMinutes(w) <= P.hardShare[w.part] * w.minutes + 1e-9, `${why} hard in week ${w.number}`);
    if (w.isEasier) assert.equal(hardMinutes(w), 0, why);
  });
  // Under five hours, leaving out what is shorter than twenty minutes moves the total too much to hold it to this.
  // A midweek race leaves race week too short to compare.
  if (weeks[lastFull]!.minutes < 300 || isoWeekday(input.raceDay) < 6) return;
  const taper = weeks.filter((w) => w.part === 'taper');
  const cut = 1 - taper.reduce((sum, w) => sum + w.minutes, 0) / taper.length / weeks[lastFull]!.minutes;
  assert.ok(cut >= 0.41 && cut <= 0.6, `${why} taper cut ${cut}`);
}

test('the rules hold for four thousand different people', () => {
  let seed = 7;
  const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
  const upTo = (a: number, b: number, step = 5) => a + step * Math.floor(random() * ((b - a) / step + 1));
  const some = (from: readonly number[], most: number) => from.filter(() => random() < most / from.length);
  const week = [1, 2, 3, 4, 5, 6, 7];
  for (let i = 0; i < 4000; i++) {
    const usualMinutes = upTo(120, 720);
    holds({
      from: addDays('2027-01-01', upTo(0, 130, 1)),
      raceDay: addDays('2027-07-05', upTo(0, 200, 1)),
      usualMinutes,
      mostMinutes: usualMinutes + upTo(0, 360),
      longest: { swim: upTo(0, 90), ride: upTo(0, 240), run: upTo(0, 150) },
      longRideDay: upTo(1, 7, 1),
      longRunDay: upTo(1, 7, 1),
      poolDays: some(week, 3),
      liftDays: some(week, 2),
      restDays: some(week, 1),
      goal: random() < 0.5 ? 'finish' : 'time',
      racedBefore: random() < 0.5,
      careful: (['swim', 'ride', 'run'] as const).filter(() => random() < 0.15),
      afterBreak: random() < 0.2,
    });
  }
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
  assert.deepEqual(weeks.filter((w) => w.part === 'ready').map((w) => w.number), [15, 16, 17, 18, 19, 20, 21, 22, 23, 24]);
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

test('a time goal adds hard runs, and only once the race is near', () => {
  const hardRuns = (weeks: PlanWeek[]) => weeks.filter((w) => w.sessions.some((s) => s.kind === 'run' && s.effort === 'hard')).map((w) => w.number);
  assert.equal(hardRuns(plan().weeks)[0], 15);
  assert.deepEqual(hardRuns(plan({ goal: 'finish' }).weeks), []);
});

test('the run off the bike comes every other week, and later for someone who has raced', () => {
  assert.deepEqual(bricks(plan().weeks), [16, 20, 24]);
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
  assert.equal(short.filter((w) => w.part === 'taper').length, 2);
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
