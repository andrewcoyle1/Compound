import catalogue from '@contracts/catalogue/PrebuiltExercises.json';
import type { MuscleGroups } from '@maths';

import { t } from '@/l10n';
import { search } from '@/search';
import { type Exercise, type Muscle, exercise } from '@/models/training';

let system: Exercise[] | undefined;
/** The exercises that come with the app. Read once, when first needed. */
export const systemExercises = (): Exercise[] => (system ??= catalogue.exercises.map((stored) => exercise.decode(stored)));

/** The user's exercises and the app's, by name. The user's copy of one stands in for the app's. */
export function exerciseLibrary(own: readonly Exercise[]): Exercise[] {
  const byId = new Map([...systemExercises(), ...own].map((one) => [one.id, one]));
  return [...byId.values()].sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }));
}

/** The muscles each exercise trains, by its id. */
export const muscleTargets = (library: readonly Exercise[]): Record<string, MuscleGroups> =>
  Object.fromEntries(library.map(({ id, muscleGroups }) => [id, muscleGroups]));

/** "Upper Back" */
export const muscleName = (muscle: Muscle): string => t(`muscle${muscle[0]!.toUpperCase()}${muscle.slice(1)}` as `muscle${Capitalize<Muscle>}`);

/** The exercises whose name, other names, muscles or description match, best first. */
export const findExercises = (exercises: readonly Exercise[], query: string) =>
  search(exercises, query, ({ name, alternateNames, muscleGroups, description }) => [
    [name],
    alternateNames,
    (Object.keys(muscleGroups) as Muscle[]).map(muscleName),
    [description],
  ]);
