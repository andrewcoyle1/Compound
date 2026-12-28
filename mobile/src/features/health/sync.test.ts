import { memoryHealth } from '@/data/health';
import { memoryStore } from '@/data/memoryStore';

import { readFill } from './fill';
import { healthSync } from './sync';

jest.mock('expo-sqlite/kv-store', () => ({}));

const now = new Date(2026, 11, 27, 12);
const made = (health = memoryHealth({ steps: new Map([['2026-12-26', 8000]]) })) => {
  const store = memoryStore();
  const report = jest.fn();
  return { health, store, report, sync: healthSync({ health, store, uid: 'me', since: undefined, now: () => now, report }) };
};

it('asks from a button, and imports', async () => {
  const { health, store, sync } = made();
  await sync.connect('steps');
  expect(health.asked).toContain('steps');
  expect(store.documents.size).toBe(1);
});
it('never asks by itself', async () => {
  const { health, store, sync } = made();
  await sync.refresh('steps');
  expect(health.asked.size + store.documents.size).toBe(0);
  await sync.connect('steps');
  health.held.steps = new Map([['2026-12-26', 9000]]);
  await sync.refresh('steps');
  expect([...store.documents.values()]).toMatchObject([{ number: 9000 }]);
});
it('runs again for a request made during a run', async () => {
  const { health, sync } = made();
  const read = jest.spyOn(health, 'dailySteps');
  await Promise.all([sync.connect('steps'), sync.connect('steps'), sync.connect('steps')]);
  expect(read).toHaveBeenCalledTimes(2);
});
it('only reports a failure', async () => {
  const { health, report, sync } = made();
  jest.spyOn(health, 'dailySteps').mockRejectedValue(new Error('locked'));
  await sync.connect('steps');
  expect(report).toHaveBeenCalledTimes(1);
});
it('does nothing where there is no Apple Health', async () => {
  const { store, sync } = made(memoryHealth({ isAvailable: false, steps: new Map([['2026-12-26', 8000]]) }));
  await sync.connect('steps');
  expect(store.documents.size).toBe(0);
});

describe('readFill', () => {
  const weights = { min: 30, max: 500 };
  const fill = (question: Parameters<typeof readFill>[1], held: Parameters<typeof memoryHealth>[0]) => readFill(memoryHealth(held), question, { now, weights });
  it('answers what is there', async () => {
    expect(await fill('sex', { sex: 'female' })).toEqual({ submittedGender: 'female' });
    expect(await fill('height', { heightCentimeters: 170.4 })).toEqual({ submittedHeightCentimeters: 170 });
    expect(await fill('birth', { dateOfBirth: new Date(1990, 0, 1) })).toEqual({ submittedDateOfBirth: new Date(1990, 0, 1) });
  });
  it('answers nothing for what is missing or can’t be shown', async () => {
    expect(await fill('sex', {})).toBeUndefined();
    expect(await fill('weight', { weightKilograms: 12 })).toBeUndefined();
    expect(await fill('birth', { dateOfBirth: new Date(2030, 0, 1) })).toBeUndefined();
    expect(await fill('height', { isAvailable: false, heightCentimeters: 170 })).toBeUndefined();
  });
});
