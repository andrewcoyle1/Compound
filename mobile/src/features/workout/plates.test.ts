import { weightStep } from '@maths';

import { newGym } from '@/features/gyms/gym';
import { settingPlate } from '@/features/gyms/loading';
import { type WorkoutSet, equipmentKind } from '@/models/training';
import { sampleWorkout } from '@/sample/workout';

import { reduce } from './model';
import { type PlateSetup, platePlan, plateSetup } from './plates';
import { loadingSum, notLoadableText, platesText, stackText } from './text';

const now = new Date(2026, 11, 26);
const gym = newGym({ uid: 'u', name: 'City Gym', now, unit: 'kilograms', stackName: 'Kilogram stack', newId: () => 'new' });
const { tracker, surroundings: placeless, at } = sampleWorkout(now);
const surroundings = { ...placeless, gym };

const [row] = tracker.session.exercises;
const loadedOn = (kind: (typeof equipmentKind.values)[number], ...ids: string[]) => ({
  ...row!, weightUnit: 'kilograms' as const, chosenVariationId: 'v', equipmentVariations: [{ id: 'v', resistanceEquipment: ids.map((id) => ({ kind, id })), supportEquipment: [] }],
});
const squat = loadedOn('loadableBar', 'barbell');
const set = (weightKg?: number, machineBaseKg?: number): WorkoutSet => ({ ...row!.sets[0]!, weightKg, machineBaseKg });
const setup = (weightKg?: number): PlateSetup => plateSetup(squat, set(weightKg), surroundings)!;

describe('a weight on a bar', () => {
  test('is one side of plates, and the sum that makes it', () => {
    const { loading, load, nearest, bar } = platePlan(setup(80), gym);
    expect(loading).toEqual({ perSide: [25, 5], base: 20, sleeves: 2 });
    expect([load, nearest, bar?.baseWeight]).toEqual([80, [], 20]);
    expect(platesText(loading!)).toBe('1 × 25 · 1 × 5');
    expect(loadingSum(loading!, 'kilograms').replaceAll('\u00A0', ' ')).toBe('30 kg on each side + 20 kg bar = 80 kg');
  });

  test('is the bare bar with no weight entered', () => {
    const { loading, load } = platePlan(setup(), gym);
    expect(load).toBeUndefined();
    expect(loadingSum(loading!, 'kilograms').replaceAll('\u00A0', ' ')).toBe('Empty bar = 20 kg');
  });

  test('has the nearest either side when the plates cannot make it', () => {
    const { loading, nearest } = platePlan(setup(81), gym);
    expect(loading).toBeUndefined();
    expect(nearest).toEqual([80, 82.5]);
    expect(notLoadableText(nearest, 'kilograms')).toBe('Not loadable: 80 or 82.5 kg');
    expect(notLoadableText([], 'kilograms')).toBe('Not loadable with these plates');
  });

  test('follows the plates as they are switched', () => {
    const plan = platePlan(setup(80), settingPlate(gym, 25, 'kilograms', false));
    expect(plan.loading?.perSide).toEqual([20, 10]);
  });
});

test('a bar in a landmine is loaded on one end, as on the keypad', () => {
  const exercise = loadedOn('loadableBar', 'barbell');
  const refs = [...exercise.equipmentVariations[0]!.resistanceEquipment, { kind: 'accessoryEquipment' as const, id: 'landmine' }];
  const landmine = { ...exercise, equipmentVariations: [{ id: 'v', resistanceEquipment: refs, supportEquipment: [] }] };
  expect(platePlan(plateSetup(landmine, set(45), surroundings)!, gym).loading).toEqual({ perSide: [25], base: 20, sleeves: 1 });
});

test('there is nothing to calculate without a gym or plates', () => {
  expect(plateSetup(squat, set(80), placeless)).toBeUndefined();
  expect(plateSetup(loadedOn('cableMachine', gym.cableMachines[0]!.typeId), set(80), surroundings)).toBeUndefined();
});

test('a stack with add-ons says where the pin goes', () => {
  const step = weightStep({ type: 'list', weights: [] }, { stack: { pins: [7, 14, 21], addOns: [2, 2] } });
  expect([14, 16, 15, undefined].map((total) => stackText(step, total, 'kilograms'))).toEqual(['Pin 14 kg', 'Pin 14 + 2 kg', undefined, undefined]);
});

describe('in the workout', () => {
  const session = { ...tracker.session, exercises: [squat, ...tracker.session.exercises.slice(1)] };
  const working = squat.sets.find(({ isWarmup }) => !isWarmup)!;
  const typing = reduce({ ...tracker, session }, { type: 'openKeypad', setId: working.id, field: 'weight' }, surroundings, at);
  const weightOf = (from: typeof tracker) => from.session.exercises[0]!.sets.find(({ id }) => id === working.id)?.weightKg;

  test('the nearest weight is used in place of what was typed', () => {
    const next = reduce(typing, { type: 'weight', value: 82.5 }, surroundings, at);
    expect(weightOf(next)).toBe(82.5);
    expect(next.keypad?.text).toBe('82.5');
  });

  test('sets left go onto weights the changed gym makes', () => {
    const only20s = [25, 15, 10, 5, 2.5, 1.25, 0.5, 1, 2].reduce((changed, plate) => settingPlate(changed, plate, 'kilograms', false), gym);
    const refit = reduce({ ...tracker, session }, { type: 'refit', exerciseId: squat.id }, { ...surroundings, gym: only20s }, at);
    expect(weightOf(refit)).toBe(60);
    const heavier = { ...session, exercises: [{ ...squat, sets: squat.sets.map((one) => ({ ...one, weightKg: 85 })) }] };
    expect(weightOf(reduce({ ...tracker, session: heavier }, { type: 'refit', exerciseId: squat.id }, { ...surroundings, gym: only20s }, at))).toBe(100);
  });

  test('an exercise saved without variations takes the library\'s with the one chosen', () => {
    const own = placeless.library.get(row!.templateId)!;
    const [first] = own.equipmentVariations;
    const old = { ...tracker.session, exercises: [{ ...row!, equipmentVariations: [], chosenVariationId: undefined }] };
    const next = reduce({ ...tracker, session: old }, { type: 'chooseVariation', exerciseId: row!.id, variationId: first!.id }, surroundings, at);
    expect(next.session.exercises[0]).toMatchObject({ chosenVariationId: first!.id, equipmentVariations: own.equipmentVariations });
  });
});
