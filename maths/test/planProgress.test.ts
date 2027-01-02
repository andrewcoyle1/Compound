import assert from 'node:assert/strict';
import { test } from 'node:test';
import { addDays, daysBetween, isoWeekday } from '../src/dayKey.ts';
import { PLAN_HEALTH, stoppedSports } from '../src/planHealth.ts';
import type { SoreArea } from '../src/planHealth.ts';
import { PLAN_PROGRESS as G, planCheck } from '../src/planProgress.ts';
import type { DoneSession, PlanWeekState } from '../src/planProgress.ts';
import { PLAN_PROFILES, TRAINING_PLAN as P, planSettings, planSettingsAt, trainingSeason } from '../src/trainingPlan.ts';
import type { PlanSport, PlanWeek, RaceDistance, TrainingSeasonInput } from '../src/trainingPlan.ts';

const answers: TrainingSeasonInput = {
  from: '2027-01-04',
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
  races: [{ day: '2027-07-11', distance: 'half', priority: 'A' }],
};
const { weeks } = trainingSeason(answers);
const monday = (number: number) => weeks[number - 1]!.monday;
/** What was done up to `until`, as a share of each week's plan. */
const did = (share: (week: PlanWeek) => number, until: string, of: readonly PlanWeek[] = weeks): DoneSession[] =>
  of.flatMap((w) =>
    w.sessions.filter((s) => s.kind !== 'lift' && s.day < until && share(w) > 0).map((s) => ({ day: s.day, kind: s.kind as PlanSport, minutes: s.minutes * share(w) })),
  );
const check = (done: DoneSession[], today: string, states: PlanWeekState[] = [], change: Partial<TrainingSeasonInput> = {}) =>
  planCheck({ ...answers, ...change }, weeks, done, states, today);
// Weeks 11 and 12 are both full ones, so the Monday of week 13 is when they can be judged.
const today = monday(13);
const slow = (w: PlanWeek) => (w.number === 11 || w.number === 12 ? 0.6 : 1);

test('the weeks the other tests lean on', () => {
  assert.deepEqual([11, 12, 13].map((n) => weeks[n - 1]!.isEasier), [false, false, false]);
  assert.ok(weeks[9]!.isEasier);
});

test('a plan that is followed goes on, and extra work never makes it grow', () => {
  for (const share of [0.7, 1, 1.6]) assert.equal(check(did(() => share, today), today), null);
  // Before two weeks have finished there is nothing to judge, and a week is only judged once it is over.
  assert.equal(check([], monday(1)), null);
  assert.equal(check([], addDays(monday(2), 6)), null);
  assert.equal(check(did(slow, today), addDays(today, -1)), null);
});

test('two weeks under 70% start a new plan from what was done', () => {
  const done = did(slow, today);
  const proposal = check(done, today)!;
  assert.equal(proposal.reason, 'behind');
  const average = ((weeks[10]!.minutes + weeks[11]!.minutes) * 0.6) / 2;
  assert.equal(proposal.changes.usualMinutes, Math.floor(average / 5) * 5);
  assert.equal(proposal.changes.usualBySport, undefined);
  assert.equal(proposal.changes.afterBreak, false);
  assert.equal(proposal.changes.from, today);
  // The longest of each in four weeks, which reaches back to week 9.
  const lately = done.filter((s) => daysBetween(s.day, today) < 28 && s.kind === 'run').map((s) => s.minutes);
  assert.equal(proposal.changes.longest!.run, Math.max(...lately));
  // One slow week, or a day's session more, is not enough.
  assert.equal(check(did((w) => (w.number === 12 ? 0.3 : 1), today), today), null);
  assert.equal(check([...done, { day: monday(12), kind: 'swim', minutes: 60 }], today), null);
  // In the middle of a week, the new plan starts on the next Monday.
  assert.equal(check(did(slow, addDays(today, 2)), addDays(today, 2))!.changes.from, addDays(today, 7));
});

test('an easier week, a race week and an illness say nothing about keeping up', () => {
  // Week 10 is easier: weeks 9 and 11 are the two that are judged.
  const after11 = monday(12);
  assert.equal(check(did((w) => (w.number === 10 || w.number === 11 ? 0.3 : 1), after11), after11), null);
  assert.equal(check(did((w) => (w.number === 9 || w.number === 11 ? 0.6 : 1), after11), after11)!.reason, 'behind');
  const done = did(slow, today);
  assert.equal(check(done, today, [{ monday: monday(11), illness: 'headCold' }]), null);
  assert.equal(check(done, today, [{ monday: monday(12), sore: [{ area: 'calf', pain: 4, isWorse: false }] }]), null);
  assert.equal(check(done, today, [{ monday: monday(12), sore: [] }])!.reason, 'behind');
  const raced = weeks.map((w) => (w.number === 12 ? { ...w, races: [{ day: w.monday, distance: 'sprint' as const, priority: 'C' as const }] } : w));
  assert.equal(planCheck(answers, raced, done, [], today), null);
});

