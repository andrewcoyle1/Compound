/** Correcting a workout already done: its sets, exercises and notes, when it was and how long it took (`session_edit_cubit.dart`). */
import type { Surroundings, Tracker } from '@/features/workout/model';
import { activeSeconds } from '@/features/workout/stats';
import { removed } from '@/data/store';
import type { Stored } from '@/models/codec';
import { type Exercise, type WorkoutExercise, type WorkoutSession, type WorkoutTemplateExercise, workoutSession } from '@/models/training';

/** A finished workout, to change with the tracker's rules. */
export const opened = (session: WorkoutSession): Tracker => ({ session, pausedSeconds: 0, customRests: {}, baseline: {}, acknowledged: [] });

/** Only what is touched changes: no rest runs, and nothing is carried onto the other sets. */
export const whileEditing = (surroundings: Surroundings): Surroundings => ({
  ...surroundings,
  settings: { ...surroundings.settings, propagateChanges: false, useRestTimers: false, smartProgressionApplyInSession: false },
});

/** When what is logged now was done: as the workout ended, and not today. */
export const momentOf = ({ endedAt, dateCreated }: WorkoutSession): Date => endedAt ?? dateCreated;

const content = ({ dateModified: _, ...session }: WorkoutSession) => JSON.stringify(session);
/** Whether closing would lose anything. */
export const hasChanges = (edited: WorkoutSession, session: WorkoutSession) => content(edited) !== content(session);

/** What an edit writes, and nothing else: a like that came meanwhile stays. */
export function editedFields(session: WorkoutSession, now: Date): Stored {
  const { keys } = workoutSession;
  const stored = workoutSession.encode({ ...session, notes: session.notes?.trim() || undefined, dateModified: now });
  return Object.fromEntries([keys.exercises, keys.notes, keys.dateCreated, keys.endedAt, keys.dateModified].map((key) => [key, stored[key] ?? removed]));
}

/** The workout begun at `start`, taking as long as it did. */
export const startedAt = (session: WorkoutSession, start: Date): WorkoutSession => ({
  ...session,
  dateCreated: start,
  endedAt: session.endedAt && new Date(session.endedAt.getTime() + start.getTime() - session.dateCreated.getTime()),
});

/** The latest it can have begun, and be over by `now`. */
export const latestStart = ({ dateCreated, endedAt }: WorkoutSession, now: Date): Date =>
  new Date(now.getTime() - (endedAt ? Math.max(0, endedAt.getTime() - dateCreated.getTime()) : 0));

/** The workout with `seconds` of training, besides the time it was paused. */
export const lasting = (session: WorkoutSession, seconds: number): WorkoutSession => ({
  ...session,
  endedAt: new Date(session.dateCreated.getTime() + (seconds + Math.round(session.pausedSeconds ?? 0)) * 1000),
});

export type Length = { hours: number; minutes: number };
export function lengthOf(session: WorkoutSession): Length {
  const minutes = Math.floor((activeSeconds(session) ?? 0) / 60);
  return { hours: Math.floor(minutes / 60), minutes: minutes % 60 };
}
/** The hours offered: 12, or as many as it took when a workout was left running. */
export const hourChoices = ({ hours }: Length): number[] => Array.from({ length: Math.max(12, hours) + 1 }, (_, hour) => hour);

/** An exercise as a plan has it, to change its targets with a plan's screens. */
export const asPlanned = ({ id, setTargets }: WorkoutExercise, exercise: Exercise): WorkoutTemplateExercise => ({
  id, exercise, setTargets, setRestTimers: false, notes: undefined, warmupSetCount: undefined, restSeconds: undefined, substituteExerciseIds: [], supersetGroupId: undefined,
  linkUrl: undefined, setTargetsByMicrocycle: [],
});
