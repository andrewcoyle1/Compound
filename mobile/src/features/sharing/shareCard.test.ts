import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';
import type { User } from '@/models/user';
import type { WeeklyReview } from '@/features/today/weeklyReview';

import { readWebLink, webLink, weekCard, workoutCard } from './shareCard';

const at = (day: number, hour = 9, minute = 0) => new Date(2026, 11, day, hour, minute);
const set = (fields: Partial<WorkoutSet>): WorkoutSet => ({ id: 's', authorId: 'ana', index: 0, isWarmup: false, dateCreated: at(1), completedAt: at(1), ...fields });
const lift = (name: string, weightKg: number) =>
  ({ id: name, authorId: 'ana', templateId: name, name, trackingMode: 'weightReps', index: 0, sets: [set({ weightKg, reps: 5 })] }) as unknown as WorkoutExercise;
const names = ['Squat', 'Bench Press', 'Row', 'Deadlift'];
const session = (id: string, day: number, fields: Partial<WorkoutSession> = {}) =>
  ({ id, authorId: 'ana', name: 'Push A', dateCreated: at(day), endedAt: at(day, 10, 5), isRestDay: false, likedByUserIds: [], exercises: [], ...fields }) as unknown as WorkoutSession;
const author = { userId: 'ana', submittedFirstName: 'Ana', submittedLastName: 'Lopez', username: 'analifts', photoUrl: 'https://example.com/ana.jpg' } as unknown as User;

const history = [session('before', 21, { exercises: names.map((name) => lift(name, 60)) })];
const best = session('best', 23, { exercises: names.map((name) => lift(name, 100)), weekStreakCount: 6 });
const shared = { session: best, author, history: [...history, best], distanceUnit: 'kilometers', firstWeekday: 1 } as const;

describe('a workout', () => {
  it('is drawn as a story with its figures, three records, its streak and its place in the week', () => {
    expect(workoutCard(shared, 'story')).toEqual({
      isStory: true,
      name: 'Ana',
      avatarUrl: 'https://example.com/ana.jpg',
      title: 'Push A',
      date: 'Wednesday, December 23',
      stats: [{ label: 'Duration', value: '1h 5m' }, { label: 'Volume', value: '2,000 kg' }, { label: 'Sets', value: '4' }],
      highlights: [
        ...names.slice(0, 3).map((name) => ({ text: `PR: ${name} 100 kg × 5`, symbol: 'trophy.fill', tint: 'yellow' })),
        { text: '6-week streak', symbol: 'flame.fill', tint: 'orange' },
        { text: '2nd workout of the week', symbol: 'calendar', tint: 'blue' },
      ],
    });
  });

  it('has room for two records on a square', () => {
    const { isStory, highlights } = workoutCard(shared, 'square');
    expect([isStory, highlights.filter(({ tint }) => tint === 'yellow').length]).toEqual([false, 2]);
  });

  it('names its author by first name alone', () => {
    expect(JSON.stringify(workoutCard(shared, 'story'))).not.toMatch(/Lopez|analifts/);
  });

  it('leaves out what there is nothing of', () => {
    const short = session('short', 23, { endedAt: at(23, 9, 45), exercises: [{ ...lift('Plank', 0), trackingMode: 'timeOnly', sets: [set({ durationSec: 60 })] }] });
    const card = workoutCard({ ...shared, session: short, author: undefined, history: [short] }, 'story');
    expect(card).toMatchObject({ name: undefined, stats: [{ label: 'Duration', value: '45m' }, { label: 'Set', value: '1' }], highlights: [] });
  });
});

it('draws a week from its training alone', () => {
  const personalRecords = names.map((exerciseName) => ({ exerciseName, trackingMode: 'weightReps' as const, value: 100, reps: 5, weightUnit: 'kilograms' as const }));
  const review = { weekStart: '2026-12-21', lastDay: '2026-12-27', sessionCount: 2, goal: 3, volumeKg: 5040.4, volumeChange: 0.2, volumeUnit: 'kilograms', personalRecords, trendKg: 81.2 } as unknown as WeeklyReview;
  const card = weekCard(review, true, 'kilometers');
  expect(card).toMatchObject({
    title: 'Weekly Review',
    date: 'Dec 21 – Dec 27',
    takeaway: 'Volume up 20% on last week.',
    stats: [{ label: 'Sessions', value: '2 of 3' }, { label: 'Volume', value: '5,040 kg' }, { label: 'PRs', value: '4' }],
  });
  expect(card.highlights.map(({ text }) => text)).toEqual(names.slice(0, 3).map((name) => `${name} 100 kg × 5`));
  expect(JSON.stringify(card)).not.toContain('81.2');
});

describe('the web page', () => {
  it('leads back to its workout', () => {
    const link = webLink(best, author);
    expect(link).toBe('https://compound-development.web.app/s/ana/best');
    expect(readWebLink(link!)).toEqual({ authorId: 'ana', sessionId: 'best' });
  });

  it.each([
    ['of an unknown author', best, undefined],
    ['of a private account', best, { ...author, isPrivate: true }],
    ['not finished', { ...best, endedAt: undefined }, author],
    ['deleted', { ...best, deletedAt: at(24) }, author],
    ['hidden', { ...best, hidden: true }, author],
  ])('is missing for one %s', (_, one, by) => expect(webLink(one, by)).toBeUndefined());
});
