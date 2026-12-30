import { equipmentLists } from '@/features/library/equipment';
import { poundsPerKilogram, type WeightUnit } from '@/format';
import { type GymProfile, gymProfile } from '@/models/gym';
import type { EquipmentRef } from '@/models/training';
import { search } from '@/search';

/** The gym editors' rules (`gym_editor_rules.dart`, `gym_defaults.dart`). Every change gives a new gym. */

/** The equipment lists, in the order a gym shows them. */
export const gymLists = [
  'freeWeights', 'loadableBars', 'fixedWeightBars', 'bands', 'bodyWeights', 'supportEquipment',
  'accessoryEquipment', 'loadableAccessoryEquipment', 'cableMachines', 'plateLoadedMachines', 'pinLoadedMachines',
] as const satisfies readonly (keyof GymProfile)[];

export type GymList = (typeof gymLists)[number];
export type GymItem<List extends GymList = GymList> = GymProfile[List][number];

/** The lists edited as weights, and those edited as stacks. */
export const weightLists = ['freeWeights', 'bodyWeights', 'bands', 'loadableBars', 'fixedWeightBars'] as const satisfies readonly GymList[];
export type WeightList = (typeof weightLists)[number];
export const stackLists = ['cableMachines', 'pinLoadedMachines'] as const satisfies readonly GymList[];
export type StackList = (typeof stackLists)[number];
/** The lists the user can add to, duplicate in, and delete their own from. */
export const machineLists = [...stackLists, 'plateLoadedMachines'] as const satisfies readonly GymList[];
export type MachineList = (typeof machineLists)[number];

const isIn = <List extends GymList>(lists: readonly List[], list: GymList): list is List => (lists as readonly GymList[]).includes(list);
export const isWeightList = (list: GymList) => isIn(weightLists, list);
export const isStackList = (list: GymList) => isIn(stackLists, list);
export const isMachineList = (list: GymList) => isIn(machineLists, list);

export type StackMachine = GymItem<StackList>;
export type WeightStack = StackMachine['ranges'][number];
export type PlateLoadedMachine = GymItem<'plateLoadedMachines'>;
export type LoadableBar = GymItem<'loadableBars'>;

type NewId = () => string;

const decodeCatalogue = () => gymProfile.decode({ id: 'catalogue', author_id: '' });
let catalogue: GymProfile | undefined;
/** Every piece of equipment the app knows: a gym with no lists of its own has them all. */
export const catalogueGym = (): GymProfile => (catalogue ??= decodeCatalogue());

export const itemsOf = (gym: GymProfile, list: GymList): readonly GymItem[] => gym[list];

export const itemOf = <List extends GymList>(gym: GymProfile, list: List, id: string) =>
  (gym[list] as readonly GymItem<List>[]).find((item) => item.id === id);

/** Changes one item, or nothing when it is gone. */
export const updatingItem = <List extends GymList>(gym: GymProfile, list: List, id: string, edit: (item: GymItem<List>) => GymItem<List>): GymProfile => ({
  ...gym,
  [list]: (gym[list] as readonly GymItem<List>[]).map((item) => (item.id === id ? edit(item) : item)),
});

export const settingActive = (gym: GymProfile, list: GymList, id: string, isActive: boolean) =>
  updatingItem(gym, list, id, (item) => ({ ...item, isActive }));

const byText = (a: string, b: string) => {
  const [first, second] = [a.toLowerCase(), b.toLowerCase()];
  return first < second ? -1 : first > second ? 1 : 0;
};

type Shown = { query?: string; selectedOnly?: boolean; /** These types alone. */ only?: readonly EquipmentRef[] };

/** A list's items by name, or by how well they match a search. */
export function visibleItems(gym: GymProfile, list: GymList, { query = '', selectedOnly = false, only }: Shown = {}): GymItem[] {
  const items = itemsOf(gym, list)
    .filter((item) => !selectedOnly || item.isActive)
    .filter(({ typeId }) => !only || only.some(({ kind, id }) => equipmentLists[kind] === list && id === typeId))
    .sort((a, b) => byText(a.name, b.name));
  return query.trim() ? search(items, query, (item) => [[item.name]]) : items;
}

/** How many pieces a gym has in use. */
export const activeEquipment = (gym: GymProfile): number =>
  gymLists.reduce((sum, list) => sum + itemsOf(gym, list).filter((item) => item.isActive).length, 0);

// A new gym

const inKilograms = (value: number, unit: WeightUnit) => (unit === 'pounds' ? value / poundsPerKilogram : value);

