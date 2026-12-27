import type { StravaImportedActivity, WorkoutSession } from '@/models/training';

import { currentStreak, fullName, profilePicture, stravaYear, trainingSummary } from './profile';

const now = new Date(2026, 11, 26, 12);

const workout = (date: Date, minutes = 60): WorkoutSession => ({
  id: `${date.getTime()}`, authorId: 'me', name: 'Push', dateCreated: date, dateModified: date, endedAt: new Date(date.getTime() + minutes * 60_000), exercises: [],
} as unknown as WorkoutSession);

it('names a person by what they typed, else their account', () => {
  const user = { userId: 'me', didCompleteOnboarding: true };
  expect(fullName({ ...user, firstName: 'Alice', submittedFirstName: 'Al', lastName: 'Cooper', submittedLastName: '' })).toBe('Al Cooper');
  expect(fullName(user)).toBeUndefined();
  expect(profilePicture({ ...user, submittedProfileImage: '', photoUrl: 'https://example.com/a.jpg' })).toBe('https://example.com/a.jpg');
});

it('sums up this week and counts each of the last twelve weeks’ training days', () => {
  // Monday first, so the week began on the 21st and the twelve weeks on October 5th.
  const days = [new Date(2026, 11, 26, 9), new Date(2026, 11, 21, 7), new Date(2026, 11, 21, 18), new Date(2026, 11, 20, 9), new Date(2026, 9, 5, 9), new Date(2026, 9, 4, 9)];
  const summary = trainingSummary(days.map((day) => workout(day)), now, 1);
  expect(summary).toMatchObject({ workouts: 3, seconds: 3 * 3600, volumeKg: 0 });
  expect(summary.trainingDays.map(({ at, value }) => [at.getMonth() + 1, at.getDate(), value])).toEqual([[10, 5, 1], [12, 20, 1], [12, 21, 2], [12, 26, 1]]);
});

it('adds up this year on Strava, newest first', () => {
  const activity = (id: string, startDate: Date): StravaImportedActivity => ({ id, name: id, sportType: 'Run', startDate, elapsedTime: 700, movingTime: 600, distance: 2000 });
  const activities = [activity('a', new Date(2026, 0, 1)), activity('b', new Date(2026, 5, 1)), activity('c', new Date(2025, 11, 31))];
  expect(stravaYear(activities, now)).toMatchObject({ count: 2, meters: 4000, seconds: 1200, latest: [{ id: 'b' }, { id: 'a' }] });
  expect(stravaYear([activities[2]!], now)).toBeUndefined();
});

it('keeps a streak until a whole week has passed without a workout', () => {
  const trained = (date: Date, weekStreakCount?: number) => [{ ...workout(date), weekStreakCount }];
  // Monday first: this week began on the 21st, and the last on the 14th.
  expect(currentStreak(trained(new Date(2026, 11, 22), 4), now, 1)).toBe(4);
  expect(currentStreak(trained(new Date(2026, 11, 14), 4), now, 1)).toBe(4);
  expect(currentStreak(trained(new Date(2026, 11, 13), 4), now, 1)).toBeUndefined();
  expect(currentStreak(trained(new Date(2026, 11, 22), 1), now, 1)).toBeUndefined();
  expect(currentStreak([], now, 1)).toBeUndefined();
});
