import assert from 'node:assert/strict';
import { test } from 'node:test';

import { besideUsual, usualLoad } from '../src/index.ts';

test('the usual is the middle of the last six times, once there are two', () => {
  assert.equal(usualLoad([]), null);
  assert.equal(usualLoad([16]), null);
  assert.equal(usualLoad([16, 18]), 17);
  assert.equal(usualLoad([40, 10, 12, 14, 16, 18, 20]), 15);
});

test('within a twentieth is about the usual', () => {
  assert.equal(besideUsual(95, 100), 'about');
  assert.equal(besideUsual(105, 100), 'about');
  assert.equal(besideUsual(94, 100), 'less');
  assert.equal(besideUsual(106, 100), 'more');
});
