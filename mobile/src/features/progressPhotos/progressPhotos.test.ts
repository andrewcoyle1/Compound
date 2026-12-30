import type { Images } from '@/data/images';
import { memoryStore } from '@/data/memoryStore';
import type { BodyMeasurement, ProgressPhoto } from '@/models/user';
import { progressPhoto } from '@/models/user';

import { addPhoto, caption, comparison, deletePhoto, photoDays, picking, weightAt } from './progressPhotos';

const uid = 'user';
const photo = (id: string, date: Date, more: Partial<ProgressPhoto> = {}): ProgressPhoto => ({ id, authorId: uid, date, pose: 'front', storagePath: `users/user/progress_photos/${id}.jpg`, ...more });
const now = new Date(2026, 11, 27, 9);
const path = 'users/user/progress_photos/NEW';

const imagesWith = (over: Partial<Images> = {}) => {
  const calls: string[] = [];
  const images: Images = {
    upload: (uri, to) => (calls.push(`up ${uri} ${to}`), Promise.resolve('https://stored')),
    remove: (from) => (calls.push(`remove ${from}`), Promise.resolve()),
    ...over,
  };
  return { images, calls };
};

test('photos are under the day they were taken', () => {
  const [a, b, c] = [photo('a', now), photo('b', new Date(2026, 11, 27, 0, 1)), photo('c', new Date(2026, 11, 26, 23, 59))];
  expect(photoDays([a, b, c])).toEqual([{ day: '2026-12-27', photos: [a, b] }, { day: '2026-12-26', photos: [c] }]);
});

test('a third pick takes the place of the first', () => {
  expect(picking([], 'a')).toEqual(['a']);
  expect(picking(['a', 'b'], 'c')).toEqual(['b', 'c']);
  expect(picking(['a', 'b'], 'a')).toEqual(['b']);
});

test('two picked photos compare older first, whatever order they were picked in', () => {
  const [newer, older] = [photo('newer', now), photo('older', new Date(2026, 10, 1))];
  expect(comparison([newer, older], ['newer', 'older'])).toEqual([older, newer]);
  expect(comparison([newer, older], ['newer'])).toBeUndefined();
  // One was deleted on another device.
  expect(comparison([newer], ['newer', 'older'])).toBeUndefined();
});

test('a caption has the weight when there is one', () => {
  expect(caption(photo('a', now), 'kilograms')).toBe('Dec 27, 2026');
  expect(caption(photo('a', now, { weightKg: 82.4 }), 'kilograms')).toMatch(/^Dec 27, 2026 · 82\.4\skg$/);
});

test('the weight is the last one logged', () => {
  const entry = (day: number, weightKg?: number): BodyMeasurement => ({ source: 'manual', id: `${day}`, authorId: uid, date: new Date(2026, 11, day), dateCreated: now, weightKg });
  expect(weightAt([entry(1, 83), entry(20, 82), entry(26), entry(28, 81)], now)).toBe(82);
  expect(weightAt([entry(26)], now)).toBeUndefined();
});

describe('adding', () => {
  const taken = { uri: 'file:///new.jpg', id: 'NEW', uid, now, pose: 'side', weightKg: 82 } as const;

  test('uploads the picture where the rules allow it, then saves the photo', async () => {
    const store = memoryStore({});
    const { images, calls } = imagesWith();
    await addPhoto(store, images, taken);
    expect(calls).toEqual(['up file:///new.jpg users/user/progress_photos/NEW.jpg']);
    const [saved] = await store.readAll({ collection: 'users/user/progress_photos' });
    expect(progressPhoto.decode(saved!.data)).toEqual(photo('NEW', now, { pose: 'side', weightKg: 82, imageUrl: 'https://stored' }));
  });

  test('saves nothing when the upload fails', async () => {
    const store = memoryStore({});
    const { images } = imagesWith({ upload: () => Promise.reject(new Error('offline')) });
    await expect(addPhoto(store, images, taken)).rejects.toThrow('offline');
    expect(await store.readAll({ collection: 'users/user/progress_photos' })).toEqual([]);
  });

  test('takes the picture back when the photo cannot be saved', async () => {
    const store = { ...memoryStore({}), merge: () => Promise.reject(new Error('full')) };
    const { images, calls } = imagesWith();
    await expect(addPhoto(store, images, taken)).rejects.toThrow('full');
    expect(calls.at(-1)).toBe('remove users/user/progress_photos/NEW.jpg');
  });
});

test('deleting takes the photo even when its picture cannot be reached', async () => {
  const store = memoryStore({ [path]: progressPhoto.encode(photo('NEW', now)) });
  jest.spyOn(console, 'warn').mockImplementation(() => undefined);
  const { images } = imagesWith({ remove: () => Promise.reject(new Error('offline')) });
  await deletePhoto(store, images, photo('NEW', now));
  expect(await store.readAll({ collection: 'users/user/progress_photos' })).toEqual([]);
});
