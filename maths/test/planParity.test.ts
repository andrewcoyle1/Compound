import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { PLAN_GENERATOR } from '../src/trainingPlan.ts';
import type { Case } from './fixture.ts';

// The script is plain JavaScript, so it is loaded by its address.
const script = await import(new URL('../scripts/plan-parity.mjs', import.meta.url).href);

test('the plan fixture is what the maths gives', () => {
  const committed = JSON.parse(readFileSync(script.target, 'utf8'));
  const now = script.planParity();
  assert.equal(committed.generator, PLAN_GENERATOR);
  // One case at a time: a whole diff of this file is unreadable.
  assert.deepEqual(Object.keys(committed), Object.keys(now));
  now.seasons.forEach((c: Case, i: number) => assert.deepEqual(committed.seasons[i], c, c.name));
  assert.deepEqual(committed, now, 'run `npm run plan-parity` after a deliberate change, and read the diff');
});

test('the plan fixture tries every distance, profile, warning, note, workout and proposal', () => {
  const { seasons } = script.planParity() as { seasons: Case[] };
  const seen = (values: unknown[]) => new Set(values).size;
  assert.ok(seasons.length >= 40);
  assert.equal(seen(seasons.slice(0, 42).map((c) => `${c.profile} ${c.name.split(',')[0]}`)), 21);
  assert.equal(seen(seasons.flatMap((c) => c.expected.blocks.flatMap((b: Case) => b.warnings))), 7);
  assert.equal(seen(seasons.flatMap((c) => c.expected.warnings)), 2);
  assert.equal(seen(seasons.flatMap((c) => c.adjusted.flatMap((a: Case) => a.expected.notes))), 10);
  assert.equal(seen(seasons.flatMap((c) => c.workouts.flatMap((w: Case) => w.expected.map((x: Case | null) => x?.name)))), 10);
  const checks = seasons.flatMap((c) => c.checks as Case[]);
  assert.equal(seen(checks.map((c) => c.expected?.reason)), 3);
  assert.equal(seen(checks.map((c) => c.kind)), 9);
});
