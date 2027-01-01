import assert from 'node:assert/strict';
import { test } from 'node:test';
import { PLAN_HEALTH as H, adjustWeek } from '../src/planHealth.ts';
import type { HealthNote, PlanHealth, SoreArea } from '../src/planHealth.ts';
import { weekWorkouts } from '../src/planWorkout.ts';
import { PLAN_PROFILES, TRAINING_PLAN as P, trainingSeason } from '../src/trainingPlan.ts';
import type { PlanWeek, RaceDistance } from '../src/trainingPlan.ts';

const season = (distance: RaceDistance = 'half', settings = P) =>
  trainingSeason(
    {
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
      races: [{ day: '2027-07-11', distance, priority: 'A' }],
    },
    settings,
  ).weeks;
const weeks = season();
const week = weeks[11]!;
const list = (w: PlanWeek) => w.sessions.map((s) => `${s.kind} ${s.effort} ${s.minutes}${s.isLong ? ' long' : ''}${s.isBrick ? ' brick' : ''}`);
const of = (w: PlanWeek, kind: string) => w.sessions.filter((s) => s.kind === kind).reduce((sum, s) => sum + s.minutes, 0);
const spot = (area: SoreArea, pain: number, isWorse = false) => ({ area, pain, isWorse });

test('a week with nothing wrong is the planned week', () => {
  for (const health of [{}, { sore: [spot('knee', 2)] }, { daysOff: 2 }, { sore: [] }]) {
    const { week: same, notes } = adjustWeek(week, health);
    assert.equal(same, week);
    assert.deepEqual(notes, []);
  }
});

test('a sore spot eases the sports that load it, and stops them when it is bad or getting worse', () => {
  assert.deepEqual(list(week), [
    'lift full 50',
    'swim hard 60',
    'ride hard 60',
    'lift full 50',
    'swim easy 60',
    'run hard 30',
    'ride easy 160 long',
    'run easy 20 brick',
    'run easy 95 long',
  ]);
  // A calf at 4 of 10: the runs lose their hard work, a quarter of the long run and the run off the bike.
  const eased = adjustWeek(week, { sore: [spot('calf', 4)] });
  assert.deepEqual(list(eased.week), ['lift light 50', 'swim hard 60', 'ride hard 60', 'lift light 50', 'swim easy 60', 'run easy 30', 'ride easy 160 long', 'run easy 70 long']);
  assert.deepEqual(eased.notes, ['eased']);
  assert.equal(eased.week.minutes, 440);
  // At 6, or worse the next morning, the runs become easy rides of an hour and a half at most, and it should be looked at.
  for (const sore of [[spot('calf', 6)], [spot('calf', 3, true)]]) {
    const stopped = adjustWeek(week, { sore });
    assert.deepEqual(list(stopped.week), ['lift light 50', 'swim hard 60', 'ride hard 60', 'lift light 50', 'swim easy 60', 'ride easy 30', 'ride easy 160 long', 'ride easy 90']);
    assert.deepEqual(stopped.notes, ['getItChecked', 'stopped', 'swapped']);
  }
  // A knee stops the rides too, so the pool takes both. A shoulder stops the swims and nothing takes their place.
  const knee = adjustWeek(week, { sore: [spot('knee', 7)] }).week;
  assert.equal(of(knee, 'run') + of(knee, 'ride'), 0);
  assert.equal(of(knee, 'swim'), 60 + 60 + 60 + 30 + 60 + 60);
  const shoulder = adjustWeek(week, { sore: [spot('shoulder', 8)] });
  assert.equal(of(shoulder.week, 'swim'), 0);
  assert.equal(of(shoulder.week, 'run'), of(week, 'run'));
  assert.deepEqual(shoulder.notes, ['getItChecked', 'stopped']);
  // With every sport stopped only the lifts are left.
  const all = adjustWeek(week, { sore: [spot('knee', 7), spot('shoulder', 3), spot('shoulder', 9)] }).week;
  assert.deepEqual(list(all), ['lift light 50', 'lift light 50']);
  // One spot that eases does not undo another that stops.
  assert.equal(of(adjustWeek(week, { sore: [spot('calf', 7), spot('ankle', 3)] }).week, 'run'), 0);
  assert.equal(of(adjustWeek(week, { sore: [spot('ankle', 3), spot('calf', 7)] }).week, 'run'), 0);
});

test('a sore shin or foot stops running at once, because it can be the bone', () => {
  const shin = adjustWeek(week, { sore: [spot('shin', 3)] });
  assert.equal(of(shin.week, 'run'), 0);
  assert.deepEqual(shin.notes, ['boneCheck', 'stopped', 'swapped']);
  assert.deepEqual(adjustWeek(week, { sore: [spot('foot', 6)] }).notes, ['getItChecked', 'boneCheck', 'stopped', 'swapped']);
});

