/** How a set's weight goes on a bar or a plate-loaded machine (`plate_calculator_cubit.dart`). */
import { type PlateLoading, type WeightStep, type WeightUnit, loadPlates, plateLoading, roundHalfAway, weightFromKg } from '@maths';

import { type Bar, barChoices, chosenBar } from '@/features/gyms/loading';
import type { GymProfile } from '@/models/gym';
import type { EquipmentRef, WorkoutExercise, WorkoutSet } from '@/models/training';

import { stepOn } from './load';
import { type Surroundings, loadingOf } from './model';

const thousandths = (value: number) => roundHalfAway(value * 1000) / 1000;

/** A set's weight in a unit, a machine's own weight included. */
export const totalIn = ({ weightKg }: WorkoutSet, unit: WeightUnit) => (weightKg === undefined ? undefined : thousandths(weightFromKg(weightKg, unit)));

/** The nearest weights either side that the plates make, when they can't make `total`. */
export function nearestLoads({ baseWeight: bar, plates, sleeves }: WeightStep, total: number | undefined): number[] {
  if (bar === null || total === undefined) return [];
  const load = loadPlates({ total, bar, plates, sleeves });
  return load.loadable ? [] : [load.below, load.above].filter((value) => value !== null);
}

/** What the plate calculator opens on. Weights are in `unit`. */
export type PlateSetup = {
  /** All the exercise is loaded with, so a bar in a landmine keeps its one loaded end. */
  refs: readonly EquipmentRef[];
  /** The bar or machine among them. */
  carrier: EquipmentRef;
  unit: WeightUnit;
  total?: number;
  /** A machine's own weight, where it is left out of what a set shows. */
  machineBase: number;
};

/** Nothing without a gym, or when the exercise isn't loaded with plates. */
export function plateSetup(exercise: WorkoutExercise, set: WorkoutSet, surroundings: Surroundings): PlateSetup | undefined {
  const { gym } = surroundings;
  const { refs, unit } = loadingOf(exercise, surroundings);
  const carrier = gym && refs?.find((ref) => stepOn([ref], gym, unit).baseWeight !== null);
  if (!refs || !carrier) return undefined;
  return { refs, carrier, unit, total: totalIn(set, unit), machineBase: weightFromKg(set.machineBaseKg ?? 0, unit) };
}

export type PlatePlan = {
  step: WeightStep;
  /** The set's weight as the set shows it. */
  load?: number;
  /** Missing when these plates can't make the weight. */
  loading?: PlateLoading;
  nearest: number[];
  /** None on a machine, whose own weight is fixed. */
  bars: Bar[];
  bar?: Bar;
};

/** How the weight goes on with the bars and plates of `gym`. */
export function platePlan({ refs, carrier, unit, total, machineBase }: PlateSetup, gym: GymProfile): PlatePlan {
  const step = stepOn(refs, gym, unit);
  const isBar = carrier.kind === 'loadableBar';
  return {
    step,
    load: total === undefined ? undefined : thousandths(total - machineBase),
    loading: plateLoading(step, total ?? null) ?? undefined,
    nearest: nearestLoads(step, total),
    bars: isBar ? barChoices(gym, carrier.id) : [],
    bar: isBar ? chosenBar(gym, carrier.id) : undefined,
  };
}
