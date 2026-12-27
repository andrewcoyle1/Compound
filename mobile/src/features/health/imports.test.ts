import { removed } from '@/data/store';
import { healthKitMealId } from '@/models/nutrition';
import type { BodyMeasurement, Steps } from '@/models/user';

import { bodyChanges, foodChanges, healthUuid, stepChanges } from './imports';

const uid = 'me';
const now = new Date(2026, 11, 27, 12);
const from = new Date(2026, 11, 1);
const at = (day: number, hour = 0) => new Date(2026, 11, day, hour);
const uuid = (n: number) => `0000000A-0000-4000-8000-00000000000${n}`;

describe('steps', () => {
  const entry = (day: number, number: number, more: Partial<Steps> = {}): Steps => ({ id: `s${day}`, authorId: uid, number, date: at(day), source: 'healthkit', dateCreated: at(day), dateModified: at(day), ...more });
  const changes = (totals: [string, number][], entries: Steps[] = []) => stepChanges(new Map(totals), entries, { uid, now, from });

  it('makes one entry a day, named by the day', () => {
    const [change, ...others] = changes([['2026-12-26', 8000]]);
    expect(others).toEqual([]);
    expect(change).toMatchObject({ path: `users/me/steps/healthkit-steps-${at(26).getTime() / 1000}`, stored: { number: 8000, source: 'healthkit' } });
  });
  it('corrects a day that has grown, and leaves one that hasn’t', () => {
    expect(changes([['2026-12-26', 8000]], [entry(26, 5000)])).toEqual([{ path: 'users/me/steps/s26', stored: { number: 8000, date_modified: now }, isUpdate: true }]);
    expect(changes([['2026-12-26', 8000]], [entry(26, 8000)])).toEqual([]);
  });
  it('takes a day that has emptied to zero, but nothing when nothing was read', () => {
    expect(changes([['2026-12-26', 8000]], [entry(26, 8000), entry(25, 100)])).toMatchObject([{ path: 'users/me/steps/s25', stored: { number: 0 } }]);
    expect(changes([], [entry(25, 100)])).toEqual([]);
  });
  it('leaves days deleted here, and days with as many entered by hand', () => {
    expect(changes([['2026-12-26', 8000]], [entry(26, 5000, { deletedAt: now })])).toEqual([]);
    expect(changes([['2026-12-26', 8000]], [entry(26, 9000, { source: 'manual' })])).toEqual([]);
  });
});

describe('body', () => {
  const entry = (more: Partial<BodyMeasurement> = {}): BodyMeasurement => ({ id: 'b', authorId: uid, date: at(26, 7), source: 'healthkit', dateCreated: at(26, 7), weightKg: 80, healthKitUuid: uuid(1), ...more });
  const weights = [{ uuid: uuid(1), value: 80, date: at(26, 7) }, { uuid: uuid(2), value: 81, date: at(26, 20) }];
  const bodyFat = [{ uuid: uuid(3), value: 21, date: at(26, 7) }, { uuid: uuid(4), value: 20, date: at(26, 20) }];

  it('keeps the day’s lowest weigh-in and latest body fat', () => {
    expect(bodyChanges({ weights, bodyFat }, [], uid)).toMatchObject([
      { path: `users/me/body_measurements/healthkit-me-${at(26).getTime() / 1000}`, stored: { weight_kg: 80, body_fat_percentage: 20, healthkit_uuid: uuid(1) } },
    ]);
  });
  it('writes only what differs', () => {
    expect(bodyChanges({ weights, bodyFat }, [entry({ bodyFatPercentage: 20 })], uid)).toEqual([]);
    expect(bodyChanges({ weights, bodyFat }, [entry()], uid)).toEqual([{ path: 'users/me/body_measurements/b', stored: { body_fat_percentage: 20 }, isUpdate: true }]);
  });
  it('doesn’t bring back a weight taken out here', () => expect(bodyChanges({ weights, bodyFat: [] }, [entry({ weightKg: undefined })], uid)).toEqual([]));
  it('takes out a weigh-in deleted in Health, and only that', () => {
    const [change] = bodyChanges({ weights: [{ uuid: uuid(5), value: 79, date: at(27) }], bodyFat: [] }, [entry({ waistCircumference: 80 }), entry({ id: 'c', date: at(27), dateCreated: at(27), weightKg: 79, healthKitUuid: uuid(5) })], uid);
    expect(change).toEqual({ path: 'users/me/body_measurements/b', stored: { weight_kg: removed, body_fat_percentage: removed, healthkit_uuid: removed }, isUpdate: true });
    expect(bodyChanges({ weights: [], bodyFat: [] }, [entry()], uid)).toEqual([]);
  });
  it('leaves a day logged here as low', () => expect(bodyChanges({ weights, bodyFat: [] }, [entry({ source: 'manual', weightKg: 79.5 })], uid)).toEqual([]));
  it('stores only a real id', () => expect([healthUuid(uuid(1).toLowerCase()), healthUuid('null'), healthUuid(undefined)]).toEqual([uuid(1), undefined, undefined]));
});

describe('food', () => {
  const totals = new Map([['2026-12-26', { calories: 2000, protein: 120 }]]);
  const [saved] = foodChanges(totals, [], { uid, from });
  const meal = (day: number, calories: number) => {
    const id = healthKitMealId(`2026-12-${day}`);
    return { mealId: id, authorId: uid, dayKey: `2026-12-${day}`, date: at(day), items: [{ itemId: id, sourceType: 'quick_add' as const, sourceId: id, displayName: 'Apple Health', amount: 1, unit: 'serving', nutrients: { calories, protein: 120 } }] };
  };
  it('is one quick add a day', () => expect(saved).toMatchObject({ path: 'users/me/meal_logs/healthkit-nutrition-2026-12-26', stored: { day_key: '2026-12-26', items: [{ displayName: 'Apple Health', nutrients: { calories: 2000, protein: 120 } }] } }));
  it('follows the day', () => {
    expect(foodChanges(totals, [meal(26, 2000)], { uid, from })).toEqual([]);
    expect(foodChanges(totals, [meal(26, 1500)], { uid, from })).toHaveLength(1);
    expect(foodChanges(totals, [meal(26, 2000), meal(25, 100)], { uid, from })).toEqual([{ path: 'users/me/meal_logs/healthkit-nutrition-2026-12-25' }]);
    expect(foodChanges(new Map(), [meal(25, 100)], { uid, from })).toEqual([]);
  });
});
