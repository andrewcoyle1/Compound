import catalogueLists from '../../../contracts/firestore/gym_equipment_catalogue.json';

import { type Codec, type Model, type Stored, type Value, boolean, date, double, int, lenient, list, lossyList, map, model, optional, string, withDefault } from './codec';
import { exerciseWeightUnit } from './training';

/** A gym and its equipment (`gym_*.dart` in `compound_models`). */

const unit = withDefault(exerciseWeightUnit, 'kilograms');
const isActive = withDefault(boolean, false);

const itemFields = { id: string, typeId: string, name: string, imageName: optional(string), description: optional(string), isActive };

/** An item in the user's gym. Ones saved before duplicates had their own type are of the type their id names. */
function item<F extends Record<string, Codec<any>>>(fields: F, upgrade: (stored: Stored) => Stored = (stored) => stored) {
  return model({ ...itemFields, ...fields }, { naming: 'camel', upgrade: (stored) => upgrade({ ...stored, typeId: stored['typeId'] ?? stored['id'] }) });
}
const entry = <F extends Record<string, Codec<any>>>(fields: F) => model({ id: string, isActive, unit, ...fields }, { naming: 'camel' });

export const freeWeights = item(
  {
    needsColour: withDefault(boolean, false),
    isPlates: boolean,
    range: lossyList(entry({ plateColour: optional(string), availableWeights: double, count: optional(int) })),
  },
  (stored) => ({ ...stored, isPlates: stored['isPlates'] ?? String(stored['id']).endsWith('plates') }),
);

export const bodyWeights = item({ range: lossyList(entry({ plateColour: optional(string), availableWeights: double })) });

export const bands = item({ range: lossyList(entry({ name: string, bandColour: withDefault(string, ''), availableResistance: double })) });

const barBaseWeight = entry({ baseWeight: double });

export const loadableBars = item({
  defaultBaseWeightId: optional(string),
  chosenBaseWeightId: optional(string),
  baseWeights: lossyList(barBaseWeight),
  collarWeight: withDefault(double, 0),
});

export const fixedWeightBars = item({ defaultBaseWeightId: optional(string), baseWeights: lossyList(barBaseWeight) });

/** Support and accessory equipment: something the gym has or doesn't. */
export const plainEquipment = item({});

export const loadableAccessoryEquipment = item({ baseWeight: withDefault(double, 0), unit });

const weightStack = entry({
  name: string,
  minWeight: double,
  maxWeight: double,
  increment: double,
  addOns: lenient(list(double), []),
  weights: lenient(list(double)),
});

/** Cable and pin-loaded machines. */
export const stackMachine = item({ defaultRangeId: optional(string), levels: lenient(int), ranges: lossyList(weightStack) });

/** One sleeve or two; a machine that doesn't say has its catalogue type's. */
const sleeves: Codec<number> = { decode: (value) => Math.min(Math.max(int.decode(value), 1), 2), encode: (value) => value };

export const plateLoadedMachine = item({ baseWeight: withDefault(double, 0), unit, sleeves, excludesBaseFromLoad: withDefault(boolean, true) }, (stored) => ({
  ...stored,
  sleeves: stored['sleeves'] ?? catalogueLists.plate_loaded_machines.find((machine) => machine.id === stored['typeId'])?.sleeves ?? 2,
}));

/**
 * A gym's list of one kind of equipment. Whatever the catalogue has and the list lacks is added,
 * switched off, so new equipment appears in old gyms. A gym with no list has the catalogue's own.
 */
function merging<T>(codec: Model<any, T>, catalogue: readonly unknown[]): Codec<T[]> {
  const stored = lossyList(map);
  const items = lossyList(codec);
  return {
    encode: items.encode,
    decode(value) {
      if (!Array.isArray(value)) return list(codec).decode(catalogue);
      const saved = items.decode(value);
      const ids = new Set(saved.map((equipment) => (equipment as { id: string }).id));
      const missing = stored.decode(catalogue).filter((equipment) => !ids.has(equipment['id'] as string));
      return [...saved, ...missing.map((equipment) => codec.decode({ ...equipment, isActive: false }))];
    },
  };
}

/** Older gyms have no dates; theirs is when they are read. */
const dateOrNow: Codec<Date> = { ...date, decode: (value) => (value == null ? new Date() : date.decode(value)) };

export const gymProfile = model({
  id: string,
  authorId: string,
  name: withDefault(string, ''),
  imageUrl: optional(string),
  icon: withDefault(string, 'dumbbell'),
  dateCreated: dateOrNow,
  dateModified: dateOrNow,
  deletedAt: optional(date),
  freeWeights: merging(freeWeights, catalogueLists.free_weights),
  loadableBars: merging(loadableBars, catalogueLists.loadable_bars),
  fixedWeightBars: merging(fixedWeightBars, catalogueLists.fixed_weight_bars),
  bands: merging(bands, catalogueLists.bands),
  bodyWeights: merging(bodyWeights, catalogueLists.body_weights),
  supportEquipment: merging(plainEquipment, catalogueLists.support_equipment),
  accessoryEquipment: merging(plainEquipment, catalogueLists.accessory_equipment),
  loadableAccessoryEquipment: merging(loadableAccessoryEquipment, catalogueLists.loadable_accessory_equipment),
  cableMachines: merging(stackMachine, catalogueLists.cable_machines),
  plateLoadedMachines: merging(plateLoadedMachine, catalogueLists.plate_loaded_machines),
  pinLoadedMachines: merging(stackMachine, catalogueLists.pin_loaded_machines),
});

export type GymProfile = Value<typeof gymProfile>;
