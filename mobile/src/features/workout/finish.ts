/** What finishing a workout writes: the workout, the streak and the program (`workout_finisher.dart`, `program_service.dart`). */
import { weekStartOf, weeklySessionGoal, weeklyStreak } from '@maths';

import { addDays, dayKeyOf, isSameDay, startOfDay } from '@/day';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { profilePath } from '@/features/auth/session';
import { isRest, progress, runFor, runningMacrocycle } from '@/features/programs/schedule';
import type { Stored } from '@/models/codec';
import { type Macrocycle, type Mesocycle, type WorkoutSession, macrocycle, workoutSession } from '@/models/training';
import { type PrivateUserSettings, type User, privateUserSettings, user } from '@/models/user';

import { isFinishedWorkout } from './stats';

/** A document to merge into, or without `stored` to delete. */
export type Change = { path: string; stored?: Stored };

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

/** The rest days that follow the workout are taken for the days after it. One logged today was trained through. */
function restDayChanges(session: WorkoutSession, mesocycle: Mesocycle, { sessions, now, newId }: Finishing): Change[] {
  const rests = sessions.filter(({ isRestDay, deletedAt }) => isRestDay && !deletedAt);
  const trainedThrough = rests.filter((rest) => rest.mesocycleId === mesocycle.id && isSameDay(rest.dateCreated, now)).map((rest): Change => ({ path: sessionPath(rest) }));

  const plans = mesocycle.workoutTemplates;
  const index = plans.findIndex(({ workoutId }) => workoutId === session.workoutTemplateId);
  if (index < 0) return trainedThrough;
  const after = plans.slice(index + 1);
  const next = after.findIndex((plan) => !isRest(plan));
  const taken = after.slice(0, next < 0 ? undefined : next).flatMap((plan, offset): Change[] => {
    const day = startOfDay(addDays(dayKeyOf(now), offset + 1));
    if (rests.some((rest) => rest.workoutTemplateId === plan.workoutId && isSameDay(rest.dateCreated, day))) return [];
    return [
      savedWorkout({
        id: newId(), authorId: session.authorId, name: plan.name, workoutTemplateId: plan.workoutId, mesocycleId: mesocycle.id, dateCreated: day, dateModified: now,
        endedAt: day, exercises: [], isRestDay: true, likedByUserIds: [],
      }),
    ];
  });
  return [...trainedThrough, ...taken];
}

/** Moves the macrocycle on once its mesocycle has no workout left, and the profile with it. */
function programChanges(sessions: readonly WorkoutSession[], mesocycle: Mesocycle, { macrocycles, now, profile }: Finishing): Change[] {
  const running = runningMacrocycle(macrocycles);
  if (running?.status !== 'active' || progress(runFor(mesocycle, running, sessions), sessions, now).next) return [];
  const path = `${paths.macrocycles(running.authorId)}/${running.id}`;
  const nextId = running.mesocycleIds[running.mesocycleIndex + 1];
  if (nextId === undefined) return [{ path, stored: macrocycle.encode({ ...running, status: 'completed', dateModified: now }) }];
  const advanced = { ...running, mesocycleIndex: running.mesocycleIndex + 1, mesocycleStartedAt: now, startMicrocycleIndex: undefined, dateModified: now };
  return [
    { path, stored: { ...macrocycle.encode(advanced), [macrocycle.keys.startMicrocycleIndex]: removed } },
    { path: profilePath(profile.userId), stored: { [user.keys.submittedActiveMesocycleId]: nextId } },
  ];
}

/** Everything a finished workout writes, the workout itself first. */
export function finishing(finished: WorkoutSession, given: Finishing): Change[] {
  const { profile, sessions: before, mesocycles, privateSettings } = given;
  const others = before.filter(({ id }) => id !== finished.id);
  const streak = streakSettings([...others, finished], given);
  const session = { ...finished, weekStreakCount: streak.weekStreak };
  const active = mesocycles.find(({ id }) => id === profile.submittedActiveMesocycleId);
  return [
    savedWorkout(session),
    ...streakChange(streak, privateSettings, profile.userId),
    ...(active && active.id === session.mesocycleId && session.workoutTemplateId ? restDayChanges(session, active, given) : []),
    ...(active ? programChanges([...others, session], active, given) : []),
  ];
}
