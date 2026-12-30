import { roundHalfAway } from './numbers.ts';
import type { WeightUnit } from './training.ts';

// What a weight is allowed to be: unit conversion, the plate calculator, how an exercise's weight steps
// and the rule progression rounds by. Every weight here is in the display unit unless it says kg.

const POUNDS_PER_KG = 2.20462;
/** Stored kg to pounds and back is never exactly the number typed. */
export const WEIGHT_EPSILON = 0.001;

export const weightFromKg = (kg: number, unit: WeightUnit): number => (unit === 'pounds' ? kg * POUNDS_PER_KG : kg);
export const weightToKg = (value: number, unit: WeightUnit): number => (unit === 'pounds' ? value / POUNDS_PER_KG : value);
export const weightBetween = (value: number, from: WeightUnit, into: WeightUnit): number =>
  from === into ? value : weightFromKg(weightToKg(value, from), into);

const thousandths = (value: number): number => roundHalfAway(value * 1000) / 1000;
const sum = (values: readonly number[]): number => values.reduce((a, b) => a + b, 0);

// MARK: - Plates

/** One weight of plate a gym has; without `perSleeve`, as many as needed. `color` is the gym's hex. */
export type Plate = { weight: number; perSleeve?: number | null; color?: string | null };

/**
 * One sleeve's plates, heaviest first (none is the bare bar), or, when the total cannot be made, the
 * closest totals that can.
 */
export type PlateLoad = { loadable: true; perSide: number[] } | { loadable: false; below: number | null; above: number | null };

type PlateInput = { total: number; bar: number; plates: readonly Plate[]; sleeves?: number };

/**
 * The plates for one sleeve, the same on each: greedy from the heaviest when that works, otherwise any
 * combination the plates and their counts allow. Everything shares a unit.
 */
export function loadPlates({ total, bar, plates, sleeves = 2 }: PlateInput): PlateLoad {
  const sleeveCount = Math.max(sleeves, 1);
  const usable = plates.filter((plate) => plate.weight > 0 && (plate.perSleeve ?? 1) > 0).sort((a, b) => b.weight - a.weight);
  const target = (total - bar) / sleeveCount;
  if (Math.abs(target) < WEIGHT_EPSILON) return { loadable: true, perSide: [] };
  if (target <= 0) return { loadable: false, below: null, above: bar };
  const heaviest = usable[0];
  if (!heaviest) return { loadable: false, below: null, above: null };
  const greedy = greedyPlates(target, usable);
  if (greedy) return { loadable: true, perSide: greedy };

  const sums = reachableSums(usable, target + heaviest.weight);
  const wanted = Math.round(target * 1000);
  if (Math.abs(wanted - target * 1000) < WEIGHT_EPSILON * 1000 && sums.isReachable(wanted)) {
    return { loadable: true, perSide: sums.plates(wanted) };
  }
  const toTotal = (side: number | null) => (side == null ? null : thousandths(bar + (side / 1000) * sleeveCount));
  return { loadable: false, below: toTotal(sums.atMost(Math.floor(target * 1000))), above: toTotal(sums.atLeast(Math.ceil(target * 1000))) };
}

/** `total` if the bar can carry it, else the closer loadable total, the lighter on a tie; `total` when nothing is. */
export function nearestLoadable(input: PlateInput): number {
  const load = loadPlates(input);
  if (load.loadable) return input.total;
  const { below, above } = load;
  if (below != null && above != null) return above - input.total < input.total - below ? above : below;
  return below ?? above ?? input.total;
}

function greedyPlates(target: number, heaviestFirst: readonly Plate[]): number[] | null {
  let remaining = target;
  const loaded: number[] = [];
  for (const { weight, perSleeve } of heaviestFirst) {
    for (let used = 0; remaining + WEIGHT_EPSILON >= weight && used < (perSleeve ?? Infinity); used++) {
      loaded.push(weight);
      remaining -= weight;
    }
  }
  return Math.abs(remaining) < WEIGHT_EPSILON ? loaded : null;
}

/**
 * Every weight the plates make on one sleeve up to `limit`, in thousandths: a bounded subset sum where
 * each reachable sum remembers the plate that first reached it. Held to a tonne a sleeve.
 */
