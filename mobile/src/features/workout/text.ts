/** The tracker's words (`tracker_text.dart`), from the decisions `@maths` makes. */
import {
  type ProgressionReason, type SetProblem, type SetTypeChoice, isSubSet, setNumberLabel, subSetKind, subSetsOf, subSetsRemovedByDeleting, workingSetNumber,
} from '@maths';
import type * as rules from '@maths';

import * as format from '@/format';
import { formatNumber, locale, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSet } from '@/models/training';

import { type DistanceEntry, type EntryUnits, type SetField, clockOf, valueText } from './keypad';
import { rulesExercise, rulesSet } from './rules';
import { loadKg } from './stats';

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
