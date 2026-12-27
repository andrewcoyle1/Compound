/** "Last time", and what to do today because of it (`session_history.dart`). */
import { type ProgressionSuggestion, type WeightRounding, amrapProgression, historyKeyFor, isSameLoad, progressionSuggestions } from '@maths';

import type { EquipmentRef, Exercise, SetTarget, WorkoutExercise, WorkoutSession, WorkoutSettings } from '@/models/training';

import { trackingModeOf } from './load';
import { activeVariation, exerciseAt, occurrenceOf, rulesSession, rulesSettings, rulesTarget } from './rules';
import { loggedSets } from './stats';

type Where = { exerciseId: string; workoutTemplateId?: string; mesocycleId?: string };

const holds = (exerciseId: string) => ({ exercises }: WorkoutSession) => exercises.some(({ templateId }) => templateId === exerciseId);

/** The latest workout started from this plan. */
export const lastOfPlan = (sessions: readonly WorkoutSession[], workoutId: string): WorkoutSession | undefined =>
  sessions
    .filter(({ workoutTemplateId, deletedAt }) => workoutTemplateId === workoutId && !deletedAt)
    .reduce<WorkoutSession | undefined>((latest, one) => (latest && latest.dateCreated >= one.dateCreated ? latest : one), undefined);

/**
 * The finished workouts "last time" is read from for one exercise, latest first: this plan's own unless the
 * setting says any, and wherever it was last done when those hold nothing for it.
 */
export function previousSessions(
  sessions: readonly WorkoutSession[], { exerciseId, workoutTemplateId, mesocycleId }: Where, scope: WorkoutSettings['previousWorkoutReference'], limit: number,
): WorkoutSession[] {
  const finished = sessions.filter(({ endedAt, deletedAt }) => endedAt && !deletedAt).sort((a, b) => b.endedAt!.getTime() - a.endedAt!.getTime());
  if (scope !== 'anyExercise' && workoutTemplateId) {
    const own = finished
      .filter((session) => session.workoutTemplateId === workoutTemplateId && (scope !== 'workoutsInProgram' || !mesocycleId || session.mesocycleId === mesocycleId))
      .slice(0, limit)
      .filter(holds(exerciseId));
    if (own.length > 0) return own;
  }
  return finished.filter(holds(exerciseId)).slice(0, limit);
}

/** How far back progression reads, and how far back "last time" is looked for. */
const progressionDepth = 10;
const lastTimeDepth = 5;

export type ProgressionAsk = {
  exercise: Exercise | undefined;
  exerciseId: string;
  trackingMode: WorkoutExercise['trackingMode'];
  setTargets: readonly SetTarget[];
  refs: readonly EquipmentRef[] | undefined;
  rounding: WeightRounding;
  occurrence: number;
};

/** What smart progression suggests for each exercise, by its history key. */
export function suggestionsFor(
  asks: readonly ProgressionAsk[], { sessions, settings, ...where }: { sessions: readonly WorkoutSession[]; settings: WorkoutSettings } & Omit<Where, 'exerciseId'>,
): Record<string, ProgressionSuggestion> {
  const amrap = amrapProgression(rulesSettings(settings));
  return Object.assign(
    {},
    ...asks.map(({ exercise, exerciseId, trackingMode, setTargets, refs, rounding, occurrence }) =>
      progressionSuggestions({
        contexts: [
          {
            templateId: exerciseId,
            trackingMode: exercise ? trackingModeOf(exercise) : trackingMode,
            setTargets: setTargets.map(rulesTarget),
            rounding,
            exerciseType: exercise?.type,
            resistanceEquipment: refs ?? exercise?.equipmentVariations[0]?.resistanceEquipment,
            occurrence,
          },
        ],
        history: previousSessions(sessions, { exerciseId, ...where }, settings.previousWorkoutReference, progressionDepth).map(rulesSession),
        adjustmentMode: settings.smartProgressionAdjustmentMode,
        amrap,
      }),
    ),
  ) as Record<string, ProgressionSuggestion>;
}

/**
 * What the user did last time for each exercise of `session`, by its history key: the same turn of it, on the
 * same kind of load and not in a deload; the last time it was done, else the last time it was planned.
 */
export function lastTimes(session: WorkoutSession, sessions: readonly WorkoutSession[], scope: WorkoutSettings['previousWorkoutReference']): Record<string, WorkoutExercise | undefined> {
  return Object.fromEntries(
    session.exercises.map((exercise) => {
      const { templateId } = exercise;
      const occurrence = occurrenceOf(exercise, session);
      const refs = activeVariation(exercise)?.resistanceEquipment;
      const candidates = previousSessions(sessions, { ...session, exerciseId: templateId }, scope, lastTimeDepth)
        .filter(({ id, isDeload }) => id !== session.id && !isDeload)
        .flatMap((past) => exerciseAt(past, templateId, occurrence) ?? [])
        .filter((match) => isSameLoad(activeVariation(match)?.resistanceEquipment, refs));
      return [historyKeyFor(templateId, occurrence), candidates.find((match) => loggedSets(match).length > 0) ?? candidates[0]];
    }),
  );
}
