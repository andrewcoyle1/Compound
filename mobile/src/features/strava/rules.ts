/** What the screens ask about Strava (`strava_rules.dart`). */
import { isFinishedWorkout } from '@/features/workout/stats';
import type { Exercise, StravaImportedActivity, WorkoutSession } from '@/models/training';

import { strengthFile } from './upload';

export const activityUrl = (id: string | number) => `https://www.strava.com/activities/${id}`;

/** The user's finished workouts that Strava could take and neither has nor is waiting for, oldest first. */
export const notOnStrava = (sessions: readonly WorkoutSession[], pending: readonly string[], library: readonly Exercise[], uid: string): WorkoutSession[] =>
  sessions
    .filter((session) => session.authorId === uid && isFinishedWorkout(session) && session.stravaActivityId === undefined && !pending.includes(session.id) && strengthFile(session, library))
    .sort((a, b) => a.dateCreated.getTime() - b.dateCreated.getTime());

/** Strava is offered once, over the first workout someone finishes. */
export const isFirstWorkout = (finished: WorkoutSession, sessions: readonly WorkoutSession[]) =>
  isFinishedWorkout(finished) && !sessions.some((session) => session.id !== finished.id && session.authorId === finished.authorId && isFinishedWorkout(session));

/** The activities that began in a span, added up; undefined when there were none. */
export function stravaTotals(activities: readonly StravaImportedActivity[], from: Date, to: Date) {
  const within = activities.filter(({ startDate }) => startDate >= from && startDate < to);
  if (within.length === 0) return undefined;
  return {
    count: within.length,
    meters: within.reduce((total, { distance }) => total + distance, 0),
    seconds: within.reduce((total, { movingTime }) => total + movingTime, 0),
    latest: [...within].sort((a, b) => b.startDate.getTime() - a.startDate.getTime()).slice(0, 3),
  };
}
export type StravaTotals = NonNullable<ReturnType<typeof stravaTotals>>;
