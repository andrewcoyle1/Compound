import type { MealLog } from '@/models/nutrition';

import { momentLabel, posterSize, ribbonMoment } from './momentText';
import type { Moment } from './moments';

const at = new Date(2026, 11, 26, 17, 30);
const meal = { date: new Date(2026, 11, 26, 7, 15) } as MealLog;
const workout: Moment = { id: 'workout', kind: 'workout', isDone: false, at };
const symbols = new Proxy({}, { get: (_, kind) => kind }) as Parameters<typeof ribbonMoment>[1];

it('labels a moment by its time, a guess with ~, and one without a time by its name', () => {
  expect(momentLabel(workout)).toBe('~5:30');
  expect(momentLabel({ ...workout, isDone: true })).toBe('5:30');
  expect(momentLabel({ ...workout, at: undefined })).toBe('Workout');
  expect(momentLabel({ id: 'm', kind: 'meals', meals: [meal, meal], isDone: true, at })).toBe('2 meals');
});

it('names every kind', () => {
  const kinds = ['checkIn', 'weighIn', 'rest', 'steps', 'program', 'break', 'health', 'nextMeal'] as const;
  expect(kinds.map((kind) => momentLabel({ id: kind, kind, isDone: false, isLast: true, week: at } as Moment))).toEqual(['Check-in', 'Weigh-in', 'Rest', 'Steps', 'Workout', 'Break', 'Health', 'Meal']);
});

it('says the whole time to VoiceOver, and that a guess is one', () => {
  expect(ribbonMoment(workout, symbols)).toMatchObject({ symbol: 'workout', spoken: expect.stringMatching(/^Workout, around 5:30\sPM, as last week$/), value: 'Not done' });
  expect(ribbonMoment({ id: 'm', kind: 'meals', meals: [meal], isDone: true, at: meal.date }, symbols)).toMatchObject({ label: '7:15', spoken: expect.stringMatching(/^Breakfast, 7:15\sAM$/), value: 'Done' });
});

it('sizes a title by its longest word', () => {
  expect(posterSize('Pull Day A', 190)).toBe(60);
  expect(posterSize('Upper Hypertrophy', 190)).toBe(27 + 1);
  expect(posterSize('Weekly Check-In', 350)).toBe(60);
});
