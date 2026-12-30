/** The tracker's words (`tracker_text.dart`), from the decisions `@maths` makes. */
import {
  type PlateLoading, type ProgressionReason, type SetProblem, type SetTypeChoice, type WeightStep, isSubSet, pinBreakdown, plateCounts, setNumberLabel, subSetKind, subSetsOf, subSetsRemovedByDeleting, workingSetNumber,
} from '@maths';
import type * as rules from '@maths';

import { equipmentName, hasEquipment } from '@/features/library/equipment';
import * as format from '@/format';
import { formatNumber, locale, t } from '@/l10n';
import type { GymProfile } from '@/models/gym';
import type { EquipmentRef, WorkoutExercise, WorkoutSet } from '@/models/training';

import { type DistanceEntry, type EntryUnits, type SetField, clockOf, valueText } from './keypad';
import { type Surroundings, type Tracker, currentExercise, loadingOf } from './model';
import { rulesExercise, rulesSet } from './rules';
import { loadKg } from './stats';

type Variation = WorkoutExercise['equipmentVariations'][number];
type Units = Pick<EntryUnits, 'weight' | 'distance'>;

const milesPerMeter = 0.000621371;
export const distanceSymbol = (unit: DistanceEntry) => (unit === 'miles' ? 'mi' : 'm');
const distanceText = (meters: number, unit: DistanceEntry) => `${formatNumber(unit === 'miles' ? meters * milesPerMeter : meters, 2)} ${distanceSymbol(unit)}`;

/** "100 kg × 8", "12 reps", "1:30", "400 m · 1:30", or nothing until the set holds its figures. */
export function figures(set: WorkoutSet, mode: rules.TrackingMode, units: Units): string | undefined {
  const { reps, durationSec, distanceMeters } = set;
  const time = durationSec === undefined ? undefined : format.duration(durationSec);
  switch (mode) {
    case 'weightReps': {
      if (reps === undefined) return undefined;
      const load = loadKg(set);
      return load ? `${format.weight(load, units.weight, 2)} × ${formatNumber(reps)}` : t('repCount', { count: reps });
    }
    case 'repsOnly':
      return reps === undefined ? undefined : t('repCount', { count: reps });
    case 'timeOnly':
      return time;
    case 'distanceTime':
      return distanceMeters === undefined || time === undefined ? undefined : `${distanceText(distanceMeters, units.distance)} · ${time}`;
  }
}

// Sets

/** A set's place in its table: "W", "2", "1L", or "↳" for a drop or mini-set. */
export function badge(set: WorkoutSet, exercise: WorkoutExercise): string {
  if (set.isWarmup) return t('trackerWarmupBadge');
  return set.parentSetId ? '↳' : setNumberLabel(rulesSet(set), rulesExercise(exercise));
}

export const setTypeName = (choice: SetTypeChoice): string =>
  t(
    ({
      warmup: 'trackerSetTypeWarmup', standard: 'trackerSetTypeStandard', drop: 'trackerSetTypeDrop', amrap: 'trackerSetTypeAmrap', myo: 'trackerSetTypeMyo',
      restPause: 'trackerSetTypeRestPause', cluster: 'trackerSetTypeCluster', partials: 'trackerSetTypePartials', stretch: 'trackerSetTypeStretch', hold: 'trackerSetTypeHold',
    } as const)[choice],
  );

/** "Drop", "Partials" or "Mini" on a sub-row, and "Failure 8+" on a set to failure. */
export function kindChip(set: WorkoutSet): string | undefined {
  const own = rulesSet(set);
  switch (subSetKind(own)) {
    case 'drop':
      return t('trackerChipDrop');
    case 'mini':
      if (own.kind === 'partials') return t('setKindPartials');
      if (own.kind === 'stretch') return t('setKindStretch');
      return t(own.kind === 'hold' ? 'setKindHold' : 'trackerChipMini');
    case null:
      if (own.kind !== 'amrap' || set.isWarmup) return undefined;
      return set.targetReps === undefined ? t('trackerChipFailure') : t('trackerChipFailureTarget', { target: formatNumber(set.targetReps) });
  }
}

/** A set to failure shows the plan's target, "8+", until its reps are in. */
export function targetPlaceholder(set: WorkoutSet): string | undefined {
  const own = rulesSet(set);
  const isOpen = own.kind === 'amrap' && !isSubSet(own) && !set.isWarmup && set.reps === undefined;
  return isOpen && set.targetReps !== undefined ? `${formatNumber(set.targetReps)}+` : undefined;
}

/** "Set 2" or "Warm-up set" */
export const setName = (set: WorkoutSet, number: string) => (set.isWarmup ? t('trackerWarmupSetName') : t('trackerSetName', { number }));

export function deleteTitle(set: WorkoutSet): string {
  const own = rulesSet(set);
  switch (subSetKind(own)) {
    case 'drop':
      return t('trackerDeleteDropSet');
    case 'mini':
      if (own.kind === 'partials') return t('trackerDeletePartials');
      if (own.kind === 'stretch') return t('trackerDeleteStretch');
      return t(own.kind === 'hold' ? 'trackerDeleteHold' : 'trackerDeleteMiniSet');
    case null:
      return t('trackerDeleteSet');
  }
}

