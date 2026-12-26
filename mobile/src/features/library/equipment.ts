import { type GymProfile, gymProfile } from '@/models/gym';
import type { EquipmentKind, EquipmentRef } from '@/models/training';

/** The gym's list each kind of equipment is in. */
export const equipmentLists = {
  freeWeight: 'freeWeights',
  loadableBar: 'loadableBars',
  fixedWeightBar: 'fixedWeightBars',
  bands: 'bands',
  bodyWeight: 'bodyWeights',
  supportEquipment: 'supportEquipment',
  accessoryEquipment: 'accessoryEquipment',
  loadableAccessoryEquipment: 'loadableAccessoryEquipment',
  cableMachine: 'cableMachines',
  plateLoadedMachine: 'plateLoadedMachines',
  pinLoadedMachine: 'pinLoadedMachines',
} as const satisfies Record<EquipmentKind, keyof GymProfile>;

export const equipmentKinds = Object.keys(equipmentLists) as EquipmentKind[];

let catalogue: GymProfile | undefined;
/** Every piece of equipment the app knows: a gym with no lists of its own has them all. */
const catalogueGym = () => (catalogue ??= gymProfile.decode({ id: 'catalogue', author_id: '' }));

/** What an exercise's equipment is called; nothing when no gym has it any more. */
export function equipmentName({ kind, id }: EquipmentRef, gyms: readonly GymProfile[]): string | undefined {
  for (const gym of [catalogueGym(), ...gyms]) {
    const found = gym[equipmentLists[kind]].find(({ typeId }) => typeId === id);
    if (found) return found.name;
  }
  return undefined;
}

/** Whether a gym has this switched on. A machine added twice counts when either is on. */
export const hasEquipment = (gym: GymProfile, { kind, id }: EquipmentRef) => gym[equipmentLists[kind]].some(({ typeId, isActive }) => typeId === id && isActive);

/** Every type of equipment there is to choose, the machines the user added to their gyms included. */
export function equipmentTypes(gyms: readonly GymProfile[]): (EquipmentRef & { name: string })[] {
  const types = new Map<string, EquipmentRef & { name: string }>();
  for (const gym of [catalogueGym(), ...gyms]) {
    for (const kind of equipmentKinds) {
      for (const { typeId, name } of gym[equipmentLists[kind]]) if (!types.has(`${kind} ${typeId}`)) types.set(`${kind} ${typeId}`, { kind, id: typeId, name });
    }
  }
  return [...types.values()];
}
