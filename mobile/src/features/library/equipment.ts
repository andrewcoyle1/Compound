import { type GymProfile, gymProfile } from '@/models/gym';
import type { EquipmentKind, EquipmentRef } from '@/models/training';

const lists = {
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

export const equipmentKinds = Object.keys(lists) as EquipmentKind[];

let catalogue: GymProfile | undefined;
/** Every piece of equipment the app knows: a gym with no lists of its own has them all. */
const catalogueGym = () => (catalogue ??= gymProfile.decode({ id: 'catalogue', author_id: '' }));

/** What an exercise's equipment is called; nothing when no gym has it any more. */
export function equipmentName({ kind, id }: EquipmentRef, gyms: readonly GymProfile[]): string | undefined {
  for (const gym of [catalogueGym(), ...gyms]) {
    const found = gym[lists[kind]].find(({ typeId }) => typeId === id);
    if (found) return found.name;
  }
  return undefined;
}

/** Whether a gym has this switched on. A machine added twice counts when either is on. */
export const hasEquipment = (gym: GymProfile, { kind, id }: EquipmentRef) => gym[lists[kind]].some(({ typeId, isActive }) => typeId === id && isActive);