/** "This also deletes its 2 drop sets.", or nothing when it takes none. */
export function subSetsDeleted(set: WorkoutSet, { sets }: WorkoutExercise): string | undefined {
  const { drops, minis } = subSetsRemovedByDeleting(set.id, sets.map(rulesSet));
  if (drops > 0 && minis > 0) return t('trackerDeleteAlsoBoth', { count: drops + minis });
  if (drops > 0) return t('trackerDeleteAlsoDrops', { count: drops });
  return minis > 0 ? t('trackerDeleteAlsoMinis', { count: minis }) : undefined;
}

export const problemText = (problem: SetProblem) =>
  t(
    ({ noReps: 'trackerProblemNoReps', noTime: 'trackerProblemNoTime', negativeWeight: 'trackerProblemNegativeWeight', noDistance: 'trackerProblemNoDistance' } as const)[problem],
  );

/** "Log set 2 · 100 kg × 8". `number` is the set's label on a superset's card. */
export function logTitle(set: WorkoutSet, exercise: WorkoutExercise, units: Units, number = badge(set, exercise)): string {
  const isDrop = set.parentSetId !== undefined && set.kind === 'drop';
  const isToFailure = set.parentSetId === undefined && set.kind === 'amrap';
  const name = set.isWarmup
    ? t('trackerLogWarmup')
    : isDrop
      ? t('trackerLogDrop')
      : isToFailure
        ? t('trackerLogFailure')
        : t('trackerLogSet', { number });
  return [name, figures(set, exercise.trackingMode, units)].filter(Boolean).join(' · ');
}

/** "Next: Barbell Row, 80 kg × 8", for the end of a rest seen outside the app. */
export function nextSetText(tracker: Tracker, surroundings: Surroundings): string {
  const exercise = currentExercise(tracker);
  const set = exercise?.sets.find(({ completedAt }) => !completedAt);
  if (!exercise || !set) return t('notifRestOverFallback');
  const target = figures(set, exercise.trackingMode, loadingOf(exercise, surroundings).units);
  return target ? t('notifRestOverNextTarget', { name: exercise.name, target }) : t('notifRestOverNext', { name: exercise.name });
}

// Fields

const decimalSeparator = formatNumber(1.5, 1).replace(/\d/g, '');

/** What a field shows: the keypad's own text while it is typed into, else the set's value. */
export function fieldText(field: SetField, set: WorkoutSet, units: EntryUnits, typed?: string): string {
  const text = typed ?? valueText(field, set, units);
  if (text === '') return '';
  return field === 'duration' ? clockOf(text) : text.replace('.', decimalSeparator).replace('-', '−');
}
export const decimalKey = decimalSeparator;

export const fieldName = (field: SetField) =>
  t(({ weight: 'keypadFieldWeight', reps: 'keypadFieldReps', distance: 'keypadFieldDistance', duration: 'keypadFieldTime' } as const)[field]);

// Loading

/** "1 × 25 · 2 × 10" */
export const platesText = (loading: PlateLoading) => plateCounts(loading).map(({ weight, count }) => `${formatNumber(count)} × ${formatNumber(weight, 2)}`).join(' · ');

/** "25 kg on each side + 20 kg bar = 70 kg", or "Empty bar = 20 kg". */
export function loadingSum({ perSide, base, sleeves }: PlateLoading, unit: rules.WeightUnit): string {
  const plates = perSide.reduce((sum, weight) => sum + weight, 0);
  const total = format.amountIn(base + plates * sleeves, unit);
  if (perSide.length === 0) return t('plateEquationEmpty', { total });
  return t(sleeves === 1 ? 'plateEquationSingle' : 'plateEquationBar', { plates: format.amountIn(plates, unit), base: format.amountIn(base, unit), total });
}

/** "Not loadable: 67.5 or 72.5 kg", the nearest either side. */
export function notLoadableText(nearest: readonly number[], unit: rules.WeightUnit): string {
  const [first, second] = nearest.map((value) => formatNumber(value, 2));
  if (first === undefined) return t('plateNotLoadablePlates');
  return t('plateNotLoadableOptions', { weights: second === undefined ? first : t('plateOr', { first, second }), unit: format.weightSymbol(unit) });
}

const madeId = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

/** What a variation is loaded with and braced by, and whether `gym` lacks any of it. */
export function variationText({ resistanceEquipment, supportEquipment }: Variation, { gyms, gym }: { gyms: readonly GymProfile[]; gym?: GymProfile }): string | undefined {
  // A machine the user made and then deleted has only an id to go by.
  const name = (ref: EquipmentRef) => equipmentName(ref, gyms) ?? (madeId.test(ref.id) ? t('removedEquipment') : ref.id);
  const names = (refs: readonly EquipmentRef[]) => refs.map(name).join(', ');
  const lines = [
    resistanceEquipment.length > 0 && t('equipmentResistance', { names: names(resistanceEquipment) }),
    supportEquipment.length > 0 && t('equipmentSupport', { names: names(supportEquipment) }),
    gym && ![...resistanceEquipment, ...supportEquipment].every((ref) => hasEquipment(gym, ref)) && t('equipmentNotInGym'),
  ].filter(Boolean);
  return lines.join('\n') || undefined;
}