test('days off make the week that is judged smaller, as it was shown', () => {
  // 15 days off halves each session, so 60% of the plan is more than was asked.
  assert.equal(check(did(slow, today), today, [{ monday: monday(11), daysOff: 15 }]), null);
  assert.equal(check(did(slow, today), today, [{ monday: monday(11), daysOff: 2 }])!.reason, 'behind');
});

test('two weeks with nothing start again from half of the weeks before, not from nothing', () => {
  const proposal = check(did((w) => (w.number >= 11 ? 0 : 0.8), today), today)!;
  assert.equal(proposal.reason, 'behind');
  assert.equal(proposal.changes.afterBreak, true);
  assert.equal(proposal.changes.usualMinutes, Math.floor(((weeks[8]!.minutes + weeks[9]!.minutes) * 0.8) / 4 / 5) * 5);
  // A single short run in those weeks doesn't make the start lower.
  const one = check([...did((w) => (w.number >= 11 ? 0 : 0.8), today), { day: monday(12), kind: 'run', minutes: 20 }], today)!;
  assert.equal(one.changes.usualMinutes, proposal.changes.usualMinutes);
  assert.equal(one.changes.afterBreak, false);
});

test('two weeks of illness with no training are a break, and with some are not', () => {
  const ill: PlanWeekState[] = [11, 12].map((n) => ({ monday: monday(n), illness: 'feverOrChest' }));
  const done = did((w) => (w.number >= 11 ? 0 : 1), today);
  const proposal = check(done, today, ill)!;
  assert.equal(proposal.reason, 'break');
  assert.equal(proposal.changes.afterBreak, true);
  assert.equal(check([...done, { day: monday(11), kind: 'ride', minutes: 30 }], today, ill), null);
});

test('28 days with no session are a break, and 27 are not', () => {
  const done = did((w) => (w.number <= 7 ? 1 : 0), today);
  const last = done.map((s) => s.day).sort().at(-1)!;
  const proposal = check(done, addDays(last, 28))!;
  assert.equal(proposal.reason, 'break');
  const run = Math.max(...done.filter((s) => s.kind === 'run' && daysBetween(s.day, last) < 28).map((s) => s.minutes));
  assert.equal(proposal.changes.longest!.run, Math.floor(run / 2 / 5) * 5);
  assert.notEqual(check(done, addDays(last, 27))?.reason, 'break');
  // Nobody is on a break before the plan has been there for four weeks, whatever came before it.
  const never = check([], addDays(monday(1), 27))!;
  assert.equal(never.reason, 'break');
  assert.equal(never.changes.usualMinutes, 190);
  assert.deepEqual(never.changes.longest, { swim: 20, ride: 60, run: 35 });
  assert.notEqual(check([{ day: '2026-11-01', kind: 'run', minutes: 50 }], addDays(monday(1), 26))?.reason, 'break');
  // A session dated ahead of today is not one that was done.
  assert.equal(check([...done, { day: addDays(last, 40), kind: 'run', minutes: 30 }], addDays(last, 28))!.reason, 'break');
});

test('a usual week by sport is given back by sport', () => {
  const usualBySport = { swim: 60, ride: 205, run: 120 };
  const { changes } = check(did(slow, today), today, [], { usualBySport })!;
  const by = changes.usualBySport!;
  assert.equal(changes.usualMinutes, by.swim + by.ride + by.run);
  assert.ok(changes.usualMinutes! <= 385 && by.swim > 0 && by.ride > by.run && by.run > 0);
  // Nothing was ever done: half of the answers.
  assert.deepEqual(check([], addDays(monday(1), 28), [], { usualBySport })!.changes.usualBySport, { swim: 30, ride: 100, run: 60 });
});

