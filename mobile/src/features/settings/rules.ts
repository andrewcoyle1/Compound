/** What the settings screens read off the stored settings (`workout_settings_rules.dart`, `units_cubit.dart`). */
import { type ExerciseType, defaultRestSeconds, intraSetRestSeconds } from '@maths';

import { type SectionId, isHidden, sections } from '@/features/progress/sections';
import type { Exercise, ExerciseSettings, WorkoutSettings } from '@/models/training';
import type { AnalyticsSettings, User } from '@/models/user';

// MARK: - Units

export type Units = Required<Pick<User, 'submittedWeightUnitPreference' | 'submittedLengthUnitPreference' | 'submittedDistanceUnitPreference'>>;

/** The units chosen, or the ones every screen shows until they are. */
export const unitsOf = ({
  submittedWeightUnitPreference = 'kilograms',
  submittedLengthUnitPreference = 'centimeters',
  submittedDistanceUnitPreference = 'kilometers',
}: User): Units => ({ submittedWeightUnitPreference, submittedLengthUnitPreference, submittedDistanceUnitPreference });

// MARK: - Progress sections

/** One section always stays, so the tab is never empty. */
export const canHide = (id: SectionId, settings: AnalyticsSettings) => isHidden(id, settings) || sections.filter((section) => !isHidden(section.id, settings)).length > 1;

export const withSection = (id: SectionId, isShown: boolean, { hiddenSectionIds }: AnalyticsSettings): string[] =>
  isShown ? hiddenSectionIds.filter((hidden) => hidden !== id) : [...new Set([...hiddenSectionIds, id])];

/** A hidden section this version doesn't know stays hidden. */
export const showingAll = ({ hiddenSectionIds }: AnalyticsSettings): string[] =>
  hiddenSectionIds.filter((hidden) => !sections.some(({ id }) => id === hidden));

// MARK: - Food log

/** The hours that may start or end the day's timeline: it can't end before it starts. */
export const startHours = (endHour: number) => hoursBetween(0, Math.max(0, endHour));
export const endHours = (startHour: number) => hoursBetween(Math.min(23, startHour), 23);
const hoursBetween = (first: number, last: number) => Array.from({ length: last - first + 1 }, (_, index) => first + index);

export const measurements = ['g', 'oz', 'ml', 'cup', 'tbsp', 'tsp', 'serving', 'kcal', 'kJ'];

export const toggled = <T>(list: readonly T[], item: T): T[] => (list.includes(item) ? list.filter((one) => one !== item) : [...list, item]);

// MARK: - Workouts

export const amrapTargets = { min: 8, max: 20 } as const;
const defaultAmrapCeiling = 12;
/** Older builds stored the largest 64-bit integer for "never adds weight". */
const legacyNever = 2 ** 63;

export const amrapCeiling = ({ amrapAddsWeightAtTarget: target }: WorkoutSettings) =>
  target === undefined || target >= legacyNever ? defaultAmrapCeiling : target;

export const addsWeightAtCeiling = ({ amrapAddsWeight, amrapAddsWeightAtTarget: target = 0 }: WorkoutSettings) => amrapAddsWeight ?? target < legacyNever;

/** A set whose pieces have a rest between them, where it is stored and what is offered. */
export const intraSetRests = [
  { kind: 'myo', field: 'intraSetRestMyoSeconds', options: [10, 15, 20] },
  { kind: 'restPause', field: 'intraSetRestPauseSeconds', options: [15, 20, 30] },
  { kind: 'cluster', field: 'intraSetRestClusterSeconds', options: [10, 15, 20] },
] as const;

export const intraSetRest = (kind: (typeof intraSetRests)[number]['kind'], settings: WorkoutSettings): number =>
  intraSetRestSeconds(kind, {
    intraSetRestSeconds: settings.intraSetRestSeconds ?? null,
    intraSetRestMyoSeconds: settings.intraSetRestMyoSeconds ?? null,
    intraSetRestPauseSeconds: settings.intraSetRestPauseSeconds ?? null,
    intraSetRestClusterSeconds: settings.intraSetRestClusterSeconds ?? null,
  })!;

export const restScalings = ['warmUpRestScaling', 'betweenExercisesRestScaling', 'sideSetRestScaling'] as const;
export const restScalingOptions = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2];
export const supersetRests = [undefined, 15, 30] as const;

/** `options` with the stored value among them, so a menu always shows what is set. */
export const including = (options: readonly number[], value: number): number[] => [...new Set([...options, value])].sort((a, b) => a - b);

/** The rest after a moderate set of this type: the user's, or the type's own. */
export const restFor = (type: ExerciseType, { restDurationsByExerciseType }: WorkoutSettings): number =>
  restDurationsByExerciseType[type] ?? defaultRestSeconds(type);

export type ExerciseTimer = { id: string; name: string; seconds: number };

/** The exercises with a rest of their own, by name. One whose exercise is gone is left out. */
export function exerciseTimers(settings: readonly ExerciseSettings[], library: readonly Exercise[]): ExerciseTimer[] {
  const names = new Map(library.map(({ id, name }) => [id, name]));
  return settings
    .flatMap(({ id, restDurationOverride: seconds }) => {
      const name = names.get(id);
      return seconds !== undefined && name !== undefined ? [{ id, name, seconds }] : [];
    })
    .sort((a, b) => a.name.localeCompare(b.name));
}
