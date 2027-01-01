import { test } from 'node:test';

import { shortFoodDay, shortFoodDayRests, usualMeal } from '../src/index.ts';
import { assertMatches, fixture } from './fixture.ts';

const cases = fixture('short-food-day');

test('the question comes only when a day looks short', () => {
  for (const { name, input, expected } of cases.shortDay!) {
    const { past, ...day } = input;
    assertMatches(shortFoodDay(day, past), expected, name);
  }
});

test('two yeses or two ignored questions running rest it for two weeks', () => {
  for (const { name, input, expected } of cases.rests!) {
    assertMatches(shortFoodDayRests(input as any), expected, name);
  }
});

test('a usual meal is the middle of the last fourteen', () => {
  for (const { name, input, expected } of cases.usualMeal!) {
    assertMatches(usualMeal(input as any), expected, name);
  }
});
