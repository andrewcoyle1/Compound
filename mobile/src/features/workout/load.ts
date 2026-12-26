/**
 * What an exercise is lifted with in one gym: which equipment, the weights it makes, and the unit they are
 * entered in (`weight_stepper.dart`, `session_load.dart`).
 */
import {
  type Plate, type TrackingMode, type WeightRounding, type WeightStep, type WeightUnit, assistedWeightStep, fallbackWeightStep, roundHalfAway, weightBetween,
  weightRounding, weightStep, weightToKg,
} from '@maths';

import { hasEquipment } from '@/features/library/equipment';
import type { GymProfile } from '@/models/gym';
import type { EquipmentKind, EquipmentRef, Exercise, TrackableMetric, WorkoutExercise } from '@/models/training';
import type { User } from '@/models/user';

import { activeVariation } from './rules';

type Refs = readonly EquipmentRef[] | undefined;

// The library exercise

const tracks = ({ trackableMetrics }: Exercise, ...metrics: TrackableMetric[]) => trackableMetrics.some((metric) => metrics.includes(metric));

/** Weight first, then distance, then time; otherwise reps. */
export function trackingModeOf(exercise: Exercise): TrackingMode {
  if (tracks(exercise, 'weight', 'weightPerSide', 'weightPerSidePersistent', 'weightPerSideAssistance')) return 'weightReps';
  if (tracks(exercise, 'distanceShort', 'distanceShortPerSide', 'distanceLong')) return 'distanceTime';
  return tracks(exercise, 'duration', 'durationPerSide') ? 'timeOnly' : 'repsOnly';
}

/** Worked one limb at a time. The weight metrics "per side" mean plates on each end or a weight in each hand. */
export const isPerSide = (exercise: Exercise) => tracks(exercise, 'repsPerSide', 'durationPerSide', 'distanceShortPerSide');
/** Its weights are the help given, and stored negative. */
export const isAssisted = (exercise: Exercise) => tracks(exercise, 'weightPerSideAssistance');
/** 2 for a weight in each hand. */
export const loadsPerSet = (exercise: Exercise) => (tracks(exercise, 'weightPerSide') && !isPerSide(exercise) ? 2 : undefined);

// Units

/** The user's units for one exercise. `weightUnit` is only the app-wide one until it `isChosen`, and the equipment's label comes before it. */
export type UnitPreference = { weightUnit: WeightUnit; isChosen: boolean; distanceUnit: 'meters' | 'miles' };

/** A profile from before distance had a unit of its own follows its length unit. */
export function defaultUnits({ submittedWeightUnitPreference, submittedDistanceUnitPreference, submittedLengthUnitPreference }: User): UnitPreference {
  const isMiles = submittedDistanceUnitPreference ? submittedDistanceUnitPreference === 'miles' : submittedLengthUnitPreference === 'inches';
  return { weightUnit: submittedWeightUnitPreference === 'pounds' ? 'pounds' : 'kilograms', isChosen: false, distanceUnit: isMiles ? 'miles' : 'meters' };
}

// A gym's equipment as weights

const thousandths = (value: number) => roundHalfAway(value * 1000) / 1000;
const convert = (value: number, from: WeightUnit, to: WeightUnit) => thousandths(weightBetween(value, from, to));
const distinct = (values: readonly number[]) => [...new Set(values.map(thousandths))].sort((a, b) => a - b);

/** A gym can hold several of one type; the first that is switched on is used. */
const switchedOn = <T extends { typeId: string; isActive: boolean }>(items: readonly T[], id: string) => items.find((item) => item.typeId === id && item.isActive);
const active = <T extends { isActive: boolean }>(entries: readonly T[]) => entries.filter(({ isActive }) => isActive);

const plateCarriers: readonly EquipmentKind[] = ['loadableBar', 'plateLoadedMachine', 'loadableAccessoryEquipment'];

const isPlates = ({ kind, id }: EquipmentRef, gym: GymProfile) =>
  kind === 'freeWeight' && (gym.freeWeights.find(({ typeId }) => typeId === id)?.isPlates ?? id.endsWith('plates'));

/** What carries the load: beside a bar or plate-loaded machine, plates are not a load of their own. */
function loadRefs(refs: readonly EquipmentRef[], gym: GymProfile) {
  const carriesPlates = refs.some(({ kind }) => plateCarriers.includes(kind));
  return refs.filter((ref) => !(carriesPlates && isPlates(ref, gym)));
}