function reachableSums(heaviestFirst: readonly Plate[], limit: number) {
  const weights = heaviestFirst.map((plate) => roundHalfAway(plate.weight * 1000));
  const size = Math.min(Math.ceil(limit * 1000), 1_000_000) + 1;
  const UNREACHED = -1;
  const via = new Int32Array(size).fill(UNREACHED);
  via[0] = weights.length;
  heaviestFirst.forEach(({ perSleeve }, plate) => {
    const weight = weights[plate]!;
    if (weight <= 0) return;
    const used = new Int32Array(size);
    for (let total = weight; total < size; total++) {
      if (via[total] === UNREACHED && via[total - weight] !== UNREACHED && used[total - weight]! < (perSleeve ?? Infinity)) {
        via[total] = plate;
        used[total] = used[total - weight]! + 1;
      }
    }
  });
  const isReachable = (total: number) => total < size && via[total] !== UNREACHED;
  return {
    isReachable,
    plates(total: number): number[] {
      const loaded: number[] = [];
      for (let left = total; left > 0; left -= weights[via[left]!]!) loaded.push(weights[via[left]!]! / 1000);
      return loaded.sort((a, b) => b - a);
    },
    /** Zero, the bare bar, is always reachable. */
    atMost(total: number): number {
      let i = Math.min(total, size - 1);
      while (!isReachable(i)) i--;
      return i;
    },
    atLeast(total: number): number | null {
      for (let i = total; i < size; i++) if (isReachable(i)) return i;
      return null;
    },
  };
}

/** How a weight goes on a bar or plate-loaded machine: one sleeve's plates, heaviest first. */
export type PlateLoading = { perSide: number[]; base: number; sleeves: number };

/** The loading of `total` on `step`'s bar, the bare bar when no weight is entered; `null` without a bar or when the plates cannot make it. */
export function plateLoading(step: WeightStep, total: number | null): PlateLoading | null {
  const { baseWeight: base, plates, sleeves } = step;
  if (base == null) return null;
  if (total == null) return { perSide: [], base, sleeves };
  const load = loadPlates({ total, bar: base, plates, sleeves });
  return load.loadable ? { perSide: load.perSide, base, sleeves } : null;
}

/** Each plate with how many of it, heaviest first: 25 ×1, 10 ×2. */
export function plateCounts({ perSide }: Pick<PlateLoading, 'perSide'>): { weight: number; count: number }[] {
  const groups: { weight: number; count: number }[] = [];
  for (const weight of perSide) {
    const last = groups.at(-1);
    if (last && Math.abs(last.weight - weight) < WEIGHT_EPSILON) last.count++;
    else groups.push({ weight, count: 1 });
  }
  return groups;
}

// MARK: - Stacks

/** A weight stack: where the pin can go, ascending, and each add-on as the gym lists them. */
export type PinStack = { pins: readonly number[]; addOns: readonly number[] };

/**
 * The pin and add-ons that make `total`, or `null`. As few add-ons as possible, and among as few the ones
 * listed first, so the answer never changes between two looks: 16 on 7 kg pins with [2, 2] is pin 14 and
 * the first 2.
 */
export function pinBreakdown({ pins, addOns }: PinStack, total: number): { pin: number; addOns: number[] } | null {
  const chosen = (mask: number) => addOns.filter((_, i) => mask & (1 << i));
  const masks = Array.from({ length: 1 << addOns.length }, (_, mask) => mask).sort((a, b) => chosen(a).length - chosen(b).length || a - b);
  for (const mask of masks) {
    const engaged = chosen(mask);
    const pin = pins.find((weight) => Math.abs(weight - (total - sum(engaged))) < WEIGHT_EPSILON);
    if (pin !== undefined) return { pin, addOns: engaged };
  }
  return null;
}

// MARK: - Steps

/** A fixed step on a grid from `min`, only certain weights (ascending), or bands alone. */
export type StepKind =
  | { type: 'increment'; step: number; min: number; max?: number | null }
  | { type: 'list'; weights: readonly number[] }
  | { type: 'bands' };

/** How one exercise's weight moves up and down. */
export type WeightStep = {
  kind: StepKind;
  /** The bar's or machine's own weight. */
  baseWeight: number | null;
  plates: readonly Plate[];
  sleeves: number;
  isAssisted: boolean;
  /** A stack with add-ons, to say how to make a weight. */
  stack: PinStack | null;
  /** Whether the gym's equipment limits what the weight can be. */
  constrainsWeight: boolean;
  bands: readonly string[];
};

export const weightStep = (kind: StepKind, rest: Partial<Omit<WeightStep, 'kind'>> = {}): WeightStep => ({
  kind,
  baseWeight: null,
  plates: [],
  sleeves: 2,
  isAssisted: false,
  stack: null,
  constrainsWeight: true,
  bands: [],
  ...rest,
});

/** No gym or no equipment: the smallest pair of plates a user would add. */
export const fallbackWeightStep = (unit: WeightUnit): WeightStep =>
  weightStep({ type: 'increment', step: unit === 'pounds' ? 5 : 2.5, min: 0 }, { constrainsWeight: false });

const held = (value: number, min: number, max: number | null | undefined): number =>
  Math.min(Math.max(thousandths(value), min), max ?? Infinity);

