import mesocycleCatalogue from '@contracts/catalogue/PrebuiltMesocycles.json';
import workoutCatalogue from '@contracts/catalogue/PrebuiltWorkouts.json';

import { type Mesocycle, type WorkoutTemplate, deloadType } from '@/models/training';

import { systemExercises } from './exercises';

/** The workouts and mesocycles that come with the app (`prebuilt_catalogue.dart`). */

const authorId = 'official';

function readWorkouts(): WorkoutTemplate[] {
  const byId = new Map(systemExercises().map((exercise) => [exercise.id, exercise]));
  return workoutCatalogue.workouts.flatMap(({ workoutId, name, description, exerciseIds }) => {
    const exercises = exerciseIds.flatMap((id) => byId.get(id) ?? []);
    const [first] = exercises;
    if (!first) return [];
    return {
      workoutId,
      authorId,
      name,
      description,
      dateCreated: first.dateCreated,
      dateModified: first.dateCreated,
      exercises: exercises.map((exercise, index) => {
        const id = `${workoutId}_${index + 1}`;
        return {
          id,
          exercise,
          setTargets: [{ id: `${id}_set_1`, setNumber: 1, minReps: 8, maxReps: 12, setType: 'standard' as const }],
          setRestTimers: false,
          substituteExerciseIds: [],
          setTargetsByMicrocycle: [],
        };
      }),
    };
  });
}

/** One with a day that isn't in the catalogue is left out. */
function readMesocycles(): Mesocycle[] {
  const byId = new Map(prebuiltWorkouts().map((workout) => [workout.workoutId, workout]));
  return mesocycleCatalogue.mesocycles.flatMap(({ mesocycleId, days, deload, ...rest }) => {
    const workouts = days.flatMap((day) => byId.get(day) ?? []);
    const [first] = workouts;
    if (!first || workouts.length < days.filter((day) => day !== 'rest').length) return [];
    const dates = { dateCreated: first.dateCreated, dateModified: first.dateCreated };
    return {
      ...rest,
      ...dates,
      id: mesocycleId,
      authorId,
      deload: deloadType.decode(deload),
      // Stored with the mesocycle once it is started, so the name is not translated here.
      workoutTemplates: days.map((day, index) => byId.get(day) ?? { workoutId: `${mesocycleId}-rest-${index}`, authorId, name: 'Rest Day', exercises: [], ...dates }),
    };
  });
}

let workouts: WorkoutTemplate[] | undefined;
let mesocycles: Mesocycle[] | undefined;
/** Read once, when first needed. */
export const prebuiltWorkouts = () => (workouts ??= readWorkouts());
export const prebuiltMesocycles = () => (mesocycles ??= readMesocycles());
