import { type Exercise, type Slot, type Workout, type WorkoutSet, findSet, workingSetNumber } from './model';

/** The tracker's wording. Strings move to the shared English and Spanish catalog with step 1's strings work. */

export const placeholder = '—';

const locale = 'en-US';
const number = (value: number, digits = 2) => value.toLocaleString(locale, { maximumFractionDigits: digits });

export const weight = (kg: number) => `${number(kg)} kg`;

/** "62.5 kg × 8", or nothing until the set has reps. */
export function figures(set: { weightKg?: number; reps?: number }): string | undefined {
  if (set.reps === undefined) return undefined;
  return set.weightKg ? `${weight(set.weightKg)} × ${set.reps}` : `${set.reps} ${set.reps === 1 ? 'rep' : 'reps'}`;
}

export const setName = (exercise: Exercise, set: WorkoutSet) =>
  set.isWarmup ? 'Warm-up set' : `Set ${workingSetNumber(exercise, set.id)}`;

export const slotTitle = (workout: Workout, slot: Slot): string => {
  switch (slot.kind) {
    case 'log': {
      const found = findSet(workout, slot.setId);
      if (!found) return '';
      const name = found.set.isWarmup ? 'Log warm-up' : `Log set ${workingSetNumber(found.exercise, slot.setId)}`;
      return [name, figures(found.set)].filter(Boolean).join(' · ');
    }
    case 'skipRest':
      return 'Skip Rest';
    case 'next':
      return `Next: ${workout.exercises.find((exercise) => exercise.id === slot.exerciseId)?.name ?? ''}`;
    case 'finish':
      return 'Finish Workout';
  }
};

export const correctionTitle = (exercise: Exercise, set: WorkoutSet) =>
  [exercise.name, setName(exercise, set), figures(set)].filter(Boolean).join(' · ');

/** "Sat, Dec 26" */
export const workoutDate = (at: number) =>
  new Date(at).toLocaleDateString(locale, { weekday: 'short', month: 'short', day: 'numeric' });

/** "2:30" */
export const duration = (seconds: number) => `${Math.floor(seconds / 60)}:${`${Math.round(seconds % 60)}`.padStart(2, '0')}`;
