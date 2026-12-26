import { gymProfile } from '@/models/gym';

import {
  type WeightEntry, type WeightStack, activeEquipment, activeWeights, addOnProblem, addStackProblem, addWeightProblem, addingMachine, addingPinWeight, addingStack,
  catalogueGym, collarShown, collarStored, deletingMachine, deletingStack, duplicatingMachine, gymLists, gymToSave, inOrder, isCustom, itemOf, itemsOf, newGym, newStack,
  nextFreeName, openingUnit, pinWeightProblem, plateCount, repairedStack, settingActive, stacksIn, updatingItem, visibleItems, weightLists, weightsOf, withWeights,
} from './gym';

const now = new Date(2026, 11, 26);
const counter = () => {
  let next = 0;
  return () => `new-${next++}`;
};
const gymIn = (unit: 'kilograms' | 'pounds') => newGym({ uid: 'u', name: 'Garage', now, unit, stackName: 'Kilogram stack', newId: counter() });
const gym = gymIn('kilograms');
const stack = (name: string, changes: Partial<WeightStack> = {}): WeightStack => ({
  id: `stack-${name}`, name, minWeight: 0, maxWeight: 100, increment: 5, unit: 'kilograms', isActive: true, addOns: [], weights: undefined, ...changes,
});
const machine = (ranges: WeightStack[], defaultRangeId?: string) => ({ ...gym.cableMachines[0]!, ranges, defaultRangeId });
const weight = (value: number, unit: WeightEntry['unit'] = 'kilograms', isActive = true): WeightEntry => ({ id: `${value} ${unit}`, value, unit, isActive });
const numbered = (name: string, number: number) => `${name} ${number}`;

describe('a new gym', () => {
  test('has the whole catalogue and reads back as it was written', () => {
    for (const list of gymLists) expect(itemsOf(gym, list).map(({ id }) => id)).toEqual(itemsOf(catalogueGym(), list).map(({ id }) => id));
    expect(gymProfile.decode(gymProfile.encode(gym))).toEqual(gym);
  });

  test('in kilograms has every stack machine on a kilogram stack', () => {
    for (const { ranges, defaultRangeId } of [...gym.cableMachines, ...gym.pinLoadedMachines]) {
      expect(ranges.filter(({ isActive }) => isActive).every(({ unit }) => unit === 'kilograms')).toBe(true);
      expect(ranges.find(({ id }) => id === defaultRangeId)?.unit).toBe('kilograms');
    }
  });

  test('in pounds uses the 45 lb barbell and leaves the stacks alone', () => {
    const pounds = gymIn('pounds');
    const barbell = itemOf(pounds, 'loadableBars', 'barbell')!;
    expect(barbell.baseWeights.find(({ id }) => id === barbell.chosenBaseWeightId)).toMatchObject({ baseWeight: 45, unit: 'pounds', isActive: true });
    expect(pounds.cableMachines).toEqual(catalogueGym().cableMachines);
  });

  test('a blank name is saved as untitled, and saving stamps the time', () => {
    const later = new Date(2026, 11, 27);
    expect(gymToSave({ ...gym, name: '  ' }, { now: later, untitled: 'Untitled' })).toMatchObject({ name: 'Untitled', dateModified: later, dateCreated: now });
    expect(gymToSave({ ...gym, name: ' Garage ' }, { now, untitled: 'Untitled' }).name).toBe('Garage');
  });
});

describe('the equipment list', () => {
  const [first, second] = gym.freeWeights;
  const two = { ...gym, freeWeights: [{ ...first!, id: 'k', name: 'kettlebells', isActive: false }, { ...second!, id: 'd', name: 'Dumbbells', isActive: true }] };
  const ids = (options?: Parameters<typeof visibleItems>[2]) => visibleItems(two, 'freeWeights', options).map(({ id }) => id);

  test('is in name order whatever the case', () => expect(ids()).toEqual(['d', 'k']));
  test('narrows to a search and to what is selected', () => {
    expect(ids({ query: 'KETTLE' })).toEqual(['k']);
    expect(ids({ query: '   ' })).toEqual(['d', 'k']);
    expect(ids({ selectedOnly: true })).toEqual(['d']);
    expect(ids({ query: 'kettle', selectedOnly: true })).toEqual([]);
  });
  test('narrows to the equipment an exercise needs', () => {
    const only = [{ kind: 'freeWeight' as const, id: second!.typeId }, { kind: 'bands' as const, id: first!.typeId }];
    expect(ids({ only })).toEqual(['d']);
  });
  test('a switch changes its own item, and one that is gone changes nothing', () => {
    expect(settingActive(two, 'freeWeights', 'k', true).freeWeights.map(({ isActive }) => isActive)).toEqual([true, true]);
    expect(settingActive(two, 'freeWeights', 'gone', true)).toEqual(two);
    expect(activeEquipment(settingActive(gym, 'freeWeights', first!.id, !first!.isActive))).toBe(activeEquipment(gym) + (first!.isActive ? -1 : 1));
  });
});

