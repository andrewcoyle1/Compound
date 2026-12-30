import { mealLog } from '@/models/nutrition';

import { memoryStore } from './memoryStore';
import { removed, watchModel, writeLocally } from './store';

/** For a callback the test expects never to be called. */
const unexpected = (...details: unknown[]) => {
  throw new Error(`Unexpected: ${details.join(' ')}`);
};
const never = () => new Promise<void>(() => undefined);

describe('writeLocally', () => {
  it('finishes offline, when the server never answers', async () => {
    await writeLocally('users/a', never, unexpected);
  });

  it('rejects when the write cannot start', async () => {
    const report = jest.fn();
    const bad = new Error('unsupported value');
    await expect(writeLocally('users/a', () => Promise.reject(bad), report)).rejects.toBe(bad);
    await expect(
      writeLocally('users/a', () => { throw bad; }, report),
    ).rejects.toBe(bad);
    expect(report).not.toHaveBeenCalled();
  });

  it("reports the server's later refusal instead of failing the save", async () => {
    const report = jest.fn();
    let refuse = (_: Error) => {};
    await writeLocally('users/a', () => new Promise((_, reject) => { refuse = reject; }), report);
    const denied = new Error('permission-denied');
    refuse(denied);
    await Promise.resolve().then(() => undefined);
    expect(report).toHaveBeenCalledWith('The server refused the write to users/a', denied);
  });
});

it('merges, keeping fields it is not given, and removes the ones it is told to', async () => {
  const store = memoryStore({ 'users/a': { name: 'A', from_a_newer_app: 1, old: true } });
  const seen: unknown[] = [];
  const stop = store.watch('users/a', (stored) => seen.push(stored), unexpected);
  await store.merge('users/a', { name: 'B', old: removed });
  stop();
  await store.merge('users/a', { name: 'C' });
  expect(seen).toEqual([{ name: 'A', from_a_newer_app: 1, old: true }, { name: 'B', from_a_newer_app: 1 }]);
});

it('tells watchers when a document is deleted', async () => {
  const store = memoryStore({ 'users/a/meal_logs/m': { a: 1 } });
  const seen: number[] = [];
  store.watchAll({ collection: 'users/a/meal_logs' }, (documents) => seen.push(documents.length), unexpected);
  await store.delete('users/a/meal_logs/m');
  await store.delete('users/a/meal_logs/m');
  expect(seen).toEqual([1, 0]);
});

it('reports a document it cannot read, and carries on', async () => {
  const path = 'users/a/meal_logs/m';
  const meal = { mealId: 'm', authorId: 'a', dayKey: '2026-12-26', date: new Date(0), items: [] };
  const store = memoryStore({ [path]: { meal_id: 'm' } });
  const report = jest.fn();
  const seen: unknown[] = [];
  watchModel(store, path, mealLog, (value) => seen.push(value), unexpected, report);
  await store.merge(path, mealLog.encode(meal));
  expect(seen).toEqual([undefined, meal]);
  expect(report).toHaveBeenCalledTimes(1);
});