/** The gym's plates, lightest first, in `unit` when any are labeled in it. Iron and bumpers of one weight add up; one too few for every sleeve is left out. */
export function availablePlates(gym: GymProfile, unit: WeightUnit, sleeves = 2): Plate[] {
  const listed = active(gym.freeWeights).filter((item) => item.isPlates).flatMap(({ range }) => range);
  const isLabeled = listed.some((entry) => entry.unit === unit);
  const usable = active(listed)
    .filter((entry) => !isLabeled || entry.unit === unit)
    .map((entry) => ({ ...entry, weight: convert(entry.availableWeights, entry.unit, unit) }));
  return distinct(usable.map(({ weight }) => weight))
    .map((weight): Plate => {
      const group = usable.filter((entry) => entry.weight === weight);
      const isUnlimited = group.some(({ count }) => count === undefined);
      const count = group.reduce((sum, entry) => sum + (entry.count ?? 0), 0);
      return { weight, perSleeve: isUnlimited ? null : Math.floor(count / Math.max(sleeves, 1)), color: group.find(({ plateColour }) => plateColour)?.plateColour };
    })
    .filter(({ weight, perSleeve }) => weight > 0 && (perSleeve ?? 1) > 0);
}

/** Every sleeve is loaded alike, so the smallest change is one of the smallest plates on each. */
function plateLoaded(base: number, sleeves: number, gym: GymProfile, unit: WeightUnit): WeightStep {
  const plates = availablePlates(gym, unit, sleeves);
  const step = plates[0] ? plates[0].weight * sleeves : unit === 'pounds' ? 5 : 2.5;
  return weightStep({ type: 'increment', step, min: base }, { baseWeight: base, plates, sleeves });
}

/** The weights labeled in `unit` when any are, else all of them converted. */
function listed(weights: readonly { weight: number; unit: WeightUnit }[], unit: WeightUnit): WeightStep | undefined {
  const matching = weights.filter((entry) => entry.unit === unit);
  const chosen = distinct((matching.length > 0 ? matching : weights).map((entry) => convert(entry.weight, entry.unit, unit)));
  return chosen.length > 0 ? weightStep({ type: 'list', weights: chosen }) : undefined;
}

type StackMachine = GymProfile['cableMachines'][number];
type Stack = Pick<StackMachine['ranges'][number], 'minWeight' | 'maxWeight' | 'increment' | 'weights'>;
const maxAddOns = 6;

const lightestPin = ({ minWeight, increment }: Stack) => (minWeight > 0 ? minWeight : increment);

function pinPositions(stack: Stack): number[] {
  if (stack.weights) return distinct(stack.weights.filter((weight) => weight > 0));
  const first = lightestPin(stack);
  if (stack.increment <= 0 || first > stack.maxWeight) return [];
  return distinct(Array.from({ length: Math.floor((stack.maxWeight - first) / stack.increment + 0.001) + 1 }, (_, i) => first + i * stack.increment));
}

/** The stack in `unit` when the machine has one, else its own choice, else the first. */
function stacked(machine: StackMachine | undefined, unit: WeightUnit): WeightStep | undefined {
  const stacks = active(machine?.ranges ?? []);
  const chosen = stacks.find((stack) => stack.unit === unit) ?? stacks.find(({ id }) => id === machine?.defaultRangeId) ?? stacks[0];
  if (!chosen) return undefined;
  const inUnit = (value: number) => convert(value, chosen.unit, unit);
  const stack: Stack = {
    minWeight: inUnit(chosen.minWeight), maxWeight: inUnit(chosen.maxWeight), increment: inUnit(chosen.increment), weights: chosen.weights?.map(inUnit),
  };
  const addOns = chosen.addOns.filter((weight) => weight > 0).slice(0, maxAddOns).map(inUnit);
  if (addOns.length === 0 && !stack.weights) {
    if (stack.increment <= 0) return undefined;
    // The top pin in the stack's own unit, where its grid is exact, and not the stored maximum.
    const top = pinPositions(chosen).at(-1);
    return weightStep({ type: 'increment', step: stack.increment, min: lightestPin(stack), max: top === undefined ? stack.maxWeight : inUnit(top) });
  }
  const pins = pinPositions(stack);
  const extras = addOns.reduce<number[]>((sums, weight) => [...sums, ...sums.map((sum) => sum + weight)], [0]);
  const weights = distinct(pins.flatMap((pin) => extras.map((extra) => pin + extra)));
  return weights.length > 0 ? weightStep({ type: 'list', weights }, { stack: addOns.length > 0 ? { pins, addOns } : null }) : undefined;
}

