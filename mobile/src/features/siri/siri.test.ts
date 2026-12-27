import { Refusal } from '@/data/companion';
import { sampleUser } from '@/features/auth/auth';
import { widgetSnapshot } from '@/features/widgets/snapshot';
import { runFor } from '@/features/programs/schedule';
import { sampleWorkout } from '@/sample/workout';
import { sampleDocuments } from '@/sample/documents';
import { mesocycle, workoutTemplate } from '@/models/training';
import { user } from '@/models/user';

import { dayOf, startable, todayAnswer, weekSentence, weighIn } from './siri';

jest.mock('expo-sqlite/kv-store', () => ({}));

const now = new Date(2026, 11, 26, 9);
const documents = sampleDocuments(now);
const { sessions } = sampleWorkout(now).planning;
const block = mesocycle.decode(Object.entries(documents).find(([path]) => path.includes('/mesocycles/'))![1]);
const run = runFor(block, undefined, sessions);
const workoutDay = block.workoutTemplates.find(({ exercises }) => exercises.length > 0)!;

describe('what Siri is told', () => {
  it('offers the library and the days of the mesocycle, each once and never a rest day', () => {
    const own = workoutTemplate.decode(workoutTemplate.encode({ ...workoutDay, name: 'My version' }));
    const all = startable([own], run);
    expect(all.filter(({ workoutId }) => workoutId === workoutDay.workoutId).map(({ name }) => name)).toEqual(['My version']);
    expect(all.every(({ exercises }) => exercises.length > 0)).toBe(true);
    expect(startable([], undefined)).toEqual([]);
  });

  it('starts a day of the mesocycle as part of it, and anything else on its own', () => {
    expect(dayOf(workoutDay.workoutId, run, sessions, now)).toMatchObject({ mesocycleId: block.id });
    expect(dayOf('another', run, sessions, now)).toBeUndefined();
    expect(dayOf(workoutDay.workoutId, undefined, sessions, now)).toBeUndefined();
  });

  it('logs a weight in the unit said, else the app’s, and refuses one it must have misheard', () => {
    expect(weighIn({ value: 80 }, undefined)).toEqual({ kilograms: 80, unit: 'kilograms', sentence: 'Logged 80 kg.' });
    expect(weighIn({ value: 176.4 }, 'pounds')).toMatchObject({ unit: 'pounds', sentence: 'Logged 176.4 lb.' });
    expect(weighIn({ value: 176.4 }, 'pounds').kilograms).toBeCloseTo(80, 1);
    expect(weighIn({ value: 80, unit: 'kilograms' }, 'pounds').kilograms).toBe(80);
    expect(() => weighIn({ value: 8 }, 'kilograms')).toThrow(Refusal);
    expect(() => weighIn({ value: 'eighty' }, 'kilograms')).toThrow(Refusal);
  });

  it('says how the week is going', () => {
    expect(weekSentence(0, 3)).toContain('goal is 3');
    expect(weekSentence(1, 3)).toContain('2 to go');
    expect(weekSentence(4, 3)).toContain('hit your goal of 3');
  });

  it('names today’s workout, or says there is none', () => {
    expect(todayAnswer(undefined, sessions, now)).toEqual({ sentence: expect.stringContaining('active mesocycle') });
    const answer = todayAnswer({ ...run, startedAt: new Date(now.getTime() + 1) }, [], now);
    expect(answer.sentence).toContain(answer.workout ? answer.workout.name : 'rest day');
  });
});

describe('the widgets', () => {
  it('get today’s and tomorrow’s workout and the week, dated as Swift counts', () => {
    const profile = user.decode(documents[`users/${sampleUser.uid}`]!);
    const snapshot = widgetSnapshot({ profile, run, sessions, now, firstWeekday: 1 });
    expect(snapshot.day * 1000 + Date.UTC(2001, 0, 1)).toBe(new Date(2026, 11, 26).getTime());
    expect(snapshot.updatedAt - snapshot.day).toBe(9 * 3600);
    expect(snapshot.todaysWorkout).toMatchObject({ name: expect.any(String), isRestDay: expect.any(Boolean) });
    expect(snapshot.upcomingWorkout?.isCompleted).toBe(false);
    for (const count of [snapshot.currentStreak, snapshot.sessionsThisWeek, snapshot.weeklyGoal]) expect(Number.isInteger(count)).toBe(true);
    expect(widgetSnapshot({ profile, run: undefined, sessions, now, firstWeekday: 1 }).todaysWorkout).toBeUndefined();
  });
});
