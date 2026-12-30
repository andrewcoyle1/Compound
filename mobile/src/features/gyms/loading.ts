/** What the plate calculator changes in a gym (`GymEditorRules`, its loading rules): the bar an exercise is loaded on, and the plates there are. */
import { roundHalfAway, weightBetween, weightToKg, type WeightUnit } from '@maths';

import type { GymProfile } from '@/models/gym';

import { type GymItem, type LoadableBar, updatingItem } from './gym';

export type Bar = LoadableBar['baseWeights'][number];
export type PlateChoice = { weight: number; isOn: boolean };
type PlateSet = GymItem<'freeWeights'>;
type ListedPlate = PlateSet['range'][number];

/** The bar loaded for exercises on this type of bar: the first the gym has switched on. */
const loadedBar = (gym: GymProfile, typeId: string) => gym.loadableBars.find((bar) => bar.typeId === typeId && bar.isActive);

const kilograms = (bar: Bar) => weightToKg(bar.baseWeight, bar.unit);

/** The bars there are to choose between, lightest first. */
export const barChoices = (gym: GymProfile, typeId: string): Bar[] =>
  (loadedBar(gym, typeId)?.baseWeights ?? []).filter(({ isActive }) => isActive).sort((a, b) => kilograms(a) - kilograms(b));

/** The one chosen, else the heaviest, as the keypad loads it. */
export function chosenBar(gym: GymProfile, typeId: string): Bar | undefined {
  const choices = barChoices(gym, typeId);
  const chosenId = loadedBar(gym, typeId)?.chosenBaseWeightId;
  return choices.find(({ id }) => id === chosenId) ?? choices.find((bar) => kilograms(bar) === kilograms(choices.at(-1)!));
}

/** Loads a bar for every exercise on this type of bar. */
export function choosingBar(gym: GymProfile, typeId: string, barId: string): GymProfile {
  const bar = loadedBar(gym, typeId);
  return bar ? updatingItem(gym, 'loadableBars', bar.id, (item) => ({ ...item, chosenBaseWeightId: barId })) : gym;
}

const isInUse = ({ isActive, isPlates }: PlateSet) => isActive && isPlates;
const plateWeight = ({ availableWeights, unit }: ListedPlate, shown: WeightUnit) => roundHalfAway(weightBetween(availableWeights, unit, shown) * 1000) / 1000;

/** The plates shown in a unit: only those labeled in it when there are any, as the keypad loads. */
function isShownIn(gym: GymProfile, unit: WeightUnit) {
  const isLabeled = gym.freeWeights.some((item) => isInUse(item) && item.range.some((plate) => plate.unit === unit));
  return (plate: ListedPlate) => !isLabeled || plate.unit === unit;
}

/** Every plate weight the gym lists, heaviest first, and whether it has any. */
export function plateChoices(gym: GymProfile, unit: WeightUnit): PlateChoice[] {
  const isShown = isShownIn(gym, unit);
  const byWeight = new Map<number, boolean>();
  for (const plate of gym.freeWeights.filter(isInUse).flatMap(({ range }) => range).filter(isShown)) {
    const weight = plateWeight(plate, unit);
    byWeight.set(weight, (byWeight.get(weight) ?? false) || plate.isActive);
  }
  return [...byWeight].map(([weight, isOn]) => ({ weight, isOn })).sort((a, b) => b.weight - a.weight);
}

/** Switches every plate of a weight on or off, iron and bumper alike. */
export function settingPlate(gym: GymProfile, weight: number, unit: WeightUnit, isOn: boolean): GymProfile {
  const isShown = isShownIn(gym, unit);
  const isMeant = (plate: ListedPlate) => isShown(plate) && Math.abs(plateWeight(plate, unit) - weight) < 0.001;
  return {
    ...gym,
    freeWeights: gym.freeWeights.map((item) => (isInUse(item) ? { ...item, range: item.range.map((plate) => (isMeant(plate) ? { ...plate, isActive: isOn } : plate)) } : item)),
  };
}

/** The gym as it now is, with the bars chosen and the plates of `edited` and nothing else of it. */
export const takingLoading = (current: GymProfile, edited: GymProfile): GymProfile => ({
  ...current,
  loadableBars: current.loadableBars.map((bar) => {
    const from = edited.loadableBars.find(({ id }) => id === bar.id);
    return from ? { ...bar, chosenBaseWeightId: from.chosenBaseWeightId } : bar;
  }),
  freeWeights: current.freeWeights.map((item) => {
    const from = item.isPlates ? edited.freeWeights.find(({ id }) => id === item.id) : undefined;
    return from ? { ...item, range: from.range } : item;
  }),
});