describe('weights', () => {
  test('every list reads and writes back unchanged', () => {
    for (const list of weightLists) {
      const { id } = itemsOf(gym, list)[0]!;
      expect(gymProfile.encode(withWeights(gym, list, id, weightsOf(gym, list, id)))).toEqual(gymProfile.encode(gym));
    }
  });
  test('are listed for one unit, lightest first', () => {
    expect(inOrder([weight(15), weight(20, 'pounds'), weight(10)], 'kilograms').map(({ value }) => value)).toEqual([10, 15]);
  });
  test('in use are in order across units', () => {
    expect(activeWeights([weight(10), weight(20, 'pounds'), weight(5, 'kilograms', false)]).map(({ value }) => value)).toEqual([20, 10]);
  });
  test('an editor opens on the default bar’s unit, else kilograms', () => {
    const bar = itemOf(gym, 'loadableBars', 'barbell')!;
    const pound = bar.baseWeights.find(({ unit }) => unit === 'pounds')!;
    const changed = updatingItem(gym, 'loadableBars', bar.id, (item) => ({ ...item, defaultBaseWeightId: pound.id }));
    expect(openingUnit(changed, 'loadableBars', bar.id)).toBe('pounds');
    expect(openingUnit(gym, 'bands', gym.bands[0]!.id)).toBe('kilograms');
  });
  test('what stops one being added', () => {
    const held = [weight(10)];
    const draft = (value: number, more: Partial<WeightEntry> = {}) => ({ value, unit: 'kilograms' as const, ...more });
    expect(addWeightProblem('freeWeights', held, draft(0))).toBe('notAboveZero');
    expect(addWeightProblem('bodyWeights', held, draft(0))).toBeUndefined();
    expect(addWeightProblem('freeWeights', held, draft(5, { count: 0 }))).toBe('countBelowOne');
    expect(addWeightProblem('loadableBars', held, draft(10))).toBe('duplicate');
    expect(addWeightProblem('loadableBars', held, draft(10, { unit: 'pounds' }))).toBeUndefined();
    expect(addWeightProblem('bands', held, draft(5, { name: ' ' }))).toBe('noName');
    expect(addWeightProblem('bands', held, draft(5, { name: 'Light' }))).toBeUndefined();
  });
  test('a plate count is whole and never negative, and empty is no limit', () => {
    expect([undefined, 2.7, -1].map(plateCount)).toEqual([undefined, 2, 0]);
  });
  test('collars are kept in kilograms and shown to three places', () => {
    expect(collarShown(collarStored(5, 'pounds'), 'pounds')).toBe(5);
    expect(collarShown(2.5, 'pounds')).toBe(5.512);
    expect(collarShown(0, 'kilograms')).toBeUndefined();
    expect(collarStored(undefined, 'kilograms')).toBe(0);
  });
});

