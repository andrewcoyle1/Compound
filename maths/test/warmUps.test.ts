import { test } from 'node:test';

import { generateWarmUps, warmedBy } from '../src/index.ts';
import { assertMatches, fixture } from './fixture.ts';

const cases = fixture('warm-ups');

test('a muscle is warm once something earlier trained it directly', () => {
  for (const { name, input, expected } of cases.warmedBy!) {
    assertMatches(warmedBy(input.mainMuscles, input.earlier), expected, name);
  }
});

test('warm muscles keep only the heaviest warm-ups', () => {
  for (const { name, input, expected } of cases.warmUps!) {
    const sets = generateWarmUps({ trackingMode: 'weightReps', setTargets: [], newId: () => '', ...input });
    assertMatches(sets.map((set) => [set.weightKg, set.reps]), expected, name);
    assertMatches(sets.map((set) => set.index), sets.map((_, i) => i + 1), name);
  }
});
