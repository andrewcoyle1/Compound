import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  type Plate, type WeightStep, assistedWeightStep, fallbackWeightStep, loadPlates, nearestLoadable, nearestWeight, nextBand, nextWeight, pinBreakdown,
  plateCounts, plateLoading, previousWeight, smallestStep, weightBetween, weightFromKg, weightRounding, weightStep, weightToKg,
} from '../src/index.ts';
import { assertClose } from './fixture.ts';

const plates = (...weights: number[]): Plate[] => weights.map((weight) => ({ weight }));
const KG_PLATES = plates(1.25, 2.5, 5, 10, 20);
const loaded = (base: number, step = 2.5, sleeves = 2): WeightStep =>
  weightStep({ type: 'increment', step, min: base }, { baseWeight: base, plates: KG_PLATES, sleeves });
const list = (...weights: number[]): WeightStep => weightStep({ type: 'list', weights });
const barbell = loaded(20);
const sled = loaded(40);
const cable = weightStep({ type: 'increment', step: 5, min: 5, max: 50 });
const dumbbells = list(10, 12.5, 15, 20);
const vest = weightStep({ type: 'increment', step: 1.25, min: 0 }, { constrainsWeight: false });
const bands = weightStep({ type: 'bands' }, { constrainsWeight: false, bands: ['Light', 'Heavy'] });
const fallback = fallbackWeightStep('kilograms');

test('plate calculator: greedy, then any combination, then the totals either side', () => {
  const all = plates(1.25, 2.5, 5, 10, 15, 20, 25);
  const load = (total: number, extra: Partial<Parameters<typeof loadPlates>[0]> = {}) => {
    const result = loadPlates({ total, bar: 20, plates: all, ...extra });
    return result.loadable ? result.perSide : [result.below, result.above];
  };
  const isLoadable = (total: number, extra = {}) => loadPlates({ total, bar: 20, plates: all, ...extra }).loadable;
  assert.deepEqual([load(100), load(142.5), load(20)], [[25, 15], [25, 25, 10, 1.25], []]);
  assert.deepEqual([load(10), load(101)], [[null, 20], [100, 102.5]]);
  assert.deepEqual([isLoadable(10), isLoadable(101)], [false, false]);
  assert.deepEqual(load(80, { plates: plates(15, 20) }), [15, 15], 'a greedy miss is still loadable');
  assert.deepEqual(load(81, { plates: plates(15, 20) }), [80, 90]);
  assert.deepEqual(load(60, { plates: [{ weight: 0 }, { weight: 5, perSleeve: 0 }] }), [null, null]);
  assert.deepEqual(load(100, { plates: [{ weight: 20, perSleeve: 1 }] }), [60, null]);
  assert.deepEqual(load(100, { plates: [{ weight: 5 }, { weight: 15 }, { weight: 20, perSleeve: 1 }] }), [20, 15, 5]);
  assert.deepEqual(load(21, { plates: plates(5) }), [20, 30]);
  assert.deepEqual(load(51, { plates: [{ weight: 10, perSleeve: 1 }, { weight: 0.0004, perSleeve: 1 }] }), [40, null], 'a plate under a gram');
  assert.deepEqual(load(58, { bar: 18, sleeves: 1 }), [25, 15]);
  assert.deepEqual(load(20.5, { bar: 18, plates: KG_PLATES, sleeves: 0 }), [2.5]);
  const nearest = (total: number, extra = {}) => nearestLoadable({ total, bar: 20, plates: all, ...extra });
  assert.deepEqual([100, 101, 102, 101.25, 15].map((total) => nearest(total)), [100, 100, 102.5, 100, 20]);
  assert.deepEqual([nearest(60, { plates: [] }), nearest(100, { plates: [{ weight: 20, perSleeve: 1 }] })], [60, 60]);
});

test('a loading says what goes on each side', () => {
  assert.deepEqual(plateLoading(loaded(20), 70), { perSide: [20, 5], base: 20, sleeves: 2 });
  assert.deepEqual(plateLoading(loaded(18, 1.25, 1), 43), { perSide: [20, 5], base: 18, sleeves: 1 });
  assert.deepEqual(plateLoading(barbell, null), { perSide: [], base: 20, sleeves: 2 });
  assert.deepEqual([plateLoading(barbell, 21), plateLoading(cable, 50)], [null, null]);
  assert.deepEqual(plateCounts({ perSide: [25, 10, 10, 2.5] }), [{ weight: 25, count: 1 }, { weight: 10, count: 2 }, { weight: 2.5, count: 1 }]);
});

test('a stack uses as few add-ons as it can, the first listed among equals', () => {
  const stack = { pins: [7, 14, 21, 28], addOns: [2, 2] };
  assert.deepEqual([14, 16, 18, 15].map((total) => pinBreakdown(stack, total)), [
    { pin: 14, addOns: [] }, { pin: 14, addOns: [2] }, { pin: 14, addOns: [2, 2] }, null,
  ]);
  assert.deepEqual(pinBreakdown({ pins: [10], addOns: [1, 2, 3] }, 13), { pin: 10, addOns: [3] });
});

