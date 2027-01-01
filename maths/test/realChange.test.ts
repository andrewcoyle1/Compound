import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  isRealChange,
  isRealWeightChange,
  liftChange,
  repsChange,
  stepsChange,
  studentT,
  TAPE_ERROR_CM,
  tapeChange,
} from '../src/index.ts';
import { assertClose, assertMatches, fixture } from './fixture.ts';

const cases = fixture('progress');

test('a change counts only when it is bigger than its own give or take', () => {
  for (const { input, expected } of cases.realChange!) assert.equal(isRealChange(input.change, input.firstSD, input.lastSD), expected, JSON.stringify(input));
});

test('the weight trend is held to the noise of a weigh-in at each end', () => {
  for (const { input, expected } of cases.realWeightChange!) assert.equal(isRealWeightChange(input.firstKg, input.lastKg), expected, JSON.stringify(input));
});

test('a lift is its last three workouts against its first three', () => {
  for (const { input, expected } of cases.liftChange!) assertMatches(liftChange(input.bests), expected, JSON.stringify(input));
});

test('reps are held to a share of them, and to one rep at least', () => {
  for (const { input, expected } of cases.repsChange!) assertMatches(repsChange(input.bests), expected, JSON.stringify(input));
});

test('each place on the tape has its own error', () => {
  for (const { input, expected } of cases.tapeChange!) {
    assertMatches(tapeChange(input.readings, TAPE_ERROR_CM[input.site as keyof typeof TAPE_ERROR_CM]), expected, JSON.stringify(input));
  }
});

test('steps are compared by whole weeks', () => {
  for (const { input, expected } of cases.stepsChange!) assertMatches(stepsChange(input.before, input.now), expected, JSON.stringify(input));
});

test('the t expansion agrees with the tables where it is least exact', () => {
  assertClose(studentT(1.281552, 6), 1.4398, 0.002);
  assertClose(studentT(1.959964, 6), 2.4469, 0.002);
  assertClose(studentT(1.281552, 24), 1.3178, 0.001);
});
