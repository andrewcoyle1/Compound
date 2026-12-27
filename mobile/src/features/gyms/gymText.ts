import { weightSymbol, type WeightUnit } from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';
import type { GymProfile } from '@/models/gym';

import {
  type AddStackProblem, type AddWeightProblem, type GymList, type StackList, type StackWeightProblem, type WeightEntry, type WeightList, type WeightStack,
  activeWeights, isStackList, isWeightList, itemOf, maxAddOns, weightsOf,
} from './gym';

/** The gym editors' words and figures (`gym_text.dart`). */

export const sectionNames = {
  freeWeights: 'gymFreeWeights', loadableBars: 'gymLoadableBars', fixedWeightBars: 'gymFixedWeightBars', bands: 'gymBands', bodyWeights: 'gymBodyWeights',
  supportEquipment: 'gymBenchesAndRacks', accessoryEquipment: 'gymAccessories', loadableAccessoryEquipment: 'gymLoadableAccessories',
  cableMachines: 'gymCableMachines', plateLoadedMachines: 'gymPlateLoadedMachines', pinLoadedMachines: 'gymPinLoadedMachines',
} as const satisfies Record<GymList, MessageKey>;

/** What opens an item's editor. Those the gym has or doesn't have nothing to edit. */
export const editNames: Partial<Record<GymList, MessageKey>> = {
  freeWeights: 'gymEditWeights', loadableBars: 'gymEditWeights', fixedWeightBars: 'gymEditWeights', bodyWeights: 'gymEditWeights', bands: 'gymEditInventory',
  loadableAccessoryEquipment: 'gymEditBaseWeight', cableMachines: 'gymEditMachine', pinLoadedMachines: 'gymEditMachine', plateLoadedMachines: 'gymEditBaseWeight',
};

export const addNames = {
  freeWeights: 'gymAddFreeWeight', bodyWeights: 'gymAddBodyWeight', bands: 'gymAddBand', loadableBars: 'gymAddLoadableBar', fixedWeightBars: 'gymAddFixedWeightBar',
} as const satisfies Record<WeightList, MessageKey>;

/** The colors a plate or band can have, as they are stored. The first is black on light and white on dark. */
export const colorNames = {
  '#000000': 'gymColourDefault', '#FF4245': 'gymColourRed', '#FF9230': 'gymColourOrange', '#FFD600': 'gymColourYellow', '#30D158': 'gymColourGreen',
  '#0091FF': 'gymColourBlue', '#DB34F2': 'gymColourPurple',
} as const satisfies Record<string, MessageKey>;

/** "1.25 kg": as entered, with only the decimals it needs. */
export const weightText = (value: number, unit: WeightUnit) => `${formatNumber(value, 2)}\u00A0${weightSymbol(unit)}`;

/** "5–100 kg, 2.5 kg increments · +2, +2", or "Uneven · 12 weights". */
export function stackText({ minWeight, maxWeight, increment, unit, weights, addOns }: WeightStack): string {
  const pins = weights
    ? t('gymUnevenWeights', { count: new Set(weights.filter((weight) => weight > 0)).size })
    : t('gymRangeIncrements', { range: `${formatNumber(minWeight > 0 ? minWeight : increment, 2)}–${weightText(maxWeight, unit)}`, increment: weightText(increment, unit) });
  return [pins, addOns.map((weight) => `+${formatNumber(weight, 2)}`).join(', ')].filter(Boolean).join(' · ');
}

const weightsText = (entries: readonly WeightEntry[]) => activeWeights(entries).map(({ value, unit }) => weightText(value, unit)).join(', ');

/** The stacks in use, lightest first, a line each. */
function stacksText(gym: GymProfile, list: StackList, id: string): string {
  const stacks = itemOf(gym, list, id)?.ranges ?? [];
  const lightest = new Map(activeWeights(stacks.map(({ minWeight, increment, ...stack }) => ({ ...stack, value: minWeight > 0 ? minWeight : increment }))).map((entry, place) => [entry.id, place]));
  return stacks
    .filter((stack) => stack.isActive)
    .sort((a, b) => lightest.get(a.id)! - lightest.get(b.id)!)
    .map(stackText)
    .join('\n');
}

/** What an item's row says under its name. */
export function itemDetail(gym: GymProfile, list: GymList, id: string): string | undefined {
  if (isWeightList(list)) return weightsText(weightsOf(gym, list as WeightList, id)) || undefined;
  if (isStackList(list)) return stacksText(gym, list as StackList, id) || undefined;
  if (list === 'loadableAccessoryEquipment') {
    const accessory = itemOf(gym, list, id);
    return accessory && weightText(accessory.baseWeight, accessory.unit);
  }
  if (list === 'plateLoadedMachines') {
    const machine = itemOf(gym, list, id);
    if (!machine) return undefined;
    const base = weightText(machine.baseWeight, machine.unit);
    return machine.sleeves === 1 ? t('gymBaseOneSide', { weight: base }) : base;
  }
  return undefined;
}

export const addWeightProblems = {
  notAboveZero: 'gymWeightAboveZero', countBelowOne: 'gymCountAtLeastOne', duplicate: 'gymWeightAlreadyAdded', noName: 'gymWeightNeedsName',
} as const satisfies Record<AddWeightProblem, MessageKey>;

export const addStackProblems = {
  minNotBelowMax: 'gymLightestBelowHeaviest', noIncrement: 'gymIncrementAboveZero', nameTaken: 'gymRangeNameTaken', duplicate: 'gymRangeAlreadyAdded',
} as const satisfies Record<AddStackProblem, MessageKey>;

export const addOnProblemText = (problem: StackWeightProblem) => (problem === 'tooManyAddOns' ? t('gymAddOnLimit', { count: maxAddOns }) : t('gymAddOnAboveZero'));
export const pinProblemText = (problem: StackWeightProblem) => t(problem === 'duplicate' ? 'gymPinWeightOnStack' : 'gymPinWeightAboveZero');
