/** The logged training a calculation reads, cut down to the fields the maths uses. */

export type SetSide = 'left' | 'right' | 'both';
/** Only drops, myo-reps and rest-pause add credit to a set. */
export type SetKind = 'standard' | 'drop' | 'amrap' | 'myo' | 'restPause' | 'cluster' | 'partials' | 'stretch' | 'hold';

/** One logged row. A drop, mini-set or cluster piece carries its parent's `id` as `parentSetId`. */
export type LoggedSet = {
  id?: string | null;
  reps?: number | null;
  weightKg?: number | null;
  rpe?: number | null;
  side?: SetSide | null;
  kind?: SetKind | null;
  parentSetId?: string | null;
  isWarmup?: boolean;
  completed?: boolean;
};

export type LoggedExercise = {
  templateId: string;
  name: string;
  /** In logged order. */
  sets?: readonly LoggedSet[] | null;
  /** How many sets the plan asked for; none without a plan. */
  plannedSets?: number;
};

export type LoggedSession = {
  /** The day key of the session's end, else its start. */
  day: string;
  /** The same instant in epoch milliseconds, which orders sessions within a day. */
  at: number;
  exercises?: readonly LoggedExercise[] | null;
  /** A deload week's session, which asks for about half the sets its targets list. */
  isDeload?: boolean;
};

/**
 * How many sets these rows amount to. A left/right pair is one set: a right row straight after a
 * left one folds into it. A sub-set is part of its parent and adds nothing.
 */
export function pairedSetCount(sets: readonly Pick<LoggedSet, 'side' | 'parentSetId'>[]): number {
  let count = 0;
  let previousSide: SetSide | null = null;
  for (const set of sets) {
    if (set.parentSetId != null) continue;
    if (!(set.side === 'right' && previousSide === 'left')) count += 1;
    previousSide = set.side ?? null;
  }
  return count;
}

/** Finished working sets, a pair counting once, however easy. */
export function completedWorkingSets(exercise: Pick<LoggedExercise, 'sets'>): number {
  return pairedSetCount((exercise.sets ?? []).filter((set) => !set.isWarmup && set.completed));
}
