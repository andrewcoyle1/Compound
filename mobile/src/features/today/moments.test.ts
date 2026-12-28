import type { TodaysWorkout } from '@/features/programs/todaysWorkout';
import { sampleLogs } from '@/sample/logs';

import { buildChecklist } from './checklist';
import { type Logs, dayOf } from './day';
import { type Moment, expectedMeals, mealName, momentsBehind, momentsOf, mostMoments, opensOn, plannedTime, todaysSession } from './moments';

/** Saturday, half past four. */
const now = new Date(2026, 11, 26, 16, 30);
const at = (day: number, hour: number, minute = 0) => new Date(2026, 11, day, hour, minute);
const { logs, workout } = sampleLogs(now);
const rest = { kind: 'rest' } as TodaysWorkout;
const none = { kind: 'noMesocycle' } as TodaysWorkout;

type Change = { logs?: Partial<Logs>; workout?: TodaysWorkout; now?: Date; isOnBreak?: boolean; checkInWeek?: Date; starter?: Parameters<typeof momentsOf>[0]['starter'] };
function moments({ logs: changed, workout: planned = workout, now: time = now, isOnBreak = false, starter = [], checkInWeek }: Change = {}) {
  const all = { ...logs, ...changed };
  return momentsOf({ logs: all, workout: planned, items: buildChecklist(dayOf(all, planned, time)), isOnBreak, starter, checkInWeek }, time);
}
const ids = (all: readonly Moment[]) => all.map(({ kind, isDone, ...one }) => `${kind === 'nextMeal' && 'meal' in one ? (one.meal ?? kind) : kind}${isDone ? ' done' : ''}`);
const logged = (id: string, date: Date) => ({ ...logs.meals.at(-1)!, mealId: id, date, dayKey: `2026-12-${`${date.getDate()}`.padStart(2, '0')}` });
const session = (fields: object) => ({ id: 's', authorId: logs.uid, name: 'Legs', dateCreated: at(26, 9), endedAt: at(26, 10), exercises: [], ...fields }) as unknown as Logs['sessions'][number];
const lastWeeks = session({ id: 'last', dateCreated: at(19, 18, 5), endedAt: at(19, 19), exercises: logs.sessions.at(-1)!.exercises });
const empty: Partial<Logs> = { sessions: [], meals: [], measurements: [], steps: [], dietPlan: undefined };
const opening = { isUnderWay: false, isComplete: false, isNew: false };

it('names a meal by its hour', () => {
  expect([3, 4, 10, 11, 15, 16, 17, 21, 22].map((hour) => mealName(at(26, hour)))).toEqual(['snack', 'breakfast', 'breakfast', 'lunch', 'lunch', 'snack', 'dinner', 'dinner', 'snack']);
});

describe('plannedTime', () => {
  it('is when it was first done on the same day last week', () => {
    expect(plannedTime([at(19, 19), at(19, 17, 34), at(18, 8), at(25, 8), at(26, 8)], now)).toEqual(at(26, 17, 34));
  });
  it('is missing when nothing was logged that day', () => {
    expect(plannedTime([at(12, 17), at(18, 17), at(20, 17), at(25, 17)], now)).toBeUndefined();
  });
});

describe('expectedMeals', () => {
  const meals = [at(19, 12, 40), at(19, 19), at(25, 8)].map((date, index) => logged(`${index}`, date));
  const named = (time: Date, all = meals) => expectedMeals(all, time).map(({ meal }) => meal);
  it("are last week's until two hours after their time", () => {
    expect(named(at(26, 9))).toEqual(['lunch', 'dinner']);
    expect(named(at(26, 14, 40))).toEqual(['lunch', 'dinner']);
    expect(named(at(26, 14, 41))).toEqual(['dinner']);
  });
  it('leave out one that is logged', () => {
    expect(named(at(26, 13), [...meals, logged('today', at(26, 12))])).toEqual(['dinner']);
  });
});

