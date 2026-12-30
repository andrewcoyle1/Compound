import { useUserData } from '@/data/LiveProvider';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { exerciseSettings } from '@/models/training';

import { saveFailed } from './useSettings';

/** Saves an exercise's own rest. None removes it and keeps the exercise's note. */
export function useSaveExerciseTimer() {
  const { uid, store } = useUserData();
  const { keys } = exerciseSettings;
  return (id: string, seconds: number) => {
    const fields = { [keys.id]: id, [keys.authorId]: uid, [keys.restDurationOverride]: seconds > 0 ? seconds : removed };
    store.merge(`${paths.exerciseSettings(uid)}/${id}`, fields).catch(saveFailed);
  };
}
