import { sampleLogs } from '@/sample/logs';

import { buildChecklist } from './checklist';
import { type Logs, dayOf, dueCheckIn, goalWeeklyChange, hasWeekToReview, proteinGap, remainingStarterSteps, stepGoal, streakOf, trainedToday, weighIn } from './day';

/** Saturday. */
const now = new Date(2026, 11, 26, 18, 30);
const at = (day: number, hour = 8, month = 11) => new Date(2026, month, day, hour);
const weighed = (date: Date, weightKg?: number) => ({ id: `${date.getTime()}`, authorId: 'me', date, dateCreated: date, weightKg, source: 'manual' }) as Logs['measurements'][number];
const session = (fields: object) => ({ id: 's', authorId: 'me', name: 'Legs', dateCreated: at(26, 9), endedAt: at(26, 10), exercises: [], ...fields }) as unknown as Logs['sessions'][number];

describe('weighIn', () => {
  it('compares the latest with the last one a week or more before it', () => {
    expect(weighIn([weighed(at(17), 83), weighed(at(19), 82.5), weighed(at(21), 90), weighed(at(26), 82)], now)).toEqual({
      latestKg: 82, isToday: true, weekChangeKg: -0.5,
    });
  });
  it('skips measurements with no weight', () => {
    expect(weighIn([weighed(at(25), 82), weighed(at(26))], now)).toEqual({ latestKg: 82, isToday: false, weekChangeKg: undefined });
  });
  it('says nothing about this week when the latest is a week old', () => {
    expect(weighIn([weighed(at(10), 84), weighed(at(19), 82)], now)).toEqual({ latestKg: 82, isToday: false, weekChangeKg: undefined });
  });
  it('has nothing without a weigh-in', () => expect(weighIn([], now)).toEqual({ isToday: false }));
});

test('goalWeeklyChange is signed by the objective, and only while active', () => {
  const goal = { goalId: 'g', userId: 'me', objective: 'loseWeight', weeklyChangeKg: 0.4, status: 'active', createdAt: now, startingWeightKg: 84, targetWeightKg: 78 } as NonNullable<Logs['goal']>;
  expect(goalWeeklyChange(goal)).toBe(-0.4);
  expect(goalWeeklyChange({ ...goal, objective: 'gainWeight' })).toBe(0.4);
  expect(goalWeeklyChange({ ...goal, objective: 'maintain' })).toBeUndefined();
  expect(goalWeeklyChange({ ...goal, status: 'completed' })).toBeUndefined();
});

test('stepGoal is the choice, else goes by age, changing on the 60th birthday', () => {
  const born = (submittedDateOfBirth?: Date) => ({ userId: 'me', submittedDateOfBirth }) as Logs['profile'];
  expect(stepGoal({ dailyStepGoal: 12000 } as Logs['analyticsSettings'], born(), now)).toBe(12000);
  expect(stepGoal(undefined, born(), now)).toBe(8000);
  expect(stepGoal(undefined, born(new Date(1966, 11, 26)), now)).toBe(7000);
  expect(stepGoal(undefined, born(new Date(1966, 11, 27)), now)).toBe(8000);
});

test('proteinGap shows from 5 pm and from 20 g', () => {
  const eaten = (protein: number, proteinTarget?: number) => ({ protein, proteinTarget, calories: 0, mealsLogged: 1 });
  expect(proteinGap(eaten(100, 165), now)).toBe(65);
  expect(proteinGap(eaten(100, 165), at(26, 16))).toBeUndefined();
  expect(proteinGap(eaten(146, 165), now)).toBeUndefined();
  expect(proteinGap(eaten(0), now)).toBeUndefined();
});

describe('dueCheckIn', () => {
  const dietPlan = { createdAt: at(1) } as Logs['dietPlan'];
  const monday = at(21, 0);
  it('is due from the weekday until done or skipped', () => {
    expect(dueCheckIn({ dietPlan }, now)).toEqual(monday);
    expect(dueCheckIn({ dietPlan, record: { lastCompletedWeekStart: monday } }, now)).toBeUndefined();
    expect(dueCheckIn({ dietPlan, record: { lastSkippedWeekStart: monday } }, now)).toBeUndefined();
    expect(dueCheckIn({ dietPlan, record: { lastCompletedWeekStart: at(14, 0) } }, now)).toEqual(monday);
  });
  it('waits during a logging break', () => expect(dueCheckIn({ dietPlan, pause: { startDate: at(24) } }, now)).toBeUndefined());
  it('has nothing to review without a plan, or in the plan’s first week', () => {
    expect(dueCheckIn({}, now)).toBeUndefined();
    expect(dueCheckIn({ dietPlan: { createdAt: at(21, 9) } as Logs['dietPlan'] }, now)).toBeUndefined();
  });
});

describe('the sample account', () => {
  const { logs, workout, friends, friendSessions } = sampleLogs(now);

  it('has done all of today but train and eat', () => {
    expect(buildChecklist(dayOf(logs, workout, now)).map(({ kind, isDone }) => [kind, isDone])).toEqual([
      ['training', false], ['nutrition', false], ['weighIn', true], ['steps', true],
    ]);
  });
  it('trains Pull Day A today, in week 3', () => {
    expect(workout).toMatchObject({ kind: 'planned', plan: { name: 'Pull Day A' }, slot: { cycleIndex: 2, position: 1 } });
  });
  it('has a streak, a week to review and nothing left to start', () => {
    const streak = streakOf(logs, now, 1);
    expect(streak.week).toHaveLength(7);
    expect(streak.week[0]?.dayKey).toBe('2026-12-21');
    expect(streak.week.filter(({ isTrained }) => isTrained)).toHaveLength(streak.sessionsThisWeek);
    expect(streak.totalWorkouts).toBe(logs.sessions.length);
    expect(hasWeekToReview(logs, now, 1)).toBe(true);
    expect(remainingStarterSteps(logs, now)).toEqual([]);
  });
  it('names the friends who trained today in order', () => expect(trainedToday(friends, friendSessions, now).map(({ name }) => name)).toEqual(['Bob', 'Charlie', 'Dana']));
});

test('a new account has every step left, and rest days and deleted workouts are nothing to review', () => {
  const empty: Logs = { uid: 'me', profile: { userId: 'me' } as Logs['profile'], sessions: [], meals: [], measurements: [], steps: [] };
  expect(remainingStarterSteps(empty, now)).toHaveLength(4);
  const lastWeek = { dateCreated: at(16), endedAt: at(16, 9) };
  expect(hasWeekToReview({ ...empty, sessions: [session(lastWeek)] }, now, 1)).toBe(true);
  expect(hasWeekToReview({ ...empty, sessions: [session({ ...lastWeek, isRestDay: true }), session({ ...lastWeek, deletedAt: now })] }, now, 1)).toBe(false);
});