describe('stacks', () => {
  test('are listed for one unit by name, then id', () => {
    const ranges = [stack('b'), stack('A'), stack('c', { unit: 'pounds' }), stack('b', { id: 'a-first' })];
    expect(stacksIn(machine(ranges), 'kilograms').map(({ id }) => id)).toEqual(['stack-A', 'a-first', 'stack-b']);
  });
  test('the first added is the default, and a later one is not', () => {
    const one = addingStack(machine([]), stack('one'));
    expect(one.defaultRangeId).toBe('stack-one');
    expect(addingStack(one, stack('two')).defaultRangeId).toBe('stack-one');
  });
  test('deleting the default moves it to the first in use, else the first, else none', () => {
    const [one, off, on] = [stack('one'), stack('off', { isActive: false }), stack('on')];
    expect(deletingStack(machine([one, off, on], one.id), one.id).defaultRangeId).toBe('stack-on');
    expect(deletingStack(machine([one, off], one.id), one.id).defaultRangeId).toBe('stack-off');
    expect(deletingStack(machine([one], one.id), one.id).defaultRangeId).toBeUndefined();
    expect(deletingStack(machine([one, on], one.id), on.id).defaultRangeId).toBe('stack-one');
  });
  test('a new one steps by the unit’s usual increment', () => {
    expect(newStack('x', 'kilograms')).toMatchObject({ minWeight: 2.5, maxWeight: 150, increment: 2.5 });
    expect(newStack('x', 'pounds')).toMatchObject({ minWeight: 5, maxWeight: 150, increment: 5 });
  });
  test('what stops one being added', () => {
    const existing = [stack('Main')];
    expect(addStackProblem(existing, stack('x', { minWeight: 100 }))).toBe('minNotBelowMax');
    expect(addStackProblem(existing, stack('x', { increment: 0 }))).toBe('noIncrement');
    expect(addStackProblem(existing, stack(' main ', { maxWeight: 90 }))).toBe('nameTaken');
    expect(addStackProblem(existing, stack('x'))).toBe('duplicate');
    expect(addStackProblem(existing, stack('x', { maxWeight: 90 }))).toBeUndefined();
  });
  test('add-ons weigh something and stop at six', () => {
    expect(addOnProblem(stack('x', { addOns: [2] }), 2)).toBeUndefined();
    expect(addOnProblem(stack('x'), 0)).toBe('notAboveZero');
    expect(addOnProblem(stack('x', { addOns: [1, 1, 1, 1, 1, 1] }), 1)).toBe('tooManyAddOns');
  });
  test('pins are kept in order and never twice', () => {
    const uneven = addingPinWeight(addingPinWeight(stack('x', { weights: [] }), 12), 5);
    expect(uneven.weights).toEqual([5, 12]);
    expect(pinWeightProblem(uneven, 5.00001)).toBe('duplicate');
    expect(pinWeightProblem(uneven, 0)).toBe('notAboveZero');
    expect(pinWeightProblem(uneven, 7)).toBeUndefined();
  });
  test('one left unusable is repaired', () => {
    expect(repairedStack(stack('x', { minWeight: 90, maxWeight: 10 }), 5)).toMatchObject({ minWeight: 10, maxWeight: 90 });
    expect(repairedStack(stack('x', { increment: 0 }), 7).increment).toBe(7);
    expect(repairedStack(stack('x', { increment: -1, unit: 'pounds' }), 0).increment).toBe(5);
    expect(repairedStack(stack('x', { weights: [] }), 5).weights).toBeUndefined();
    expect(repairedStack(stack('x', { weights: [5] }), 5)).toEqual(stack('x', { weights: [5] }));
  });
});

describe('machines', () => {
  const original = gym.cableMachines[0]!;

  test('a duplicate goes after the original with the next free name and its type', () => {
    const once = duplicatingMachine(gym, 'cableMachines', original.id, { newId: () => 'copy', numbered });
    expect(once.cableMachines[1]).toEqual({ ...original, id: 'copy', name: `${original.name} 2` });
    const twice = duplicatingMachine(once, 'cableMachines', original.id, { newId: () => 'again', numbered });
    expect(twice.cableMachines[1]?.name).toBe(`${original.name} 3`);
    expect(duplicatingMachine(gym, 'cableMachines', 'gone', { newId: () => 'copy', numbered })).toEqual(gym);
    expect(nextFreeName('Row', ['Row', 'Row 2', 'Row 3'], numbered)).toBe('Row 4');
  });

  test('one that works as a catalogue machine takes its loading', () => {
    const template = catalogueGym().plateLoadedMachines[1]!;
    const added = addingMachine(gym, 'plateLoadedMachines', { name: ' Mine ', worksAs: template.id, id: 'mine' }).plateLoadedMachines.at(-1);
    expect(added).toEqual({ ...template, id: 'mine', typeId: template.id, name: 'Mine', isActive: true });
  });

  test('one of its own is its own type', () => {
    const plate = addingMachine(gym, 'plateLoadedMachines', { name: 'Mine', id: 'mine' });
    expect(plate.plateLoadedMachines.at(-1)).toMatchObject({ typeId: 'mine', baseWeight: 0, unit: 'kilograms', sleeves: 2, isActive: true });
    const pin = addingMachine(gym, 'pinLoadedMachines', { name: 'Mine', id: 'mine' });
    expect(pin.pinLoadedMachines.at(-1)).toMatchObject({ typeId: 'mine', ranges: catalogueGym().pinLoadedMachines[0]!.ranges });
    expect(gymProfile.decode(gymProfile.encode(pin))).toEqual(pin);
  });

  test('only the user’s own can be deleted', () => {
    const added = addingMachine(gym, 'cableMachines', { name: 'Mine', id: 'mine' });
    expect(isCustom('cableMachines', 'mine')).toBe(true);
    expect(deletingMachine(added, 'cableMachines', 'mine')).toEqual(gym);
    expect(deletingMachine(added, 'cableMachines', original.id)).toBe(added);
  });
});
