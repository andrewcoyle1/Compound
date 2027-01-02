import { test } from 'node:test';

import { minutesAsleep, shortNight } from '../src/index.ts';
import { assertMatches, fixture } from './fixture.ts';

const cases = fixture('short-night');

test('a night is short only under six hours, and an hour under the usual', () => {
  for (const { name, input, expected } of cases.shortNight!) {
    assertMatches(shortNight(input.lastNight, input.past), expected, name);
  }
});

test('each minute asleep counts once', () => {
  for (const { name, input, expected } of cases.minutesAsleep!) {
    assertMatches(minutesAsleep(input.spans, input.start, input.end), expected, name);
  }
});