/** The bar the user chose to load, else the heaviest. */
function barWeight({ baseWeights, chosenBaseWeightId }: GymProfile['loadableBars'][number]) {
  const on = active(baseWeights);
  const kg = (entry: (typeof on)[number]) => weightToKg(entry.baseWeight, entry.unit);
  return on.find(({ id }) => id === chosenBaseWeightId) ?? on.reduce<(typeof on)[number] | undefined>((best, entry) => (best && kg(best) >= kg(entry) ? best : entry), undefined);
}

function stepOf({ kind, id }: EquipmentRef, gym: GymProfile, unit: WeightUnit, barSleeves: number): WeightStep | undefined {
  switch (kind) {
    case 'loadableBar': {
      const bar = switchedOn(gym.loadableBars, id);
      const base = bar && barWeight(bar);
      if (!base) return undefined;
      return plateLoaded(thousandths(convert(base.baseWeight, base.unit, unit) + convert(bar.collarWeight * 2, 'kilograms', unit)), barSleeves, gym, unit);
    }
    case 'plateLoadedMachine': {
      const machine = switchedOn(gym.plateLoadedMachines, id);
      return machine && plateLoaded(convert(machine.baseWeight, machine.unit, unit), machine.sleeves, gym, unit);
    }
    case 'cableMachine':
      return stacked(switchedOn(gym.cableMachines, id), unit);
    case 'pinLoadedMachine':
      return stacked(switchedOn(gym.pinLoadedMachines, id), unit);
    case 'freeWeight':
      return listed(active(switchedOn(gym.freeWeights, id)?.range ?? []).map((entry) => ({ weight: entry.availableWeights, unit: entry.unit })), unit);
    case 'fixedWeightBar':
      return listed(active(switchedOn(gym.fixedWeightBars, id)?.baseWeights ?? []).map((entry) => ({ weight: entry.baseWeight, unit: entry.unit })), unit);
    case 'bands': {
      const kg = (band: { availableResistance: number; unit: WeightUnit }) => convert(band.availableResistance, band.unit, 'kilograms');
      const bands = active(switchedOn(gym.bands, id)?.range ?? []).sort((a, b) => kg(a) - kg(b));
      return bands.length > 0 ? weightStep({ type: 'bands' }, { constrainsWeight: false, bands: bands.map(({ name }) => name) }) : undefined;
    }
    case 'bodyWeight':
      // What is added to the body.
      return weightStep({ type: 'increment', step: unit === 'pounds' ? 2.5 : 1.25, min: 0 }, { constrainsWeight: false });
    default:
      return undefined;
  }
}

/** How a weight on `refs` goes up and down: by the first of them the gym has that isn't a band, with every band beside it. */
export function stepOn(refs: Refs, gym: GymProfile | undefined, unit: WeightUnit): WeightStep {
  if (!gym || !refs) return fallbackWeightStep(unit);
  // A bar in a landmine is loaded on its free end only.
  const barSleeves = refs.some(({ id }) => id.includes('landmine')) ? 1 : 2;
  const steps = loadRefs(refs, gym).flatMap((ref) => stepOf(ref, gym, unit, barSleeves) ?? []);
  const bands = [...new Set(steps.flatMap((step) => step.bands))];
  const load = steps.find(({ kind }) => kind.type !== 'bands');
  if (load) return { ...load, bands };
  return bands.length > 0 ? weightStep({ type: 'bands' }, { constrainsWeight: false, bands }) : fallbackWeightStep(unit);
}

