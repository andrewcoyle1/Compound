import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

// Fixture cases are JSON whose shape each test's runner knows.
export type Case = Record<string, any>;

/** The parity cases recorded from the Swift app, by section. */
export function fixture(name: string): Record<string, Case[]> {
  return JSON.parse(readFileSync(new URL(`../../contracts/fixtures/${name}-parity.json`, import.meta.url), 'utf8'));
}

/** Equal JSON values, numbers within a millionth: the languages round the last bit apart. */
export function assertMatches(actual: any, expected: any, path: string): void {
  if (typeof expected === 'number') {
    assert.equal(typeof actual, 'number', `${path}: expected a number, got ${actual}`);
    assert.ok(Math.abs(actual - expected) <= 1e-6 * Math.max(1, Math.abs(expected)), `${path}: ${actual} != ${expected}`);
  } else if (Array.isArray(expected)) {
    assert.equal(actual?.length, expected.length, `${path}: length`);
    expected.forEach((value, i) => assertMatches(actual[i], value, `${path}[${i}]`));
  } else if (expected !== null && typeof expected === 'object') {
    assert.deepEqual(Object.keys(actual ?? {}).sort(), Object.keys(expected).sort(), `${path}: keys`);
    for (const key of Object.keys(expected)) assertMatches(actual[key], expected[key], `${path}.${key}`);
  } else {
    assert.equal(actual, expected, path);
  }
}

export function assertClose(actual: number | null | undefined, expected: number, within = 1e-9): void {
  assert.ok(actual != null && Math.abs(actual - expected) <= within, `${actual} is not within ${within} of ${expected}`);
}