test('a sport stopped two weeks in a row is held and kept easy', () => {
  const calf = { area: 'calf', pain: 7, isWorse: false } as const;
  const sore = (...numbers: number[]): PlanWeekState[] => numbers.map((n) => ({ monday: monday(n), sore: [calf] }));
  const done = did(() => 1, today);
  const proposal = check(done, today, sore(11, 12))!;
  assert.equal(proposal.reason, 'break');
  assert.deepEqual(proposal.changes.careful, ['run']);
  assert.equal(proposal.changes.usualMinutes, undefined);
  assert.deepEqual(proposal.changes.longest, answers.longest);
  // No longer a run than was really done in four weeks.
  const few = [...done.filter((s) => s.kind !== 'run'), { day: monday(10), kind: 'run' as const, minutes: 25 }];
  assert.deepEqual(check(few, today, sore(11, 12))!.changes.longest, { ...answers.longest, run: 25 });
  assert.equal(check(done, today, sore(12)), null);
  assert.equal(check(done, today, sore(10, 11)), null);
  assert.equal(check(done, today, sore(11, 12), { careful: ['run'] }), null);
  // A sport that the plan doesn't have can't be stopped.
  const run = { ...answers, races: [{ day: '2027-07-11', distance: 'marathon' as const, priority: 'A' as const }] };
  const shoulder = [11, 12].map((n) => ({ monday: monday(n), sore: [{ area: 'shoulder' as const, pain: 8, isWorse: false }] }));
  const running = trainingSeason(run).weeks;
  assert.equal(planCheck(run, running, did(() => 1, today, running), shoulder, today), null);
  assert.deepEqual(stoppedSports([{ area: 'shin', pain: 3, isWorse: false }, { area: 'knee', pain: 4, isWorse: false }, { area: 'hip', pain: 1, isWorse: true }]), ['run']);
});

test('a proposal that was turned down stays away for 14 days', () => {
  const done = did(slow, today);
  const declined = (days: number) => [{ monday: monday(12), declinedOn: addDays(today, -days) }];
  assert.equal(check(done, today, declined(0)), null);
  assert.equal(check(done, today, declined(13)), null);
  assert.equal(check(done, today, declined(14))!.reason, 'behind');
});

test('later in a season, a new plan keeps what the first race gave it', () => {
  const season: TrainingSeasonInput = {
    ...answers,
    races: [{ day: '2027-04-11', distance: 'half', priority: 'A' }, { day: '2027-08-29', distance: 'marathon', priority: 'A' }, { day: '2027-03-07', distance: 'tenK', priority: 'C' }],
  };
  const { weeks: all } = trainingSeason(season);
  const at = (day: string, done: DoneSession[]) => planCheck(season, all, done, [], day);
  const proposal = at('2027-05-10', did((w) => (w.monday < '2027-04-26' ? 1 : 0.5), '2027-05-10', all))!;
  assert.deepEqual(proposal.changes.races, [season.races[1]]);
  assert.equal(proposal.changes.crossTrain, true);
  assert.equal(proposal.changes.racedBefore, true);
  assert.ok(trainingSeason({ ...season, ...proposal.changes }).weeks.some((w) => w.sessions.some((s) => s.kind === 'ride')));
  // The easy weeks after a race are kept: the new plan starts once they are over, and the weeks before the race aren't judged.
  const after = all.filter((w) => w.phase === 'recovery');
  const idle = at(addDays(after[0]!.monday, 1), did((w) => (w.monday < '2027-03-08' ? 1 : 0), '2027-04-12', all))!;
  assert.equal(idle.changes.from, addDays(after.at(-1)!.monday, 7));
  const second = addDays(after.at(-1)!.monday, 7);
  const firstWeek = did((w) => (w.monday < '2027-03-22' || w.monday >= '2027-04-12' ? 1 : 0.4), addDays(second, 7), all);
  assert.equal(at(addDays(second, 7), firstWeek), null);
  // Once the last week has begun there is nothing left to write.
  assert.equal(at(addDays(all.at(-1)!.monday, 1), []), null);
  assert.equal(planCheck(season, [], [], [], '2027-07-05'), null);
});

test('settings are changed by their path', () => {
  assert.deepEqual(planSettingsAt({}), P);
  const paths = { 'distances.half.longest.ride': 180, 'distance.longest.ride': 240, 'hardShare.base': 0.9, 'nothing.at.all': 1, shortest: 5 };
  const settings = planSettingsAt(paths);
  assert.equal(settings.distances.half.longest.ride, 180);
  assert.equal(settings.distances.marathon.longest.ride, 240);
  assert.equal(settings.hardShare.base, 0.22);
  assert.equal(settings.shortest, P.shortest);
  assert.deepEqual(planSettingsAt({ runGrowth: 0.05 }, PLAN_PROFILES.gentle), planSettings({ runGrowth: 0.05 }, PLAN_PROFILES.gentle));
});

