import assert from 'node:assert/strict';
import { test } from 'node:test';
import { PLAN_WORKOUTS, PLAN_ZONES, ftpFromTwentyMinutes, testWeeks, thresholdPace, weekWorkouts, zoneTarget } from '../src/planWorkout.ts';
import type { Workout, Zone } from '../src/planWorkout.ts';
import { PLAN_PROFILES, TRAINING_PLAN as P, trainingSeason } from '../src/trainingPlan.ts';
import type { PlanSettings, RaceDistance, SeasonRace, TrainingSeasonInput } from '../src/trainingPlan.ts';

const answers: Omit<TrainingSeasonInput, 'races'> = {
  from: '2027-01-01',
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
const half: SeasonRace = { day: '2027-07-11', distance: 'half', priority: 'A' };
const marathon: SeasonRace = { day: '2027-10-24', distance: 'marathon', priority: 'A' };
const season = (races: SeasonRace[] = [half, marathon], change: Partial<TrainingSeasonInput> = {}, settings?: PlanSettings) =>
  trainingSeason({ ...answers, ...change, races }, settings).weeks;
const shape = (w: Workout) =>
  w.parts.map((p) => (p.repeat > 1 ? `${p.repeat}x(` : '') + p.steps.map((s) => `${s.kind} ${s.minutes} z${s.zone}`).join(' + ') + (p.repeat > 1 ? ')' : '')).join(', ');
const minutes = (w: Workout) => w.parts.reduce((sum, p) => sum + p.repeat * p.steps.reduce((all, s) => all + s.minutes, 0), 0);
const ZONES: readonly Zone[] = [1, 2, 3, 4, 5];

test('a zone is an effort, and a pace, power or heart rate where the threshold is known', () => {
  assert.deepEqual(zoneTarget('run', 2), { effort: [3, 4] });
  assert.deepEqual(zoneTarget('run', 4, { runPace: 300 }), { effort: [7, 8], pace: [316, 294] });
  assert.deepEqual(zoneTarget('swim', 4, { swimPace: 120, runPace: 300 }), { effort: [7, 8], pace: [122, 118] });
  assert.deepEqual(zoneTarget('ride', 2, { ftp: 200, runPace: 300 }), { effort: [3, 4], watts: [112, 150] });
  assert.deepEqual(zoneTarget('ride', 2, { heartRate: { rest: 50, max: 190 } }), { effort: [3, 4], heartRate: [134, 148] });
  // A threshold that cannot be right is left out.
  assert.deepEqual(zoneTarget('ride', 3, { ftp: 0, runPace: -1, heartRate: { rest: 190, max: 50 } }), { effort: [5, 6] });
  assert.deepEqual(zoneTarget('run', 3, { runPace: 0, heartRate: { rest: 0, max: 190 } }), { effort: [5, 6] });
});

test('the zones climb without a gap in pace, and easy ends where steady begins', () => {
  for (const bands of [PLAN_ZONES.run, PLAN_ZONES.swim, PLAN_ZONES.heartRate, PLAN_ZONES.ride, PLAN_ZONES.effort]) {
    for (const zone of ZONES) {
      assert.ok(bands[zone][0] <= bands[zone][1]);
      if (zone > 1) assert.ok(bands[zone][0] >= bands[(zone - 1) as Zone][1] && bands[zone][0] - bands[(zone - 1) as Zone][1] <= 1);
    }
  }
});

test('an easy session warms up and stays in zone 2, and a hard one has repeats that fit the phase', () => {
  const weeks = season();
  const of = (week: number) => weekWorkouts(weeks, week - 1).flatMap((w, i) => (w ? [`${weeks[week - 1]!.sessions[i]!.kind} ${w.name}: ${shape(w)}`] : []));
  assert.deepEqual(of(1), [
    'swim easy: warmUp 10 z1, steady 35 z2',
    'run easy: warmUp 10 z1, steady 30 z2',
    'ride steady: warmUp 21 z2, work 12 z3 + recover 2 z1, work 12 z3, coolDown 13 z1',
    'swim easy: warmUp 10 z1, steady 35 z2',
    'ride long: warmUp 10 z1, steady 110 z2',
    'run long: warmUp 10 z1, steady 65 z2',
  ]);
  // The second part takes turns: eight minutes at the threshold one week, three minutes above it the next.
  assert.deepEqual(of(12).filter((w) => /threshold|offTheBike/.test(w)), [
    'ride threshold: warmUp 20 z2, 2x(work 8 z4 + recover 2 z1), work 8 z4, coolDown 12 z1',
    'run threshold: warmUp 11 z2, work 12 z4, coolDown 7 z1',
    'run offTheBike: warmUp 5 z1, steady 15 z2',
  ]);
  assert.equal(of(13)[2], 'run short: warmUp 11 z2, 5x(work 3 z5 + recover 3 z1), work 3 z5, coolDown 6 z1');
  // The last weeks and the taper are at the effort of the race: steady for a 70.3, at the threshold for a sprint.
  assert.deepEqual(of(20).filter((w) => /racePace/.test(w)), [
    'ride racePace: warmUp 22 z2, work 24 z3, coolDown 14 z1',
    'run racePace: warmUp 15 z2, work 16 z3, coolDown 9 z1',
  ]);
  assert.ok(of(26).some((w) => w === 'ride racePace: warmUp 13 z2, work 14 z3, coolDown 8 z1'));
  const sprint = season([{ ...half, distance: 'sprint' }]);
  const racePace = sprint.flatMap((_, i) => weekWorkouts(sprint, i)).filter((w) => w?.name === 'racePace');
  assert.ok(racePace.length > 0 && racePace.every((w) => w!.parts.some((p) => p.steps[0]!.zone === 4)));
  // A week after a race is all easy, and a lift has no workout.
  assert.ok(weekWorkouts(weeks, 27).every((w) => w === null || w.name === 'easy' || w.name === 'long'));
  assert.equal(weekWorkouts(weeks, 0)[0], null);
});

test('the thresholds are tested in the second week of a plan, then after an easier week about every six weeks', () => {
  const weeks = season();
  const tests = testWeeks(weeks).flatMap((is, i) => (is ? [i + 1] : []));
  assert.deepEqual(tests, [2, 11, 19, 31, 38]);
  const names = (week: number) => weekWorkouts(weeks, week - 1).flatMap((w, i) => (w?.name === 'test' ? [`${weeks[week - 1]!.sessions[i]!.kind}: ${shape(w)}`] : []));
  assert.deepEqual(names(2), ['swim: warmUp 8 z2, allOut 8 z5, recover 5 z1, allOut 4 z5, coolDown 20 z1', 'ride: warmUp 15 z2, allOut 20 z5, coolDown 25 z1']);
  // A run long enough for two efforts half an hour apart is tested too.
  assert.deepEqual(names(38), [
    'swim: warmUp 8 z2, allOut 8 z5, recover 5 z1, allOut 4 z5, coolDown 35 z1',
    'ride: warmUp 15 z2, allOut 20 z5, coolDown 15 z1',
    'run: warmUp 10 z2, allOut 12 z5, recover 30 z1, allOut 3 z5, coolDown 5 z1',
  ]);
  assert.deepEqual(names(3), []);
  // With nothing hard allowed, no week has room for the swim test.
  const nothingHard = { ...P, hardShare: { ...P.hardShare, base: 0, build: 0, specific: 0 } };
  const soft = season([half], {}, nothingHard);
  assert.ok(testWeeks(soft).some(Boolean));
  assert.ok(soft.every((_, i) => weekWorkouts(soft, i, nothingHard).every((w) => w?.name !== 'test')));
});

test('every workout is as long as its session, and no harder than the plan counted', () => {
  const distances = Object.keys(P.distances) as RaceDistance[];
  let seen = 0;
  for (const S of Object.values(PLAN_PROFILES)) {
    for (const distance of distances) {
      for (const change of [{}, { goal: 'finish' as const }, { usualMinutes: 180, mostMinutes: 900 }, { fixed: [{ day: 3, kind: 'swim' as const, minutes: 60, effort: 'hard' as const }] }]) {
        const weeks = season([{ ...half, distance }, { ...marathon, distance: 'tenK' }], change, S);
        weeks.forEach((week, i) => {
          const workouts = weekWorkouts(weeks, i, S);
          assert.equal(workouts.length, week.sessions.length);
          let hard = 0;
          workouts.forEach((w, j) => {
            const s = week.sessions[j]!;
            if (s.kind === 'lift') return assert.equal(w, null);
            seen += 1;
            assert.equal(minutes(w!), s.minutes, `${distance} week ${week.number} ${shape(w!)}`);
            assert.ok(w!.parts.every((p) => p.repeat >= 1 && p.steps.every((t) => Number.isInteger(t.minutes) && t.minutes > 0)), shape(w!));
            if (s.effort === 'hard') assert.ok(w!.hardMinutes <= s.minutes * S.hardPart, shape(w!));
            else assert.ok(w!.hardMinutes === 0 || (w!.name === 'test' && s.kind === 'swim'), shape(w!));
            hard += w!.hardMinutes;
          });
          assert.ok(hard <= S.hardShare[week.phase] * week.minutes + 1e-9, `${distance} week ${week.number} hard ${hard}`);
        });
      }
    }
  }
  assert.ok(seen > 10000);
});

test('a test gives a threshold', () => {
  assert.equal(ftpFromTwentyMinutes(260), 247);
  assert.equal(thresholdPace({ meters: 3000, seconds: 720 }, { meters: 800, seconds: 180 }, 1000), 245);
  assert.equal(thresholdPace({ meters: 400, seconds: 480 }, { meters: 200, seconds: 225 }, 100), 128);
  assert.equal(thresholdPace({ meters: 400, seconds: 480 }, { meters: 200, seconds: 480 }, 100), null);
  assert.equal(thresholdPace({ meters: 200, seconds: 480 }, { meters: 400, seconds: 225 }, 100), null);
  assert.equal(thresholdPace({ meters: 400, seconds: 480 }, { meters: 0, seconds: 0 }, 100), null);
  assert.equal(PLAN_WORKOUTS.testEvery, 6);
});
