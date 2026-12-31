import type { Stored } from '@/models/codec';
import { type User, steps } from '@/models/user';

import { documentSource, liveData, querySource } from './live';
import { memoryStore } from './memoryStore';
import { sources } from './sources';
import { type DocumentStore, emptyListIfMissing } from './store';

const entry = (id: string, number: number, author = 'me'): Stored => {
  const date = new Date(2026, 11, number);
  return steps.encode({ id, authorId: author, number, date, source: 'manual', dateCreated: date, dateModified: date });
};
const query = { collection: 'users/me/steps', where: [['author_id', '==', 'me']] as const };

it('follows a query: filters, orders, limits, and hears only its own collection', async () => {
  const store = memoryStore({
    'users/me/steps/a': entry('a', 1),
    'users/me/steps/b': entry('b', 3),
    'users/me/steps/c': entry('c', 2, 'someone'),
    'users/you/steps/d': entry('d', 4),
  });
  const seen: string[][] = [];
  const watch = (change: object) => store.watchAll({ ...query, ...change }, (documents) => seen.push(documents.map(({ path }) => path.slice(-1))), (error) => expect(error).toBeUndefined());
  const stop = watch({ newestFirstBy: 'date' });
  watch({ collection: 'steps', isGroup: true, newestFirstBy: 'date', limit: 2 });
  expect(seen).toEqual([['b', 'a'], ['d', 'b']]);

  stop();
  await store.merge('users/me/meal_logs/x', {});
  expect(seen).toHaveLength(2);
  await store.merge('users/me/steps/e', entry('e', 5));
  expect(seen.slice(2)).toEqual([['e', 'd']]);
});

it('makes an empty list only where there is none', async () => {
  const store = memoryStore({ 'a/1': { list: ['kept'] } });
  await store.merge('a/1', { list: emptyListIfMissing, other: emptyListIfMissing });
  expect(store.documents.get('a/1')).toEqual({ list: ['kept'], other: [] });
});

it('leaves out a document it can’t read, and says so', () => {
  const report = jest.fn();
  const live = liveData(memoryStore({ 'users/me/steps/a': entry('a', 1), 'users/me/steps/b': { author_id: 'me' } }), report);
  const source = querySource(query, steps);
  live.subscribe(source, () => undefined);
  expect(live.read(source)).toMatchObject({ status: 'ready', value: [{ id: 'a' }] });
  expect(report).toHaveBeenCalledTimes(1);
});

it('reads a source once for every screen that shows it, and again only when it failed', () => {
  const listeners: { show: (stored: Stored | undefined) => void; refuse: (error: unknown) => void; stop: jest.Mock }[] = [];
  const store = {
    watch: (_path, show, refuse) => {
      const stop = jest.fn();
      listeners.push({ show, refuse, stop });
      return stop;
    },
  } as Partial<DocumentStore> as DocumentStore;
  const live = liveData(store, jest.fn());
  const source = () => documentSource('users/me/steps/a', steps);
  const heard = jest.fn();
  live.subscribe(source(), heard);
  live.subscribe(source(), () => undefined);
  expect(listeners).toHaveLength(1);
  expect(live.read(source())).toEqual({ status: 'loading' });

  live.retry();
  expect(listeners).toHaveLength(1);

  listeners[0]!.refuse(new Error('refused'));
  expect(live.read(source())).toEqual({ status: 'failed' });
  live.retry();
  expect(live.read(source())).toEqual({ status: 'loading' });
  expect(listeners).toHaveLength(2);
  listeners[1]!.show(undefined);
  expect(live.read(source())).toEqual({ status: 'ready', value: undefined });
  expect(heard).toHaveBeenCalledTimes(3);

  live.stop();
  expect(listeners[1]!.stop).toHaveBeenCalled();
});

it('shows what the people followed have trained, though the server refuses one of them', async () => {
  const profile = { userId: 'me', followingIds: ['open', 'closed', 'blocked'], blockedUserIds: ['blocked'] } as unknown as User;
  const asked: string[] = [];
  const store = {
    watchAll: ({ collection }, show, refuse) => {
      asked.push(collection);
      if (collection === 'users/closed/workout_sessions') refuse(new Error('refused'));
      else show([]);
      return () => undefined;
    },
  } as Partial<DocumentStore> as DocumentStore;
  const live = liveData(store, jest.fn());
  live.subscribe(sources.followingSessions(profile), () => undefined);
  expect(live.read(sources.followingSessions(profile))).toEqual({ status: 'ready', value: [] });
  expect(asked).toEqual(['users/open/workout_sessions', 'users/closed/workout_sessions']);
});