/** In pounds the 45 lb barbell is the one in use, not a 20 kg bar read as 44.09 lb. */
function poundBar(bar: LoadableBar): LoadableBar {
  const fortyFive = bar.baseWeights.find((weight) => weight.unit === 'pounds' && Math.abs(weight.baseWeight - 45) < 0.001);
  if (bar.typeId !== 'barbell' || !fortyFive) return bar;
  return {
    ...bar,
    baseWeights: bar.baseWeights.map((weight) => (weight.id === fortyFive.id ? { ...weight, isActive: true } : weight)),
    chosenBaseWeightId: fortyFive.id,
  };
}

/** A machine using its kilogram stack, or one of the same reach in fives when it has none. */
function kilogramMachine(machine: StackMachine, newId: NewId, stackName: string): StackMachine {
  const ranges = [...machine.ranges];
  if (!ranges.some((stack) => stack.unit === 'kilograms')) {
    const reach = ranges.length > 0 ? Math.max(...ranges.map((stack) => stack.maxWeight / poundsPerKilogram)) : 100;
    ranges.push({
      id: newId(), name: stackName, minWeight: 5, maxWeight: Math.max(5, Math.floor(reach / 5) * 5), increment: 5,
      unit: 'kilograms', isActive: true, addOns: [], weights: undefined,
    });
  }
  return {
    ...machine,
    ranges: ranges.map((stack) => ({ ...stack, isActive: stack.unit === 'kilograms' })),
    defaultRangeId: ranges.find((stack) => stack.unit === 'kilograms')?.id,
  };
}

/** A gym with the whole catalogue, set up for the unit its user weighs in. */
export function newGym({ uid, name = '', now, unit, stackName, newId }: { uid: string; name?: string; now: Date; unit: WeightUnit; stackName: string; newId: NewId }): GymProfile {
  const gym: GymProfile = { ...decodeCatalogue(), id: newId(), authorId: uid, name, dateCreated: now, dateModified: now };
  if (unit === 'pounds') return { ...gym, loadableBars: gym.loadableBars.map(poundBar) };
  const inUnit = (machine: StackMachine) => kilogramMachine(machine, newId, stackName);
  return { ...gym, cableMachines: gym.cableMachines.map(inUnit), pinLoadedMachines: gym.pinLoadedMachines.map(inUnit) };
}

/** A gym as it is saved: a blank name becomes `untitled`. */
export const gymToSave = (gym: GymProfile, { now, untitled }: { now: Date; untitled: string }): GymProfile => ({
  ...gym,
  name: gym.name.trim() || untitled,
  dateModified: now,
});

// Weights

/** One weight of a free weight, body weight, band or bar. */
export type WeightEntry = {
  id: string;
  value: number;
  unit: WeightUnit;
  isActive: boolean;
  /** A plate's or band's, as a hex string. */
  color?: string;
  /** A band's. */
  name?: string;
  /** How many of a plate there are; missing is no limit. */
  count?: number;
};

export function weightsOf(gym: GymProfile, list: WeightList, id: string): WeightEntry[] {
  switch (list) {
    case 'freeWeights':
      return (itemOf(gym, list, id)?.range ?? []).map(({ availableWeights, plateColour, ...entry }) => ({ ...entry, value: availableWeights, color: plateColour }));
    case 'bodyWeights':
      return (itemOf(gym, list, id)?.range ?? []).map(({ availableWeights, plateColour, ...entry }) => ({ ...entry, value: availableWeights, color: plateColour }));
    case 'bands':
      return (itemOf(gym, list, id)?.range ?? []).map(({ availableResistance, bandColour, ...entry }) => ({ ...entry, value: availableResistance, color: bandColour }));
    case 'loadableBars':
    case 'fixedWeightBars':
      return (itemOf(gym, list, id)?.baseWeights ?? []).map(({ baseWeight, ...entry }) => ({ ...entry, value: baseWeight }));
  }
}

/** The gym with an item's weights replaced. */
export function withWeights(gym: GymProfile, list: WeightList, id: string, weights: readonly WeightEntry[]): GymProfile {
  const common = ({ id: entryId, isActive, unit }: WeightEntry) => ({ id: entryId, isActive, unit });
  switch (list) {
    case 'freeWeights':
      return updatingItem(gym, list, id, (item) => ({
        ...item, range: weights.map((entry) => ({ ...common(entry), availableWeights: entry.value, plateColour: entry.color, count: entry.count })),
      }));
    case 'bodyWeights':
      return updatingItem(gym, list, id, (item) => ({
        ...item, range: weights.map((entry) => ({ ...common(entry), availableWeights: entry.value, plateColour: entry.color })),
      }));
    case 'bands':
      return updatingItem(gym, list, id, (item) => ({
        ...item, range: weights.map((entry) => ({ ...common(entry), availableResistance: entry.value, bandColour: entry.color ?? '', name: entry.name ?? '' })),
      }));
    case 'loadableBars':
    case 'fixedWeightBars': {
      const baseWeights = weights.map((entry) => ({ ...common(entry), baseWeight: entry.value }));
      return list === 'loadableBars'
        ? updatingItem(gym, list, id, (item) => ({ ...item, baseWeights }))
        : updatingItem(gym, list, id, (item) => ({ ...item, baseWeights }));
    }
  }
}