test('a weight steps up and down on its equipment', () => {
  const steps: [WeightStep, number | null, number | null, number | null][] = [
    [barbell, 60, 62.5, 57.5], [barbell, null, 20, 20], [barbell, 21, 22.5, 20], [sled, 40, 42.5, 40],
    [cable, 20, 25, 15], [cable, 50, 50, 45], [cable, 5, 10, 5], [cable, 22, 25, 20],
    [dumbbells, 15, 20, 12.5], [dumbbells, 20, 20, 15], [dumbbells, 10, 12.5, 10], [dumbbells, 11, 12.5, 10], [dumbbells, null, 10, 10],
    [vest, 0, 1.25, 0], [vest, null, 0, 0], [fallback, 20, 22.5, 17.5], [list(), null, null, null], [list(), 5, null, null], [bands, 10, null, null],
  ];
  for (const [step, from, up, down] of steps) assert.deepEqual([nextWeight(step, from), previousWeight(step, from)], [up, down], `${JSON.stringify(step.kind)} from ${from}`);
  assert.equal(nextWeight(fallbackWeightStep('pounds'), 100), 105);
  assert.equal(nextWeight(weightStep({ type: 'increment', step: 4.536, min: 4.536, max: 45.359 }), 4.536), 9.072);
});

test('assistance is mirrored below zero', () => {
  const machine = assistedWeightStep(cable, true);
  assert.deepEqual([-30, -5, 0].map((from) => nextWeight(machine, from)), [-25, 0, 0]);
  assert.deepEqual([-30, -50, null].map((from) => previousWeight(machine, from)), [-35, -50, -5]);
  assert.deepEqual(assistedWeightStep(fallback, false).kind, { type: 'increment', step: 2.5, min: -500, max: undefined });
  assert.equal(assistedWeightStep(fallback, false).constrainsWeight, false);
  assert.deepEqual(assistedWeightStep(dumbbells, true).kind, { type: 'list', weights: [-20, -15, -12.5, -10, 0] });
  assert.deepEqual(assistedWeightStep(dumbbells, false).kind, { type: 'list', weights: [-20, -15, -12.5, -10, 0, 10, 12.5, 15, 20] });
  assert.equal(assistedWeightStep(bands, true), bands);
});

test('the nearest weight, the lighter on a tie, and the smallest step', () => {
  assert.deepEqual([17.5, 100].map((value) => nearestWeight(dumbbells, value)), [15, 20]);
  assert.deepEqual([1, 48, 80].map((value) => nearestWeight(cable, value)), [5, 50, 50]);
  assert.deepEqual([nearestWeight(barbell, 61), nearestWeight(bands, 7), nearestWeight(list(), 7)], [60, 7, 7]);
  assert.deepEqual([cable, dumbbells, barbell, bands, list(10), list(10, 10, 15, 25)].map(smallestStep), [5, 2.5, 2.5, null, null, 5]);
});

test('bands cycle, lightest first', () => {
  assert.deepEqual([null, 0, 1].map((index) => nextBand(bands, index, 'forward')), [0, 1, 0]);
  assert.deepEqual([null, 0, 1].map((index) => nextBand(bands, index, 'back')), [1, 1, 0]);
  assert.equal(nextBand(barbell, 0, 'forward'), null);
});

test("progression rounds to the equipment, else to the user's unit", () => {
  const onCable = weightRounding({ step: cable, preferredUnit: 'kilograms' });
  assert.deepEqual([onCable.round(23), onCable.minimumIncrementKg], [25, 5]);
  const poundStack = weightRounding({ step: weightStep({ type: 'increment', step: 5, min: 5, max: 500 }), unit: 'pounds', preferredUnit: 'kilograms' });
  assertClose(poundStack.round(45), weightToKg(100, 'pounds'));
  assertClose(poundStack.minimumIncrementKg, 2.268, 0.001);
  const kilograms = weightRounding({ step: fallback, preferredUnit: 'kilograms' });
  assert.deepEqual([kilograms.round(23.3), kilograms.minimumIncrementKg], [23.5, 2.5]);
  const pounds = weightRounding({ step: fallback, preferredUnit: 'pounds' });
  assertClose(pounds.round(weightToKg(100.4, 'pounds')), weightToKg(100, 'pounds'));
  assertClose(pounds.minimumIncrementKg, 2.268, 0.001);
  assert.equal(weightRounding({ step: fallback }).round(23.3), 23.3);
  const single = weightRounding({ step: list(16) });
  assert.deepEqual([single.round(20), single.minimumIncrementKg], [16, 2.5]);
  const assisted = weightRounding({ step: assistedWeightStep(cable, true) });
  assert.deepEqual([-27, -80, 10].map(assisted.round), [-25, -50, 0]);
});

test('units convert through kilograms', () => {
  assertClose(weightFromKg(100, 'pounds'), 220.462);
  assertClose(weightBetween(100, 'kilograms', 'pounds'), 220.462);
  assertClose(weightBetween(220.462, 'pounds', 'kilograms'), 100);
  assert.equal(weightBetween(10, 'pounds', 'pounds'), 10);
});
