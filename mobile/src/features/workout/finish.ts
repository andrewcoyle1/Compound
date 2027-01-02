/** What finishing a workout writes: the workout, the streak and the program (`workout_finisher.dart`, `program_service.dart`). */
import { weekStartOf, weeklySessionGoal, weeklyStreak } from '@maths';

import { addDays, dayKeyOf, isSameDay, startOfDay } from '@/day';
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { isRest, runningMacrocycle } from '@/features/programs/schedule';
import { advancing, restSession } from '@/features/programs/writes';
import { type Macrocycle, type Mesocycle, type WorkoutSession, workoutSession } from '@/models/training';
import { type PrivateUserSettings, type User, privateUserSettings } from '@/models/user';

import { isFinishedWorkout } from './stats';

export type Finishing = {
  profile: User;
  sessions: readonly WorkoutSession[];
  mesocycles: readonly Mesocycle[];
  macrocycles: readonly Macrocycle[];
  privateSettings: PrivateUserSettings | undefined;
  now: Date;
  firstWeekday: number;
  newId: () => string;
};

export const sessionPath = ({ authorId, id }: Pick<WorkoutSession, 'authorId' | 'id'>) => `${paths.sessions(authorId)}/${id}`;
/** A workout as it is saved. */
export const savedWorkout = (session: WorkoutSession): Change => ({ path: sessionPath(session), stored: workoutSession.encode(session) });

/** The weekly streak as of `now`, as the streak reminder reads it. */
export function streakSettings(sessions: readonly WorkoutSession[], { profile, now, firstWeekday }: Pick<Finishing, 'profile' | 'now' | 'firstWeekday'>) {
  const counted = sessions.filter((session) => session.authorId === profile.userId && isFinishedWorkout(session) && session.dateCreated <= now);
  const today = dayKeyOf(now);
  const { weeks, sessionsThisWeek, goal } = weeklyStreak({
    sessionDays: counted.map(({ dateCreated }) => dayKeyOf(dateCreated)), today, goal: weeklySessionGoal(profile.weeklySessionGoal), firstWeekday,
  });
  const lastTrainedAt = counted.reduce<Date | undefined>((last, { dateCreated }) => (last && last >= dateCreated ? last : dateCreated), undefined);
  return { weekStreak: weeks, weekSessions: sessionsThisWeek, weekGoal: goal, weekEndsAt: startOfDay(addDays(weekStartOf(today, firstWeekday), 7)), lastTrainedAt };
}

function streakChange(streak: ReturnType<typeof streakSettings>, current: PrivateUserSettings | undefined, uid: string): Change[] {
  const isKept = current && (Object.keys(streak) as (keyof typeof streak)[]).every((key) => Number(current[key] ?? -1) === Number(streak[key] ?? -1));
  if (isKept) return [];
  const stored = privateUserSettings.encode(streak as PrivateUserSettings);
  return [{ path: paths.privateSettings(uid), stored: streak.lastTrainedAt ? stored : { ...stored, [privateUserSettings.keys.lastTrainedAt]: removed } }];
}

/** The streak once `sessions` are the user's workouts, when that changes it. */
export const refreshedStreak = (sessions: readonly WorkoutSession[], given: Pick<Finishing, 'profile' | 'now' | 'firstWeekday' | 'privateSettings'>): Change[] =>
  streakChange(streakSettings(sessions, given), given.privateSettings, given.profile.userId);

/** The rest days that follow the workout are taken for the days after it. One logged for the day it began was trained through. */
function restDayChanges(session: WorkoutSession, mesocycle: Mesocycle, { sessions, now, newId }: Finishing): Change[] {
  const rests = sessions.filter(({ isRestDay, deletedAt }) => isRestDay && !deletedAt);
  const trainedThrough = rests.filter((rest) => rest.mesocycleId === mesocycle.id && isSameDay(rest.dateCreated, session.dateCreated)).map((rest): Change => ({ path: sessionPath(rest) }));

  const plans = mesocycle.workoutTemplates;
  const index = plans.findIndex(({ workoutId }) => workoutId === session.workoutTemplateId);
  if (index < 0) return trainedThrough;
  const after = plans.slice(index + 1);
  const next = after.findIndex((plan) => !isRest(plan));
  const taken = after.slice(0, next < 0 ? undefined : next).flatMap((plan, offset): Change[] => {
    const day = startOfDay(addDays(dayKeyOf(session.dateCreated), offset + 1));
    if (rests.some((rest) => rest.workoutTemplateId === plan.workoutId && isSameDay(rest.dateCreated, day))) return [];
    return [restSession(plan, mesocycle.id, { id: newId(), uid: session.authorId, day, now })];
  });
  return [...trainedThrough, ...taken];
}

/** Everything a finished workout writes, the workout itself first. */
export function finishing(finished: WorkoutSession, given: Finishing): Change[] {
  const { profile, sessions: before, mesocycles, privateSettings } = given;
  const others = before.filter(({ id }) => id !== finished.id);
  const streak = streakSettings([...others, finished], given);
  const session = { ...finished, weekStreakCount: streak.weekStreak };
  const active = mesocycles.find(({ id }) => id === profile.submittedActiveMesocycleId);
  const running = runningMacrocycle(given.macrocycles);
  return [
    savedWorkout(session),
    ...streakChange(streak, privateSettings, profile.userId),
    ...(active && active.id === session.mesocycleId && session.workoutTemplateId ? restDayChanges(session, active, given) : []),
    ...(active && running ? advancing(running, active, { ...given, sessions: [...others, session] }) : []),
  ];
}
