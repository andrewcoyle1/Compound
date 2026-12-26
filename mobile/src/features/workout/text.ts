import { formatNumber, locale, t } from '@/l10n';

import { type Exercise, type Slot, type Workout, type WorkoutSet, findSet, workingSetNumber } from './model';

export const placeholder = '—';


export const weight = (kg: number) => t('unitKilogramsShort', { value: formatNumber(kg, 2) });

/** "62.5 kg × 8", or nothing until the set has reps. */
export function figures(set: { weightKg?: number; reps?: number }): string | undefined {
  if (set.reps === undefined) return undefined;
  return set.weightKg ? `${weight(set.weightKg)} × ${set.reps}` : t('repCount', { count: set.reps });
}

export const setName = (exercise: Exercise, set: WorkoutSet) =>
  set.isWarmup ? t('trackerWarmupSetName') : t('trackerSetName', { number: `${workingSetNumber(exercise, set.id)}` });

export const slotTitle = (workout: Workout, slot: Slot): string => {
  switch (slot.kind) {
    case 'log': {
      const found = findSet(workout, slot.setId);
      if (!found) return '';
      const name = found.set.isWarmup ? t('trackerLogWarmup') : t('trackerLogSet', { number: `${workingSetNumber(found.exercise, slot.setId)}` });
      return [name, figures(found.set)].filter(Boolean).join(' · ');
    }
    case 'skipRest':
      return t('trackerSkipRest');
    case 'next':
      return t('trackerNext', { name: workout.exercises.find((exercise) => exercise.id === slot.exerciseId)?.name ?? '' });
    case 'finish':
      return t('trackerFinishTitle');
  }
};

export const correctionTitle = (exercise: Exercise, set: WorkoutSet) =>
  [exercise.name, setName(exercise, set), figures(set)].filter(Boolean).join(' · ');

/** "Sat, Dec 26" */
export const workoutDate = (at: number) =>
  new Date(at).toLocaleDateString(locale, { weekday: 'short', month: 'short', day: 'numeric' });

/** "2:30" */
export const duration = (seconds: number) => `${Math.floor(seconds / 60)}:${`${Math.round(seconds % 60)}`.padStart(2, '0')}`;