/** The next weight up from `value`, or the lightest when none is entered; `null` for bands. */
export function nextWeight({ kind, isAssisted }: WeightStep, value: number | null): number | null {
  const from = value ?? (isAssisted ? 0 : null);
  if (kind.type === 'bands') return null;
  if (kind.type === 'list') {
    if (from == null) return kind.weights[0] ?? null;
    return kind.weights.find((weight) => weight > from + WEIGHT_EPSILON) ?? kind.weights.at(-1) ?? null;
  }
  const { step, min, max } = kind;
  return from == null ? min : held(min + (Math.floor((from - min) / step + WEIGHT_EPSILON) + 1) * step, min, max);
}

/** The next weight down from `value`, never below the lightest; `null` for bands. */
export function previousWeight({ kind, isAssisted }: WeightStep, value: number | null): number | null {
  const from = value ?? (isAssisted ? 0 : null);
  if (kind.type === 'bands') return null;
  if (kind.type === 'list') {
    return (from == null ? undefined : kind.weights.findLast((weight) => weight < from - WEIGHT_EPSILON)) ?? kind.weights[0] ?? null;
  }
  const { step, min, max } = kind;
  return from == null ? min : held(min + (Math.ceil((from - min) / step - WEIGHT_EPSILON) - 1) * step, min, max);
}

/** The weight this equipment makes closest to `value`, the lighter on a tie; `value` itself for bands. */
export function nearestWeight({ kind, baseWeight, plates, sleeves }: WeightStep, value: number): number {
  if (baseWeight != null && plates.length > 0) return nearestLoadable({ total: value, bar: baseWeight, plates, sleeves });
  if (kind.type === 'bands') return value;
  if (kind.type === 'list') {
    return kind.weights.reduce<number | null>((best, weight) => (best == null || Math.abs(weight - value) < Math.abs(best - value) ? weight : best), null) ?? value;
  }
  const { step, min, max } = kind;
  const steps = (value - min) / step;
  const lower = Math.floor(steps);
  return held(min + (steps - lower > 0.5 + WEIGHT_EPSILON ? lower + 1 : lower) * step, min, max);
}

/** The smallest change this equipment makes; `null` for bands or a single weight. */
export function smallestStep({ kind }: WeightStep): number | null {
  if (kind.type === 'bands') return null;
  if (kind.type === 'increment') return kind.step;
  const gaps = kind.weights.slice(1).map((weight, i) => weight - kind.weights[i]!).filter((gap) => gap > WEIGHT_EPSILON);
  return gaps.length > 0 ? Math.min(...gaps) : null;
}

/** The same equipment giving assistance: mirrored below zero, and never above it for an exercise that cannot be loaded. */
export function assistedWeightStep(step: WeightStep, bodyweightOnly: boolean): WeightStep {
  const { kind, constrainsWeight, bands } = step;
  if (kind.type === 'bands') return step;
  const rest = { isAssisted: true, constrainsWeight, bands };
  if (kind.type === 'list') {
    const mirrored = new Set([...kind.weights.map((weight) => -weight), 0, ...(bodyweightOnly ? [] : kind.weights)]);
    return weightStep({ type: 'list', weights: [...mirrored].sort((a, b) => a - b) }, rest);
  }
  const positions = kind.max == null ? 200 : Math.floor((kind.max - kind.min) / kind.step + WEIGHT_EPSILON);
  return weightStep({ type: 'increment', step: kind.step, min: -(kind.min + positions * kind.step), max: bodyweightOnly ? 0 : kind.max }, rest);
}

/** The index of the band after (or before) `index`, wrapping round; `null` without bands. */
export function nextBand({ bands }: WeightStep, index: number | null, direction: 'forward' | 'back'): number | null {
  if (bands.length === 0) return null;
  if (index == null) return direction === 'forward' ? 0 : bands.length - 1;
  return (index + (direction === 'forward' ? 1 : -1) + bands.length) % bands.length;
}

// MARK: - The rule progression rounds by

/** What a weight may be, in kg: how it rounds, and the smallest step. */
export type WeightRounding = { round: (kg: number) => number; minimumIncrementKg: number };

/** What the equipment allows, in its `unit`; where it sets no limit, the half kilogram or the pound the user prefers. */
export function weightRounding({ step, unit = 'kilograms', preferredUnit }: {
  step: WeightStep;
  unit?: WeightUnit;
  preferredUnit?: WeightUnit | null;
}): WeightRounding {
  const smallest = smallestStep(step);
  return {
    round(kg) {
      // To the gram first, as the stepper's own figures are.
      if (step.constrainsWeight) return weightToKg(nearestWeight(step, thousandths(weightFromKg(kg, unit))), unit);
      if (preferredUnit == null) return kg;
      if (preferredUnit === 'kilograms') return roundHalfAway(kg * 2) / 2;
      return weightToKg(roundHalfAway(weightFromKg(kg, preferredUnit)), preferredUnit);
    },
    minimumIncrementKg:
      step.constrainsWeight && smallest != null ? weightToKg(smallest, unit) : preferredUnit === 'pounds' ? weightToKg(5, 'pounds') : 2.5,
  };
}