/** The weights in one unit, lightest first. */
export const inOrder = (weights: readonly WeightEntry[], unit: WeightUnit) =>
  weights.filter((entry) => entry.unit === unit).sort((a, b) => a.value - b.value);

/** The weights switched on, lightest first whatever their unit. */
export const activeWeights = (weights: readonly WeightEntry[]) =>
  weights.filter((entry) => entry.isActive).sort((a, b) => inKilograms(a.value, a.unit) - inKilograms(b.value, b.unit));

/** The unit an editor opens on: the default weight's or stack's, else kilograms. */
export function openingUnit(gym: GymProfile, list: WeightList | StackList, id: string): WeightUnit {
  if (list === 'loadableBars' || list === 'fixedWeightBars') {
    const bar = itemOf(gym, list, id);
    return bar?.baseWeights.find((weight) => weight.id === bar.defaultBaseWeightId)?.unit ?? 'kilograms';
  }
  if (isStackList(list)) {
    const machine = itemOf(gym, list as StackList, id);
    return machine?.ranges.find((stack) => stack.id === machine.defaultRangeId)?.unit ?? 'kilograms';
  }
  return 'kilograms';
}

/** A plate count as typed: nothing is no limit, and a fraction is rounded down. */
export const plateCount = (typed: number | undefined) => (typed === undefined ? undefined : Math.floor(Math.max(typed, 0)));

export type AddWeightProblem = 'notAboveZero' | 'countBelowOne' | 'duplicate' | 'noName';

/** Why a weight can't be added yet. Bands and body weights may weigh nothing. */
export function addWeightProblem(list: WeightList, held: readonly WeightEntry[], draft: Omit<WeightEntry, 'id' | 'isActive'>): AddWeightProblem | undefined {
  if (list !== 'bands' && list !== 'bodyWeights' && draft.value <= 0) return 'notAboveZero';
  if (list === 'freeWeights' && draft.count !== undefined && draft.count < 1) return 'countBelowOne';
  if (held.some((entry) => entry.value === draft.value && entry.unit === draft.unit)) return 'duplicate';
  return list === 'bands' && !draft.name?.trim() ? 'noName' : undefined;
}

/** One collar in a unit, to three places; nothing for none. Collars are stored in kilograms. */
export function collarShown(collarWeight: number, unit: WeightUnit): number | undefined {
  if (collarWeight <= 0) return undefined;
  return Math.round((unit === 'pounds' ? collarWeight * poundsPerKilogram : collarWeight) * 1000) / 1000;
}

export const collarStored = (typed: number | undefined, unit: WeightUnit) => Math.max(inKilograms(typed ?? 0, unit), 0);

// Stacks

/** The most add-ons a stack takes. */
export const maxAddOns = 6;

/** A machine's stacks in a unit, by name and then id, so the list keeps still as stacks come and go. */
export const stacksIn = (machine: StackMachine, unit: WeightUnit) =>
  machine.ranges.filter((stack) => stack.unit === unit).sort((a, b) => byText(a.name, b.name) || (a.id < b.id ? -1 : 1));

export const updatingStack = (machine: StackMachine, id: string, edit: (stack: WeightStack) => WeightStack): StackMachine => ({
  ...machine,
  ranges: machine.ranges.map((stack) => (stack.id === id ? edit(stack) : stack)),
});

/** The first stack a machine gets is its default. */
export const addingStack = (machine: StackMachine, stack: WeightStack): StackMachine => ({
  ...machine,
  ranges: [...machine.ranges, stack],
  defaultRangeId: machine.defaultRangeId ?? stack.id,
});

/** Without a stack. When it was the default, that moves to the first in use, else the first. */
export function deletingStack(machine: StackMachine, id: string): StackMachine {
  const ranges = machine.ranges.filter((stack) => stack.id !== id);
  const next = machine.defaultRangeId === id ? (ranges.find((stack) => stack.isActive) ?? ranges[0])?.id : machine.defaultRangeId;
  return { ...machine, ranges, defaultRangeId: next };
}

