/** The finished workouts by day, for the calendar over the Training tab (`training_calendar.dart`). */
import { dayKeyOf } from '@/day';
import { isFinishedWorkout } from '@/features/workout/stats';
import type { Mesocycle, WorkoutSession } from '@/models/training';

const oldestFirst = (a: WorkoutSession, b: WorkoutSession) => a.dateCreated.getTime() - b.dateCreated.getTime();

/** Each day's workouts, oldest first, by the color of the mesocycle they were in. One outside any has none. */
export function workoutDays(sessions: readonly WorkoutSession[], mesocycles: readonly Mesocycle[]): { day: string; colors: (string | undefined)[] }[] {
  const colorOf = new Map(mesocycles.map(({ id, colour }) => [id, colour]));
  const byDay = new Map<string, (string | undefined)[]>();
  for (const { dateCreated, mesocycleId } of sessions.filter(isFinishedWorkout).sort(oldestFirst)) {
    const day = dayKeyOf(dateCreated);
    byDay.set(day, [...(byDay.get(day) ?? []), mesocycleId === undefined ? undefined : colorOf.get(mesocycleId)]);
  }
  return [...byDay].map(([day, colors]) => ({ day, colors }));
}

export const workoutsOn = (sessions: readonly WorkoutSession[], day: string) =>
  sessions.filter((session) => isFinishedWorkout(session) && dayKeyOf(session.dateCreated) === day).sort(oldestFirst);