/** "Pin 14 + 2 kg" on a stack with add-ons. */
export function stackText({ stack }: WeightStep, total: number | undefined, weightUnit: rules.WeightUnit): string | undefined {
  const made = stack && total !== undefined ? pinBreakdown(stack, total) : null;
  if (!made) return undefined;
  const unit = format.weightSymbol(weightUnit);
  const pin = formatNumber(made.pin, 2);
  if (made.addOns.length === 0) return t('stackPin', { pin, unit });
  return t('stackPinAddOns', { pin, addOns: made.addOns.map((weight) => formatNumber(weight, 2)).join(' + '), unit });
}

// The progression note

/** "+2.5 kg", "−5 lb" */
const signedWeight = (kilograms: number, unit: rules.WeightUnit) => `${kilograms < 0 ? '−' : '+'}${format.weight(Math.abs(kilograms), unit, 2)}`;

/** "+2.5 kg today. You hit 5 reps on every working set last time." */
export function reasonText(reason: ProgressionReason, unit: rules.WeightUnit): string {
  if (reason.rationale === 'addReps') return t('trackerReasonAddReps', { reps: t('repCount', { count: reason.addedReps }) });
  const change = signedWeight(reason.changeKg, unit);
  if (reason.rationale === 'deload') return t('trackerReasonDeload', { change });
  return reason.lastMinReps === null ? t('trackerReasonChange', { change }) : t('trackerReasonProgress', { change, reps: t('repCount', { count: reason.lastMinReps }) });
}

/** "80", "80 and 64", "80, 64, and 50" */
function listed(items: readonly string[]): string {
  const [first = '', second] = items;
  if (second === undefined) return first;
  if (items.length === 2) return t('trackerListAndTwo', { first, second });
  return t('trackerListAndMany', { head: items.slice(0, -1).join(', '), last: items.at(-1)! });
}

/**
 * The plan's drops, mini-sets and sets to failure, until a working set is logged: "Set 3 is a drop set from
 * your plan: 100 × 8, then 80 and 64 to failure, no rest between."
 */
export function planSummary(exercise: WorkoutExercise, unit: rules.WeightUnit): string | undefined {
  if (exercise.sets.some(({ isWarmup, completedAt }) => !isWarmup && completedAt)) return undefined;
  const inRules = rulesExercise(exercise);
  const plain = (set: WorkoutSet) => {
    const load = loadKg(set);
    return exercise.trackingMode === 'weightReps' && load ? formatNumber(format.inUnit(load, unit), 1) : undefined;
  };
  const planned = (set: WorkoutSet) => {
    const weight = plain(set);
    if (set.reps === undefined) return weight ?? format.placeholder;
    return weight ? `${weight} × ${formatNumber(set.reps)}` : t('repCount', { count: set.reps });
  };

  // A left and right pair is one set: its left row speaks for it.
  const own = exercise.sets.filter(({ isWarmup, parentSetId, side }) => !isWarmup && !parentSetId && side !== 'right');
  const sentences = own.flatMap((set) => {
    const number = workingSetNumber(rulesSet(set), inRules);
    if (set.kind === 'amrap' && set.targetReps !== undefined) return t('trackerPlanFailure', { number, target: set.targetReps });
    const pieceIds = subSetsOf(set.id, inRules.sets).filter(({ side }) => side === (set.side ?? null)).map(({ id }) => id);
    const pieces = exercise.sets.filter(({ id }) => pieceIds.includes(id));
    const drops = pieces.filter(({ kind }) => kind === 'drop');
    const first = planned(set);
    if (drops[0]) {
      const weights = listed(drops.map((drop) => plain(drop) ?? format.placeholder));
      const { reps } = drops[0];
      return reps === undefined ? t('trackerPlanDropFailure', { number, first, weights }) : t('trackerPlanDropReps', { number, first, weights, reps });
    }
    // Mini-sets are stored plain; partials, a stretch or a hold are not.
    const minis = pieces.filter((piece) => rulesSet(piece).kind === 'standard').length;
    if (minis === 0) return [];
    const kind = set.kind === 'myo' ? t('trackerMyoReps') : setTypeName(rulesSet(set).kind);
    return t('trackerPlanMinis', { number, kind, first, count: t('trackerMiniSetCount', { count: minis }) });
  });
  return sentences.length > 0 ? sentences.join(' ') : undefined;
}

// The workout

/** "Sat, Dec 26" */
export const workoutDate = (at: Date) => at.toLocaleDateString(locale, { weekday: 'short', month: 'short', day: 'numeric' });
