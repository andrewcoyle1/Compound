import { memoryStore } from '@/data/memoryStore';
import type { Site } from '@/features/progress/body';
import { type BodyMeasurement, bodyMeasurement } from '@/models/user';

import { type Write, latestOf, measurementWrite, metricOf, onDay, openingFigure, readingRemoved, siteSpan, units, weighInWrites, weightSpan, wheelsAt, wholes } from './logBody';

const uid = 'me';
const now = new Date(2026, 11, 26, 18, 5);
const entry = (id: string, date: Date, fields: Partial<BodyMeasurement> = {}): BodyMeasurement => ({ id, authorId: uid, date, source: 'manual', dateCreated: date, ...fields });
const log = (entries: BodyMeasurement[] = [], date = now) => ({ id: 'NEW', uid, date, now, entries });

const stored = async (writes: Write[], initial: Record<string, Record<string, unknown>> = {}) => {
  const store = memoryStore(initial);
  for (const { path, stored: fields } of writes) await store.merge(path, fields);
  return store.documents;
};

it('shows a figure to the nearest tenth, carrying into the whole', () => {
  expect(wheelsAt(82.43, weightSpan, units.kilograms)).toEqual({ whole: 82, tenths: 4 });
  expect(wheelsAt(9.96 + 30, weightSpan, units.kilograms)).toEqual({ whole: 40, tenths: 0 });
  expect(wheelsAt(82.4, weightSpan, units.pounds)).toEqual({ whole: 181, tenths: 7 });
  expect(metricOf({ whole: 82, tenths: 4 }, units.kilograms)).toBe(82.4);
});

it('keeps a figure on the wheels', () => {
  expect(wheelsAt(12, weightSpan, units.kilograms)).toEqual({ whole: 30, tenths: 0 });
  expect(wheelsAt(500, weightSpan, units.kilograms)).toEqual({ whole: 300, tenths: 9 });
  expect(wholes(weightSpan, units.pounds)[0]).toBe(66);
  expect(wholes(weightSpan, units.pounds).at(-1)).toBe(661);
  expect(wholes(siteSpan.neckCircumference, units.inches)[0]).toBe(4);
});

it('opens on the latest figure, to the tenth that is shown, or on a whole number', () => {
  const entries = [entry('a', new Date(2026, 11, 1), { weightKg: 83 }), entry('b', new Date(2026, 11, 2), { weightKg: 82.43 }), entry('c', now, { waistCircumference: 81 })];
  expect(openingFigure(latestOf(entries, 'weightKg'), weightSpan, units.kilograms)).toBe(82.4);
  expect(openingFigure(undefined, weightSpan, units.kilograms)).toBe(70);
  expect(wheelsAt(openingFigure(undefined, weightSpan, units.pounds), weightSpan, units.pounds)).toEqual({ whole: 154, tenths: 0 });
});

it('opens every site inside its wheels in both units', () => {
  for (const span of Object.values(siteSpan)) {
    for (const unit of [units.centimeters, units.inches]) {
      const { whole, tenths } = wheelsAt(openingFigure(undefined, span, unit), span, unit);
      expect(wholes(span, unit)).toContain(whole);
      expect(tenths).toBe(0);
    }
  }
});

it('takes the day picked and keeps the time of day', () => {
  expect(onDay(new Date(2026, 11, 20), now)).toEqual(new Date(2026, 11, 20, 18, 5));
});

it('saves a weigh-in every client can read, then the profile’s weight and unit', async () => {
  const documents = await stored(weighInWrites(log(), 82.4, 'pounds'), { [`users/${uid}`]: { user_id: uid, username: 'me' } });
  expect(bodyMeasurement.decode(documents.get(`users/${uid}/body_measurements/NEW`))).toEqual(entry('NEW', now, { weightKg: 82.4 }));
  expect(documents.get(`users/${uid}`)).toEqual({
    user_id: uid, username: 'me', submitted_weight_kilograms: 82.4, submitted_weight_unit_preference: 'pounds',
  });
});

it('leaves the profile’s weight alone when a later weigh-in is logged already', () => {
  const later = entry('a', new Date(2026, 11, 25), { weightKg: 82 });
  const [, profile] = weighInWrites(log([later], new Date(2026, 11, 20)), 85, 'kilograms');
  expect(profile!.stored).toEqual({ submitted_weight_unit_preference: 'kilograms' });
});

describe('a measurement', () => {
  const waist: Site = 'waistCircumference';

  it('goes on the day’s entry and changes nothing else there', async () => {
    const path = `users/${uid}/body_measurements/a`;
    const morning = entry('a', new Date(2026, 11, 26, 7), { weightKg: 82, waistCircumference: 84 });
    const documents = await stored([measurementWrite(log([entry('b', new Date(2026, 11, 25)), morning]), waist, 83.5)], {
      [path]: { ...bodyMeasurement.encode(morning), from_later: 1 },
    });
    expect(documents.get(path)).toEqual({ ...bodyMeasurement.encode({ ...morning, waistCircumference: 83.5 }), from_later: 1 });
  });

  it('makes an entry on a day without one, or whose entry was deleted', () => {
    const deleted = entry('a', new Date(2026, 11, 26, 7), { deletedAt: now });
    const { path, stored: fields } = measurementWrite(log([deleted]), waist, 83.5);
    expect(path).toBe(`users/${uid}/body_measurements/NEW`);
    expect(bodyMeasurement.decode(fields)).toEqual(entry('NEW', now, { waistCircumference: 83.5 }));
  });
});

it('deletes one reading and leaves the day’s others', async () => {
  const path = `users/${uid}/body_measurements/a`;
  const store = memoryStore({ [path]: bodyMeasurement.encode(entry('a', now, { weightKg: 82, waistCircumference: 81 })) });
  for (const id of ['a', 'gone']) {
    const write = readingRemoved(uid, id, 'weightKg');
    await store.update(write.path, write.stored);
  }
  // One deleted on another device isn't brought back as an entry no client can read.
  expect([...store.documents.keys()]).toEqual([path]);
  expect(bodyMeasurement.decode(store.documents.get(path))).toEqual(entry('a', now, { waistCircumference: 81 }));
});