test('a new plan never starts from more than the old one, whatever was done', () => {
  let state = 11;
  const random = () => ((state = (state * 48271) % 2147483647) - 1) / 2147483646;
  const pick = <T>(from: readonly T[]) => from[Math.floor(random() * from.length)]!;
  const sum = (by: Record<PlanSport, number>) => by.swim + by.ride + by.run;
  const count = { behind: 0, break: 0, none: 0 };
  for (let i = 0; i < 3000; i += 1) {
    const usualBySport = random() < 0.4 ? { swim: Math.floor(random() * 90), ride: Math.floor(random() * 250), run: 20 + Math.floor(random() * 150) } : undefined;
    const usualMinutes = usualBySport ? sum(usualBySport) : Math.floor(random() * 500);
    const input: TrainingSeasonInput = {
      ...answers,
      usualMinutes,
      ...(usualBySport && { usualBySport }),
      mostMinutes: usualMinutes + Math.floor(random() * 300),
      careful: pick([[], [], ['run'], ['ride', 'swim']] as const),
      races: [{ day: addDays('2027-04-20', Math.floor(random() * 80)), distance: pick(Object.keys(P.distances) as RaceDistance[]), priority: 'A' }],
    };
    const settings = pick(Object.values(PLAN_PROFILES));
    const plan = trainingSeason(input, settings).weeks;
    const at = Math.floor(random() * plan.length);
    const day = addDays(plan[at]!.monday, Math.floor(random() * 7));
    const usual = random() * 1.4;
    const late = random() * 1.2;
    const from = at - Math.floor(random() * 6);
    const done = did((w) => (w.number > from ? (late < 0.4 ? 0 : late) : usual), day, plan);
    const states = plan.slice(Math.max(0, at - 2), at).map((w): PlanWeekState => ({
      monday: w.monday,
      ...(random() < 0.2 && { illness: 'feverOrChest' as const }),
      ...(random() < 0.3 && { sore: [{ area: pick(Object.keys(PLAN_HEALTH.loads) as SoreArea[]), pain: Math.floor(random() * 11), isWorse: false }] }),
    }));
    const proposal = planCheck(input, plan, done, states, day, settings);
    count[proposal?.reason ?? 'none'] += 1;
    if (!proposal) continue;
    const { changes } = proposal;
    const next = { ...input, ...changes };
    const why = JSON.stringify({ input, day, changes });
    assert.ok(next.usualMinutes <= input.usualMinutes, why);
    if (next.usualBySport) assert.equal(sum(next.usualBySport), next.usualMinutes, why);
    assert.ok(changes.from >= day && isoWeekday(changes.from) === 1, why);
    assert.ok(new Set(next.careful).size === next.careful.length, why);
    const longest = Object.entries(next.longest) as [PlanSport, number][];
    for (const [sport, minutes] of longest) {
      assert.ok(minutes <= Math.max(input.longest[sport], ...done.filter((s) => s.kind === sport).map((s) => s.minutes)), why);
    }
    // The plan it leads to can be written, and isn't itself written again on its first day.
    const again = trainingSeason(next, settings).weeks;
    if (again.length > 0) {
      assert.equal(again[0]!.monday, changes.from, why);
      assert.equal(planCheck(next, again, done, [], changes.from, settings), null, why);
    }
  }
  assert.ok(G.weeks === 2 && count.behind > 200 && count.break > 200 && count.none > 200, JSON.stringify(count));
});

test('a plan without a race is proposed again in the same way, and keeps its sports', () => {
  const open: TrainingSeasonInput = { ...answers, races: [], sports: ['ride', 'run'] };
  const year = trainingSeason(open).weeks;
  // Weeks 13 to 15 are full ones.
  const day = year[14]!.monday;
  const done = did((w) => (w.number > 12 ? 0.5 : 1), day, year);
  assert.equal(planCheck(open, year, did(() => 1, day, year), [], day), null);
  const proposal = planCheck(open, year, done, [], day)!;
  assert.equal(proposal.reason, 'behind');
  assert.deepEqual([proposal.changes.from, proposal.changes.races, 'crossTrain' in proposal.changes], [day, [], false]);
  const next = trainingSeason({ ...open, ...proposal.changes }).weeks;
  assert.equal(next.length, 52);
  assert.ok(next[0]!.minutes < year[12]!.minutes && Math.max(...next.map((w) => w.minutes)) > 540);
  // The year is over.
  assert.equal(planCheck(open, year, [], [], addDays(year[51]!.monday, 1)), null);
});