const usualStep = (unit: WeightUnit) => (unit === 'pounds' ? 5 : 2.5);

export const newStack = (id: string, unit: WeightUnit): WeightStack => ({
  id, name: '', minWeight: usualStep(unit), maxWeight: 150, increment: usualStep(unit), unit, isActive: true, addOns: [], weights: undefined,
});

export type AddStackProblem = 'minNotBelowMax' | 'noIncrement' | 'nameTaken' | 'duplicate';

export function addStackProblem(existing: readonly WeightStack[], draft: WeightStack): AddStackProblem | undefined {
  if (draft.minWeight >= draft.maxWeight) return 'minNotBelowMax';
  if (draft.increment <= 0) return 'noIncrement';
  const name = (stack: WeightStack) => stack.name.trim().toLowerCase();
  if (existing.some((stack) => name(stack) === name(draft))) return 'nameTaken';
  const isSame = (stack: WeightStack) =>
    stack.minWeight === draft.minWeight && stack.maxWeight === draft.maxWeight && stack.increment === draft.increment && stack.unit === draft.unit;
  return existing.some(isSame) ? 'duplicate' : undefined;
}

export type StackWeightProblem = 'notAboveZero' | 'tooManyAddOns' | 'duplicate';

/** Two equal add-ons are fine: a lever with three positions is two of them. */
export function addOnProblem(stack: WeightStack, value: number): StackWeightProblem | undefined {
  if (value <= 0) return 'notAboveZero';
  return stack.addOns.length >= maxAddOns ? 'tooManyAddOns' : undefined;
}

export function pinWeightProblem(stack: WeightStack, value: number): StackWeightProblem | undefined {
  if (value <= 0) return 'notAboveZero';
  return stack.weights?.some((weight) => Math.abs(weight - value) < 0.0001) ? 'duplicate' : undefined;
}

export const addingPinWeight = (stack: WeightStack, value: number): WeightStack => ({
  ...stack,
  weights: [...(stack.weights ?? []), value].sort((a, b) => a - b),
});

/**
 * A stack weights can be picked from again: ends the wrong way round are swapped, an unusable
 * increment goes back to the one it opened with, and an uneven list left empty goes back to the grid.
 */
export function repairedStack(stack: WeightStack, openingIncrement: number): WeightStack {
  return {
    ...stack,
    minWeight: Math.min(stack.minWeight, stack.maxWeight),
    maxWeight: Math.max(stack.minWeight, stack.maxWeight),
    increment: stack.increment > 0 ? stack.increment : openingIncrement > 0 ? openingIncrement : usualStep(stack.unit),
    weights: stack.weights?.length === 0 ? undefined : stack.weights,
  };
}

// Machines

/** Whether the user made it. Only those can be renamed and deleted: a catalogue item would come back on the next read. */
export const isCustom = (list: GymList, id: string) => !itemOf(catalogueGym(), list, id);

/** Spells a name and number, "Lat Pulldown 2". */
type Numbered = (name: string, number: number) => string;

export function nextFreeName(name: string, taken: readonly string[], numbered: Numbered): string {
  let number = 2;
  while (taken.includes(numbered(name, number))) number++;
  return numbered(name, number);
}

/** Puts a copy after the original, of the same type. */
export function duplicatingMachine(gym: GymProfile, list: MachineList, id: string, { newId, numbered }: { newId: NewId; numbered: Numbered }): GymProfile {
  const items = itemsOf(gym, list);
  const names = items.map((item) => item.name);
  return {
    ...gym,
    [list]: items.flatMap((item) => (item.id === id ? [item, { ...item, id: newId(), name: nextFreeName(item.name, names, numbered) }] : [item])),
  };
}

/**
 * Adds a machine, switched on. One that works as a catalogue machine takes its loading and stands in
 * for it; any other is a type of its own.
 */
export function addingMachine(gym: GymProfile, list: MachineList, { name, worksAs, id }: { name: string; worksAs?: string; id: string }): GymProfile {
  const template = worksAs === undefined ? undefined : itemOf(catalogueGym(), list, worksAs);
  const plain = list === 'plateLoadedMachines' ? { baseWeight: 0, unit: 'kilograms', sleeves: 2, excludesBaseFromLoad: true } : catalogueGym()[list][0];
  const machine = { ...(template ?? plain), id, typeId: template?.id ?? id, name: name.trim(), isActive: true };
  return { ...gym, [list]: [...itemsOf(gym, list), machine] };
}

export const deletingMachine = (gym: GymProfile, list: MachineList, id: string): GymProfile =>
  isCustom(list, id) ? { ...gym, [list]: itemsOf(gym, list).filter((item) => item.id !== id) } : gym;
