import { memoryDeviceStore } from '@/data/deviceStore';
import { removed } from '@/data/store';
import { sampleUser } from '@/features/auth/auth';
import type { Macrocycle, Mesocycle, WorkoutSession, WorkoutTemplate } from '@/models/training';
import type { User } from '@/models/user';
import { sampleWorkout } from '@/sample/workout';

import { type Finishing, finishing, streakSettings } from './finish';
import { keepUnitPreference, keptWorkouts, unitPreference } from './keptWorkout';
import { finished, reduce } from './model';

jest.mock('expo-sqlite/kv-store', () => ({}));

const { uid } = sampleUser;
/** A Saturday. */
const now = new Date(2026, 11, 26, 19);
const day = (days: number, hour = 18) => new Date(2026, 11, 26 + days, hour);

const workout = (id: string, days: number, rest: Partial<WorkoutSession> = {}): WorkoutSession => ({
  id, authorId: uid, name: id, dateCreated: day(days), dateModified: day(days), endedAt: day(days, 19), exercises: [], isRestDay: false, likedByUserIds: [], ...rest,
});
const { planning } = sampleWorkout(now);
const push = planning.sessions[0]!;
const plan = (workoutId: string, isRest = false): WorkoutTemplate => ({
  workoutId, authorId: uid, name: workoutId, dateCreated: day(-9), dateModified: day(-9),
  exercises: isRest ? [] : [{ id: workoutId, exercise: planning.library[0]!, setTargets: [], setRestTimers: true, substituteExerciseIds: [], setTargetsByMicrocycle: [] }],
});
const mesocycle = (id: string): Mesocycle => ({
  id, authorId: uid, name: id, numMicrocycles: 1, deload: 'none', periodisation: false, dateCreated: day(-9), dateModified: day(-9),
  workoutTemplates: [plan('a'), plan('rest-1', true), plan('rest-2', true), plan('b')],
}) as Mesocycle;
const macrocycle: Macrocycle = {
  id: 'macro', authorId: uid, name: 'Macro', mesocycleIds: ['meso', 'next'], status: 'active', mesocycleIndex: 0, mesocycleStartedAt: day(-9), startMicrocycleIndex: 0, skips: [],
  iteration: 1, dateCreated: day(-9), dateModified: day(-9),
};
const given = (over: Partial<Finishing> = {}): Finishing => ({
  profile: { userId: uid, weeklySessionGoal: 2, submittedActiveMesocycleId: 'meso' } as User,
  sessions: [], mesocycles: [mesocycle('meso')], macrocycles: [macrocycle], privateSettings: undefined, now, firstWeekday: 1, newId: () => 'new', ...over,
});
const pathsOf = (changes: { path: string; stored?: object }[]) => changes.map(({ path, stored }) => `${stored ? '' : '-'}${path.split('/').slice(-2).join('/')}`);

