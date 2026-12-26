import { paths } from '@/data/sources';
import { memoryStore } from '@/data/memoryStore';
import { type GymProfile, gymProfile } from '@/models/gym';

import { newGym } from './gym';
import { gymEdits } from './gymEdits';

const now = new Date(2026, 11, 26);
const path = `${paths.gyms('u')}/gym`;
const gym: GymProfile = newGym({ uid: 'u', name: 'Garage', now: new Date(2026, 0, 1), unit: 'pounds', stackName: '', newId: () => 'gym' });
const renamed = (name: string) => (current: GymProfile) => ({ ...current, name });
const stored = (store: ReturnType<typeof memoryStore>) => gymProfile.decode(store.documents.get(path));

function setUp(store = memoryStore()) {
  const onError = jest.fn();
  return { store, onError, edits: gymEdits({ store, untitled: () => 'Untitled', now: () => now, onError }) };
}

beforeEach(() => jest.useFakeTimers());
afterEach(() => jest.useRealTimers());

test('a new gym is not saved until it is changed', async () => {
  const { store, edits } = setUp();
  edits.begin(gym);
  await edits.flush();
  expect(edits.read('gym')).toBe(gym);
  expect(store.documents.size).toBe(0);
  edits.edit('gym', undefined, renamed('Home'));
  await jest.advanceTimersByTimeAsync(1000);
  expect(stored(store)).toMatchObject({ name: 'Home', authorId: 'u', dateModified: now });
});

test('a change shows at once, and a run of them is saved once', async () => {
  const { store, edits } = setUp();
  const merge = jest.spyOn(store, 'merge');
  edits.edit('gym', gym, renamed('H'));
  await jest.advanceTimersByTimeAsync(900);
  edits.edit('gym', gym, renamed('Ho'));
  expect(edits.read('gym')?.name).toBe('Ho');
  await jest.advanceTimersByTimeAsync(900);
  expect(merge).not.toHaveBeenCalled();
  await jest.advanceTimersByTimeAsync(100);
  expect(merge).toHaveBeenCalledTimes(1);
  expect(stored(store).name).toBe('Ho');
});

test('leaving the app saves without waiting, and a blank name is untitled', async () => {
  const { store, edits } = setUp();
  edits.edit('gym', gym, renamed(' '));
  await edits.flush();
  expect(stored(store).name).toBe('Untitled');
});

test('what is stored is followed again once it is what was saved', async () => {
  const { store, edits } = setUp();
  edits.edit('gym', gym, renamed('Home'));
  edits.settle(gym);
  expect(edits.read('gym')?.name).toBe('Home');
  await edits.flush();
  edits.settle(gym);
  expect(edits.read('gym')?.name).toBe('Home');
  edits.settle(stored(store));
  expect(edits.read('gym')).toBeUndefined();
});

test('a deleted gym is not written back', async () => {
  const { store, edits } = setUp();
  edits.edit('gym', gym, renamed('Home'));
  edits.drop('gym');
  await jest.advanceTimersByTimeAsync(2000);
  expect(store.documents.size).toBe(0);
});

test('a save that fails is told, and tried again with the next change', async () => {
  const { store, edits, onError } = setUp();
  jest.spyOn(store, 'merge').mockRejectedValueOnce(new Error('full'));
  edits.edit('gym', gym, renamed('Home'));
  await edits.flush();
  expect(onError).toHaveBeenCalledTimes(1);
  edits.edit('gym', gym, (current) => ({ ...current, icon: 'house' }));
  await edits.flush();
  expect(stored(store)).toMatchObject({ name: 'Home', icon: 'house' });
});
