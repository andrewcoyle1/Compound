import type { EventParameters } from '@/data/analytics';

import { type Action, type Tracker, addedRestSeconds, findSet } from './model';
import { activeSeconds } from './stats';

type Event = readonly [name: string, parameters?: EventParameters];

/** What a change to a workout is called, by the older apps' names. Typing and the clock have none. */
const events: { [K in Action['type']]?: string | ((action: Extract<Action, { type: K }>, after: Tracker) => Event) } = {
  openExercise: 'WorkoutTracker_Exercise_Selected',
  log: ({ setId }, after) => {
    const { restStartedAt, restEndsAt } = after;
    return ['SetTrackerRow_SetCompleted', { exercise_id: findSet(after.session, setId)?.exercise.templateId, rest_duration_seconds: restStartedAt && restEndsAt ? Math.round((restEndsAt - restStartedAt) / 1000) : 0 }];
  },
  deleteSet: 'SetTrackerRow_SetDeleted',
  setType: ({ choice }) => ['SetTrackerRow_SetTypeChanged', { set_type: String(choice) }],
  addSubSet: ({ kind }) => ['SetTrackerRow_SubSetAdded', { kind }],
  customRest: ({ seconds }) => ['SetTrackerRow_RestChanged', { seconds: seconds ?? 0, cleared: seconds === undefined }],
  fillFromLast: () => ['SetTrackerRow_SetFilled', { source: 'last' }],
  correctReps: ({ delta }) => ['WorkoutTracker_Correction_Reps', { delta }],
  toggleRir: ({ rir }) => ['WorkoutTracker_Correction_RIR', { rir }],
  undo: 'WorkoutTracker_Correction_Undo',
  addSet: ({ exerciseIds }) => [exerciseIds.length > 1 ? 'WorkoutTracker_Round_Added' : 'SetTracker_Set_Added'],
  toggleSides: 'SetTracker_Sides_Split',
  deleteExercise: 'WorkoutTracker_Exercise_Deleted',
  doLater: () => ['WorkoutTracker_Exercise_Moved', { to: 'later' }],
  doNext: () => ['WorkoutTracker_Exercise_Moved', { to: 'next' }],
  dismissNote: 'WorkoutTracker_ProgressionNote_Acknowledged',
  moveBlock: ({ index }) => ['WorkoutTracker_Exercise_Reordered', { to: index }],
  exerciseNotes: 'WorkoutTracker_ExerciseNotes_Saved',
  workoutNotes: 'WorkoutTracker_WorkoutNotes_Saved',
  addExercises: ({ exercises }) => ['WorkoutTracker_Exercises_Added', { count: exercises.length }],
  swap: 'WorkoutTracker_Exercise_Swapped',
  swapInPlace: ({ keepsLogged }) => ['WorkoutTracker_Exercise_Swapped', { kept_logged_sets: keepsLogged }],
  weightUnit: ({ unit }) => ['SetTracker_Unit_Changed', { unit }],
  skipRest: 'WorkoutTracker_Rest_Skipped',
  addRest: () => ['WorkoutTracker_Rest_Extended', { seconds: addedRestSeconds }],
  togglePause: (_, { pausedAt }) => [pausedAt === undefined ? 'WorkoutTracker_Workout_Resumed' : 'WorkoutTracker_Workout_Paused'],
};

export function trackerEvent(action: Action, after: Tracker): Event | undefined {
  const event = events[action.type] as string | ((action: Action, after: Tracker) => Event) | undefined;
  return typeof event === 'string' ? [event] : event?.(action, after);
}

/** What a finished workout tells: how much of it there was, and never what was lifted. */
export const finishedParameters = (session: Tracker['session']): EventParameters => ({
  exercise_count: session.exercises.length,
  completed_set_count: session.exercises.flatMap(({ sets }) => sets).filter(({ completedAt }) => completedAt !== undefined).length,
  duration_minutes: Math.floor((activeSeconds(session) ?? 0) / 60),
  from_template: session.workoutTemplateId !== undefined,
  from_plan: session.mesocycleId !== undefined,
});