describe('finishing', () => {
  it('saves the workout with its streak, and the streak for the reminder', () => {
    const sessions = [workout('x', -2), workout('y', -8), workout('z', -9)];
    const [session, streak] = finishing(workout('new-one', 0), given({ sessions, mesocycles: [] }));
    expect(session).toMatchObject({ path: `users/${uid}/workout_sessions/new-one`, stored: { week_streak_count: 2 } });
    expect(streak).toEqual({
      path: `users/${uid}/private/settings`,
      stored: { week_streak: 2, week_sessions: 2, week_goal: 2, week_ends_at: new Date(2026, 11, 28), last_trained_at: day(0) },
    });
  });

  it('leaves the streak alone when it has not changed', () => {
    const settings = given({ mesocycles: [] });
    const session = workout('one', 0);
    expect(finishing(session, { ...settings, privateSettings: streakSettings([session], settings) as Finishing['privateSettings'] })).toHaveLength(1);
  });

  it('counts only finished work', () => {
    const none = [workout('rest', 0, { isRestDay: true }), workout('deleted', 0, { deletedAt: now }), workout('open', 0, { endedAt: undefined })];
    expect(streakSettings(none, given())).toMatchObject({ weekSessions: 0, lastTrainedAt: undefined });
  });

  it('takes the rest days that follow, and drops the one trained through', () => {
    const today = workout('today-rest', 0, { isRestDay: true, mesocycleId: 'meso' });
    const taken = workout('taken', 2, { isRestDay: true, mesocycleId: 'meso', workoutTemplateId: 'rest-2' });
    const changes = finishing(workout('done', 0, { mesocycleId: 'meso', workoutTemplateId: 'a' }), given({ sessions: [today, taken] }));
    expect(pathsOf(changes)).toEqual(['workout_sessions/done', 'private/settings', '-workout_sessions/today-rest', 'workout_sessions/new']);
    expect(changes[3]?.stored).toMatchObject({ workout_template_id: 'rest-1', is_rest_day: true, date_created: new Date(2026, 11, 27), ended_at: new Date(2026, 11, 27) });
  });

  it('takes the rest day after the day it began, when it ended past midnight', () => {
    const late = workout('late', 0, { dateCreated: day(0, 23), endedAt: day(1, 0), mesocycleId: 'meso', workoutTemplateId: 'a' });
    const evening = workout('evening-rest', 0, { isRestDay: true, mesocycleId: 'meso' });
    const changes = finishing(late, given({ sessions: [evening], now: day(1, 0) }));
    expect(pathsOf(changes)).toContain('-workout_sessions/evening-rest');
    expect(changes.find(({ stored }) => stored && 'workout_template_id' in stored && stored.workout_template_id === 'rest-1')?.stored).toMatchObject({ date_created: new Date(2026, 11, 27) });
  });

  it('moves on to the next mesocycle after the last workout, and completes the macrocycle after the last mesocycle', () => {
    const first = workout('first', -2, { mesocycleId: 'meso', workoutTemplateId: 'a' });
    const last = workout('last', 0, { mesocycleId: 'meso', workoutTemplateId: 'b' });
    const changes = finishing(last, given({ sessions: [first] }));
    expect(changes.slice(-2)).toMatchObject([
      { path: `users/${uid}/macrocycles/macro`, stored: { mesocycle_index: 1, start_microcycle_index: removed, mesocycle_started_at: now } },
      { path: `users/${uid}`, stored: { submitted_active_mesocycle_id: 'next' } },
    ]);
    const only = { ...macrocycle, mesocycleIds: ['meso'] };
    expect(finishing(last, given({ sessions: [first], macrocycles: [only] })).at(-1)?.stored).toMatchObject({ status: 'completed' });
  });
});

describe('the workout on the device', () => {
  const { tracker, surroundings, at } = sampleWorkout(now);
  const logged = reduce(tracker, { type: 'log', setId: tracker.session.exercises[0]!.sets[1]!.id }, surroundings, at);

  it('carries on as it was, dates and rest included', () => {
    const device = memoryDeviceStore();
    keptWorkouts(device).keep(uid, logged);
    const { undo: _undo, keypad: _keypad, ...kept } = logged;
    expect(keptWorkouts(device).read(uid)).toEqual(kept);
    expect(keptWorkouts(device).read('someone-else')).toBeUndefined();
    expect(finished(keptWorkouts(device).read(uid)!, surroundings, at)).toEqual(finished(logged, surroundings, at));
  });

  it('moves one it cannot read aside', () => {
    const device = memoryDeviceStore();
    const report = jest.fn();
    device.set(`active_workout_${uid}`, '{"version":9}');
    expect(keptWorkouts(device, report).read(uid)).toBeUndefined();
    expect(device.get(`active_workout_${uid}_unreadable`)).toBe('{"version":9}');
    expect(report).toHaveBeenCalled();
  });

  it('keeps the unit chosen for an exercise', () => {
    const device = memoryDeviceStore();
    const defaults = { weightUnit: 'kilograms', isChosen: false, distanceUnit: 'meters' } as const;
    expect(unitPreference(device, uid, push.id, defaults)).toEqual(defaults);
    keepUnitPreference(device, uid, push.id, { weightUnit: 'pounds', isChosen: true, distanceUnit: 'miles' });
    expect(unitPreference(device, uid, push.id, defaults)).toEqual({ weightUnit: 'pounds', isChosen: true, distanceUnit: 'miles' });
  });
});
