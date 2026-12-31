import assert from 'node:assert/strict';
import { test } from 'node:test';

import { isRealChange, isRealWeightChange } from '../src/index.ts';
import { fixture } from './fixture.ts';

const { realChange, realWeightChange } = fixture('progress');

test('a change counts only when it is bigger than its own give or take', () => {
  for (const { input, expected } of realChange!) assert.equal(isRealChange(input.change, input.firstSD, input.lastSD), expected, JSON.stringify(input));
});

test('the weight trend is held to the noise of a weigh-in at each end', () => {
  for (const { input, expected } of realWeightChange!) assert.equal(isRealWeightChange(input.firstKg, input.lastKg), expected, JSON.stringify(input));
});
