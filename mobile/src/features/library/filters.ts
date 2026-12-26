/** What narrows the exercise list (`exercise_filters.dart`). */
import type { GymProfile } from '@/models/gym';
import type { EquipmentKind, Exercise, ExerciseType, Laterality } from '@/models/training';

import { hasEquipment } from './equipment';

export type Filters = {
  gymId?: string;
  types: readonly ExerciseType[];
  lateralities: readonly Laterality[];
  resistance: readonly EquipmentKind[];
  support: readonly EquipmentKind[];
  /** The least a 1 to 5 rating may be. */
  rangeOfMotion?: number;
  stability?: number;
  library: 'all' | 'mine' | 'official';
};

export const noFilters: Filters = { types: [], lateralities: [], resistance: [], support: [], library: 'all' };

export const isFiltering = ({ gymId, types, lateralities, resistance, support, rangeOfMotion, stability, library }: Filters) =>
  [types, lateralities, resistance, support].some((chosen) => chosen.length > 0) ||
  [gymId, rangeOfMotion, stability].some((chosen) => chosen !== undefined) ||
  library !== 'all';

/** Whether an exercise passes them all. `gym` is the one `gymId` names. */
export function matches(filters: Filters, exercise: Exercise, gym?: GymProfile): boolean {
  const { types, lateralities, resistance, support, rangeOfMotion = 0, stability = 0, library } = filters;
  const { equipmentVariations: variations } = exercise;
  const allows = <T>(chosen: readonly T[], value: T | undefined) => chosen.length === 0 || (value !== undefined && chosen.includes(value));
  // Variations are alternatives, so one with a chosen kind is enough.
  const uses = (chosen: readonly EquipmentKind[], part: 'resistanceEquipment' | 'supportEquipment') =>
    chosen.length === 0 || variations.some((variation) => variation[part].some(({ kind }) => chosen.includes(kind)));
  return (
    allows(types, exercise.type) &&
    allows(lateralities, exercise.laterality) &&
    uses(resistance, 'resistanceEquipment') &&
    uses(support, 'supportEquipment') &&
    exercise.rangeOfMotion >= rangeOfMotion &&
    exercise.stability >= stability &&
    (library === 'all' || exercise.isSystemExercise === (library === 'official')) &&
    (!gym || canPerform(exercise, gym))
  );
}

/** It needs nothing, or the gym has everything one of its variations needs. */
export const canPerform = ({ equipmentVariations }: Exercise, gym: GymProfile) =>
  equipmentVariations.length === 0 ||
  equipmentVariations.some(({ resistanceEquipment, supportEquipment }) => [...resistanceEquipment, ...supportEquipment].every((ref) => hasEquipment(gym, ref)));