/** The unit the load is labeled in; `undefined` when it comes in both, or has none. */
export function equipmentUnit(refs: Refs, gym: GymProfile | undefined): WeightUnit | undefined {
  if (!gym || !refs) return undefined;
  const plates = () => active(gym.freeWeights).filter((item) => item.isPlates).flatMap(({ range }) => active(range));
  const entries = ({ kind, id }: EquipmentRef): readonly { unit: WeightUnit }[] | undefined => {
    switch (kind) {
      case 'loadableBar':
        return switchedOn(gym.loadableBars, id) && plates();
      case 'plateLoadedMachine':
        return switchedOn(gym.plateLoadedMachines, id) && plates();
      case 'cableMachine':
      case 'pinLoadedMachine': {
        const machine = switchedOn(kind === 'cableMachine' ? gym.cableMachines : gym.pinLoadedMachines, id);
        return machine && active(machine.ranges);
      }
      case 'freeWeight': {
        const item = switchedOn(gym.freeWeights, id);
        return item && active(item.range);
      }
      case 'fixedWeightBar': {
        const bar = switchedOn(gym.fixedWeightBars, id);
        return bar && active(bar.baseWeights);
      }
      default:
        return undefined;
    }
  };
  for (const ref of loadRefs(refs, gym)) {
    if (ref.kind === 'bodyWeight') return undefined;
    const found = entries(ref);
    if (!found) continue;
    const units = new Set(found.map(({ unit }) => unit));
    return units.size === 1 ? [...units][0] : undefined;
  }
  return undefined;
}

// What a session chooses

/** The ways an exercise can be loaded. An old session has none of its own, and takes the library's. */
export function variationsOf({ equipmentVariations, templateId, name }: WorkoutExercise, library: ReadonlyMap<string, Exercise>): WorkoutExercise['equipmentVariations'] {
  if (equipmentVariations.length > 0) return equipmentVariations;
  const named = () => [...library.values()].find((exercise) => exercise.name.toLowerCase() === name.toLowerCase());
  return (library.get(templateId) ?? named())?.equipmentVariations ?? [];
}

/** The equipment an exercise starts on: last time's when that was in this gym and can still be done, else the first this gym can do, else the first. */
export function chooseVariation({ equipmentVariations }: Exercise, { gym, last, lastGymId }: { gym?: GymProfile; last?: WorkoutExercise; lastGymId?: string }): string | undefined {
  const canDo = ({ resistanceEquipment, supportEquipment }: Exercise['equipmentVariations'][number]) =>
    !gym || [...resistanceEquipment, ...supportEquipment].every((ref) => hasEquipment(gym, ref));
  const usedId = last && lastGymId === gym?.id ? activeVariation(last)?.id : undefined;
  const used = equipmentVariations.find(({ id }) => id === usedId);
  if (used && canDo(used)) return used.id;
  return (equipmentVariations.find(canDo) ?? equipmentVariations[0])?.id;
}

/** The unit the user chose for the exercise, else the one on the equipment, else the app-wide one. */
export const weightUnitFor = (units: UnitPreference, refs: Refs, gym: GymProfile | undefined): WeightUnit =>
  units.isChosen ? units.weightUnit : (equipmentUnit(refs, gym) ?? units.weightUnit);

/** A plate-loaded machine's own weight, when the gym has it left out of what is entered. */
export function machineBaseKg(refs: Refs, gym: GymProfile | undefined): number | undefined {
  if (!gym || !refs) return undefined;
  for (const { kind, id } of refs) {
    const machine = kind === 'plateLoadedMachine' ? switchedOn(gym.plateLoadedMachines, id) : undefined;
    if (machine) return machine.excludesBaseFromLoad && machine.baseWeight > 0 ? weightToKg(machine.baseWeight, machine.unit) : undefined;
  }
  return undefined;
}

/** How an exercise's weight goes up and down, mirrored below zero when it is assistance. */
export function exerciseStep(refs: Refs, exercise: Exercise | undefined, gym: GymProfile | undefined, unit: WeightUnit): WeightStep {
  const step = stepOn(refs, gym, unit);
  return exercise && isAssisted(exercise) ? assistedWeightStep(step, exercise.isBodyweight) : step;
}

/** What an exercise may weigh, for a figure the app works out. */
export const roundingFor = (refs: Refs, exercise: Exercise | undefined, gym: GymProfile | undefined, unit: WeightUnit | undefined): WeightRounding =>
  weightRounding({
    step: exerciseStep(refs ?? exercise?.equipmentVariations[0]?.resistanceEquipment, exercise, gym, unit ?? 'kilograms'),
    unit: unit ?? 'kilograms',
    preferredUnit: unit,
  });

/** The machine's own weight goes on every set still to log; a logged one keeps what it was logged with. */
export const withMachineBase = (exercise: WorkoutExercise): WorkoutExercise => ({
  ...exercise,
  sets: exercise.sets.map((set) => (set.completedAt ? set : { ...set, machineBaseKg: exercise.machineBaseKg })),
});