test('a head cold keeps short easy sessions, and a fever or a chest keeps none', () => {
  const cold = adjustWeek(week, { illness: 'headCold' });
  assert.deepEqual(list(cold.week), ['lift light 50', 'swim easy 40', 'ride easy 40', 'lift light 50', 'swim easy 40', 'run easy 30', 'ride easy 40 long', 'run easy 20 brick', 'run easy 40 long']);
  assert.deepEqual(cold.notes, ['headCold']);
  const fever = adjustWeek(week, { illness: 'feverOrChest', sore: [spot('calf', 9)] });
  assert.deepEqual(fever.week.sessions, []);
  assert.equal(fever.week.minutes, 0);
  assert.deepEqual(fever.notes, ['noTraining']);
});

test('after days off the week comes back smaller and easy, and after four weeks the plan is written again', () => {
  const few = adjustWeek(week, { daysOff: 5 });
  assert.deepEqual(list(few.week), ['lift light 50', 'swim easy 50', 'ride easy 50', 'lift light 50', 'swim easy 50', 'run easy 25', 'ride easy 135 long', 'run easy 20 brick', 'run easy 80 long']);
  assert.deepEqual(few.notes, ['comingBack']);
  assert.equal(of(adjustWeek(week, { daysOff: 10 }).week, 'ride'), 40 + 110);
  assert.equal(of(adjustWeek(week, { daysOff: 20 }).week, 'ride'), 30 + 80);
  const long = adjustWeek(week, { daysOff: 28 });
  assert.deepEqual(long.week.sessions, []);
  assert.deepEqual(long.notes, ['planAgain']);
});

test('a changed race week says the race is in doubt', () => {
  const raceWeek = weeks.find((w) => w.races.length > 0)!;
  assert.deepEqual(adjustWeek(raceWeek, {}).notes, []);
  assert.deepEqual(adjustWeek(raceWeek, { illness: 'feverOrChest' }).notes, ['noTraining', 'raceInDoubt']);
  assert.ok(adjustWeek(raceWeek, { sore: [spot('calf', 7)] }).notes.includes('raceInDoubt'));
});

test('a changed week is never bigger or harder than the planned one, whatever is wrong', () => {
  let state = 7;
  const random = () => ((state = (state * 48271) % 2147483647) - 1) / 2147483646;
  const pick = <T>(from: readonly T[]) => from[Math.floor(random() * from.length)]!;
  const areas = Object.keys(H.loads) as SoreArea[];
  const hard = (w: PlanWeek) => w.sessions.filter((s) => s.effort === 'hard').reduce((sum, s) => sum + s.minutes, 0);
  const seen = new Set<HealthNote>();
  for (const settings of Object.values(PLAN_PROFILES)) {
    for (const distance of Object.keys(P.distances) as RaceDistance[]) {
      const plan = season(distance, settings);
      plan.forEach((planned, index) => {
        for (let i = 0; i < 12; i += 1) {
          const health: PlanHealth = {
            sore: Array.from({ length: Math.floor(random() * 3) }, () => spot(pick(areas), Math.floor(random() * 11), random() < 0.2)),
            illness: pick([undefined, undefined, 'headCold', 'feverOrChest'] as const),
            daysOff: pick([undefined, 0, 3, 9, 20, 40] as const),
          };
          const { week: w, notes } = adjustWeek(planned, health);
          notes.forEach((n) => seen.add(n));
          assert.ok(w.sessions.length <= planned.sessions.length);
          assert.ok(w.minutes <= planned.minutes && hard(w) <= hard(planned));
          assert.equal(w.minutes, w.sessions.filter((s) => s.kind !== 'lift').reduce((sum, s) => sum + s.minutes, 0));
          assert.ok(w.sessions.every((s) => s.minutes > 0 && Number.isInteger(s.minutes)));
          for (const sore of health.sore!) {
            if (sore.pain <= H.pain.most && !sore.isWorse) continue;
            if (sore.pain > H.pain.fine) for (const sport of H.loads[sore.area]) assert.equal(w.sessions.filter((s) => s.kind === sport).length, 0);
          }
          if (notes.length === 0) assert.equal(w, planned);
          if (health.illness || (health.daysOff ?? 0) > 2) assert.equal(hard(w), 0);
          // The workouts can still be written for it, and none is a test when nothing hard is left.
          const changed = plan.map((x, j) => (j === index ? w : x));
          const workouts = weekWorkouts(changed, index, settings);
          workouts.forEach((k, j) => {
            if (k) assert.equal(k.parts.reduce((sum, p) => sum + p.repeat * p.steps.reduce((all, s) => all + s.minutes, 0), 0), w.sessions[j]!.minutes);
          });
          if (hard(w) === 0) assert.ok(workouts.every((k) => !k || k.hardMinutes === 0));
        }
      });
    }
  }
  assert.equal(seen.size, 10);
});