describe('momentsOf', () => {
  it('puts what was done first, then what is to come by its planned time, then steps', () => {
    const day = moments({ logs: { sessions: [lastWeeks] } });
    expect(ids(day)).toEqual(['weighIn done', 'meals done', 'meals done', 'meals done', 'workout', 'dinner', 'steps done']);
    expect(day.map((one) => one.at?.getHours())).toEqual([7, 7, 12, 16, 18, 20, undefined]);
    expect(momentsBehind(day)).toBe(4);
  });
  it('keeps the place of a late workout, without its time', () => {
    const late = moments({ now: at(26, 19), logs: { sessions: [lastWeeks] } });
    expect(ids(late).slice(4)).toEqual(['workout', 'dinner', 'steps done']);
    expect(late[4]?.at).toBeUndefined();
  });
  it('puts a workout with no time after the morning, and before what is left later on', () => {
    const early = moments({ now: at(26, 6), logs: { sessions: [], meals: logs.meals.filter(({ date }) => date < at(26, 0)), measurements: [] } });
    expect(ids(early).slice(0, 3)).toEqual(['breakfast', 'workout', 'lunch']);
    const day = moments({ logs: { sessions: [] } });
    expect(ids(day).slice(4)).toEqual(['workout', 'dinner', 'steps done']);
    expect(day[4]?.at).toBeUndefined();
  });
  it('puts the first meals together when there are too many', () => {
    const many = [8, 9, 10, 11, 12, 13].map((hour) => logged(`${hour}`, at(26, hour)));
    const day = moments({ logs: { meals: [...logs.meals.filter(({ date }) => date < at(26, 0)), ...many] } });
    expect(day.length).toBe(mostMoments);
    expect(day.flatMap((one) => (one.kind === 'meals' ? [one.meals.length] : []))).toEqual([4, 1, 1]);
  });
  it('counts a workout done outside the program, on a rest day too', () => {
    const sessions = [session({})];
    for (const planned of [workout, rest, none]) expect(ids(moments({ workout: planned, logs: { sessions } }))).toContain('workout done');
    expect(ids(moments({ workout: rest }))[0]).toBe('rest done');
    expect(ids(moments({ workout: none }))).toContain('program');
  });
  it('asks for no food on a break, and for any meal when none is expected', () => {
    expect(ids(moments({ isOnBreak: true }))).toEqual(expect.arrayContaining(['break']));
    expect(ids(moments({ isOnBreak: true }))).not.toContain('dinner');
    expect(ids(moments({ now: at(26, 23) }))).toContain('nextMeal');
  });
  it('gives a new account its first steps', () => {
    expect(ids(moments({ logs: empty, workout: none, starter: ['firstWorkout', 'firstMeal', 'appleHealth'] }))).toEqual(['program', 'nextMeal', 'weighIn', 'health']);
    expect(ids(moments({ logs: empty, workout: none }))).toEqual(['program', 'nextMeal', 'weighIn']);
  });
});

describe('opensOn', () => {
  const opens = (change: Change = {}, how: Partial<typeof opening> = {}) => {
    const found = opensOn(moments(change), { ...opening, ...how }, change.now ?? now);
    return found && ids([found])[0];
  };
  it('is what is next', () => {
    expect(opens()).toBe('workout');
    expect(opens({ logs: { sessions: [session({})] } })).toBe('dinner');
    expect(opens({ workout: rest })).toBe('dinner');
  });
  it('is a waiting check-in, but a workout under way before that', () => {
    expect(opens({ checkInWeek: at(21, 0) })).toBe('checkIn');
    expect(opens({ checkInWeek: at(21, 0) }, { isUnderWay: true })).toBe('workout');
  });
  it('is the workout once the day is done, or the rest', () => {
    expect(opens({ logs: { sessions: [session({})] } }, { isComplete: true })).toBe('workout done');
    expect(opens({ workout: rest }, { isComplete: true })).toBe('rest done');
  });
  it('is a missed weigh-in only until noon', () => {
    const measurements = logs.measurements.filter(({ date }) => date < at(26, 0));
    const meals = logs.meals.filter(({ date }) => date < at(26, 0));
    expect(opens({ logs: { measurements, meals }, now: at(26, 6) })).toBe('weighIn');
    expect(opens({ logs: { measurements }, now: at(26, 15) })).toBe('workout');
  });
  it('is the program for a new account only', () => {
    const change = { logs: empty, workout: none };
    expect(opens(change, { isNew: true })).toBe('program');
    expect(opens(change)).toBe('nextMeal');
  });
  it('falls back on whatever is left, then on the first', () => {
    expect(opens({ workout: none, isOnBreak: true })).toBe('break');
    expect(opensOn([], opening, now)).toBeUndefined();
  });
});

test("todaysSession is the program's, else the newest that is finished", () => {
  const own = session({ id: 'program' });
  const later = session({ id: 'later', endedAt: at(26, 12) });
  const all = { uid: logs.uid, sessions: [later, own, session({ id: 'open', endedAt: undefined })] };
  expect(todaysSession(all, { kind: 'done', session: own } as unknown as TodaysWorkout, now)?.id).toBe('program');
  expect(todaysSession(all, none, now)?.id).toBe('later');
});
