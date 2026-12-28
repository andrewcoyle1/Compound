import { doneExercises } from '@/features/history/describe';
import { sessionSetCount, sessionVolumeKg, sessionWeightUnit } from '@/features/workout/stats';
import * as format from '@/format';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';

/** "Push A · 5 exercises · 18 sets · 5,040 kg lifted" */
export function shareSummary(session: WorkoutSession): string {
  const volume = sessionVolumeKg(session);
  return [
    session.name,
    t('exerciseCount', { count: doneExercises(session).length }),
    t('setCount', { count: sessionSetCount(session) }),
    ...(volume > 0 ? [t('shareWorkoutLifted', { weight: format.weight(volume, sessionWeightUnit(session)) })] : []),
  ].join(' · ');
}
