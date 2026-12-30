/** What following a program writes (`program_service.dart`, `macrocycle_rules.dart`). Each answers the changes, in the order the Flutter app makes them. */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { profilePath } from '@/features/auth/session';
import { tidied } from '@/features/workoutEditor/editor';
import { type Macrocycle, type Mesocycle, type WorkoutSession, type WorkoutTemplate, macrocycle, mesocycle, workoutSession, workoutTemplate } from '@/models/training';
import { type User, user } from '@/models/user';

import { type Slot, legacyRun, progress, runFor, runningMacrocycle } from './schedule';

export type Program = {
  profile: User;
  sessions: readonly WorkoutSession[];
  mesocycles: readonly Mesocycle[];
  macrocycles: readonly Macrocycle[];
  now: Date;
  newId: () => string;
};

const sessionPath = (uid: string, id: string) => `${paths.sessions(uid)}/${id}`;
const mesocyclePath = (uid: string, id: string) => `${paths.mesocycles(uid)}/${id}`;
const currentMesocycleId = ({ mesocycleIds, mesocycleIndex }: Macrocycle) => mesocycleIds[mesocycleIndex];

/** A merge leaves out what is missing, so a join point that is gone is removed by name. */
function saved(value: Macrocycle): Change {
  const stored = macrocycle.encode(value);
  return {
    path: `${paths.macrocycles(value.authorId)}/${value.id}`,
    stored: value.startMicrocycleIndex === undefined ? { ...stored, [macrocycle.keys.startMicrocycleIndex]: removed } : stored,
  };
}

const follow = (uid: string, mesocycleId: string): Change => ({ path: profilePath(uid), stored: { [user.keys.submittedActiveMesocycleId]: mesocycleId } });

/** Ends the macrocycles followed until now, except `kept`. */
const ending = ({ macrocycles, now }: Program, kept?: string): Change[] =>
  macrocycles
    .filter(({ id, status }) => id !== kept && (status === 'active' || status === 'completed'))
    .map((other) => saved({ ...other, status: 'ended', dateModified: now }));

const macrocycleOf = ({ id, name }: Mesocycle, { profile, now, newId }: Program, startedAt = now): Macrocycle => ({
  id: newId(), authorId: profile.userId, name, mesocycleIds: [id], status: 'active', mesocycleIndex: 0, mesocycleStartedAt: startedAt, skips: [], iteration: 1,
  dateCreated: now, dateModified: now,
});

/** The user's own copy, with new ids throughout, so changing it never touches the original. */
export function copyOf(original: Mesocycle, { profile: { userId: authorId }, now, newId }: Program): Mesocycle {
  const own = { authorId, dateCreated: now, dateModified: now };
  return {
    ...original, ...own, id: newId(),
    workoutTemplates: original.workoutTemplates.map((day) => ({
      ...day, ...own, workoutId: newId(), gymProfileId: undefined, exercises: day.exercises.map((exercise) => ({ ...exercise, id: newId() })),
    })),
  };
}

/** Starts the user's own copy of a mesocycle that comes with the app. */
export function startingPrebuilt(prebuilt: Mesocycle, program: Program): Change[] {
  const { userId } = program.profile;
  const copy = copyOf(prebuilt, program);
  return [{ path: mesocyclePath(userId, copy.id), stored: mesocycle.encode(copy) }, ...ending(program), saved(macrocycleOf(copy, program)), follow(userId, copy.id)];
}

/** The mesocycle as it was laid out. Its days are replaced whole. */
export const savingMesocycle = (laidOut: Mesocycle, { now }: Pick<Program, 'now'>): Change => ({
  path: mesocyclePath(laidOut.authorId, laidOut.id),
  stored: mesocycle.encode({
    ...laidOut,
    name: laidOut.name.trim(),
    workoutTemplates: laidOut.workoutTemplates.map((day) => ({ ...day, exercises: day.exercises.map(tidied) })),
    dateModified: now,
  }),
});

/** Saves a mesocycle and follows it. The one already under way keeps its progress. */
export function activating(laidOut: Mesocycle, program: Program): Change[] {
  const { userId } = program.profile;
  const running = runningMacrocycle(program.macrocycles);
  const isUnderWay = running?.status === 'active' && currentMesocycleId(running) === laidOut.id;
  const start = isUnderWay ? [] : [...ending(program), saved(macrocycleOf({ ...laidOut, name: laidOut.name.trim() }, program))];
  return [savingMesocycle(laidOut, program), ...start, follow(userId, laidOut.id)];
}

/** Moves `running` on once its mesocycle has no workout left, and the profile with it. */
export function advancing(running: Macrocycle, active: Mesocycle, { sessions, now, profile }: Pick<Program, 'sessions' | 'now' | 'profile'>): Change[] {
  if (running.status !== 'active' || progress(runFor(active, running, sessions), sessions, now).next) return [];
  const nextId = running.mesocycleIds[running.mesocycleIndex + 1];
  if (nextId === undefined) return [saved({ ...running, status: 'completed', dateModified: now })];
  return [
    saved({ ...running, mesocycleIndex: running.mesocycleIndex + 1, mesocycleStartedAt: now, startMicrocycleIndex: undefined, dateModified: now }),
    follow(profile.userId, nextId),
  ];
}

/**
 * Counts a workout of the active mesocycle as done, and moves on if it was the last one. A mesocycle no
 * macrocycle follows, as on an account from before they existed, first gets one that starts where the
 * schedule had it.
 */
export function skipping(slot: Slot, active: Mesocycle, program: Program): Change[] {
  const { macrocycles, sessions, now } = program;
  const running = runningMacrocycle(macrocycles);
  const isFollowed = running !== undefined && currentMesocycleId(running) === active.id;
  const current = isFollowed ? running : macrocycleOf(active, program, legacyRun(active, sessions).startedAt);
  const skip = { mesocycleIndex: current.mesocycleIndex, cycleIndex: slot.cycleIndex, position: slot.position, templateId: slot.dayPlan.workoutId, date: now };
  const skipped = { ...current, skips: [...current.skips, skip], dateModified: now };
  const [advanced, ...rest] = advancing(skipped, active, program);
  return [...(isFollowed ? [] : ending(program)), advanced ?? saved(skipped), ...rest];
}

export const restSession = (plan: WorkoutTemplate, mesocycleId: string, { id, uid, day, now }: { id: string; uid: string; day: Date; now: Date }): Change => ({
  path: sessionPath(uid, id),
  stored: workoutSession.encode({
    id, authorId: uid, name: plan.name, workoutTemplateId: plan.workoutId, mesocycleId, dateCreated: day, dateModified: now, endedAt: day, exercises: [], isRestDay: true,
    likedByUserIds: [],
  }),
});

/** Ticks a rest day as taken now, or unticks it. One put down for a later day is moved to now, not repeated. */
export function tickingRest({ completedSessionId, dayPlan }: Slot, mesocycleId: string, { profile: { userId: uid }, sessions, now, newId }: Program): Change[] {
  if (completedSessionId) return [{ path: sessionPath(uid, completedSessionId) }];
  const later = sessions.find(
    (session) =>
      session.isRestDay && !session.deletedAt && session.mesocycleId === mesocycleId && session.workoutTemplateId === dayPlan.workoutId && session.dateCreated > now,
  );
  return [restSession(dayPlan, mesocycleId, { id: later?.id ?? newId(), uid, day: now, now })];
}

/** Runs a finished macrocycle again from its first mesocycle. */
export function repeating(finished: Macrocycle, { profile, now }: Program): Change[] {
  const [first] = finished.mesocycleIds;
  if (first === undefined) return [];
  return [
    saved({
      ...finished, status: 'active', iteration: finished.iteration + 1, mesocycleIndex: 0, mesocycleStartedAt: now, startMicrocycleIndex: undefined, skips: [],
      dateModified: now,
    }),
    follow(profile.userId, first),
  ];
}

/** Saves a macrocycle as it was laid out. When it is followed, so is the mesocycle it is now on. */
export function savingMacrocycle(laidOut: Macrocycle, { profile }: Pick<Program, 'profile'>): Change[] {
  const current = currentMesocycleId(laidOut);
  const isMoved = laidOut.status === 'active' && current !== undefined && current !== profile.submittedActiveMesocycleId;
  return [saved(laidOut), ...(isMoved ? [follow(profile.userId, current)] : [])];
}

/** Follows a macrocycle in place of the one until now, from `at`, both counted from 0. */
export function startingMacrocycle(laidOut: Macrocycle, at: { mesocycle: number; microcycle: number }, program: Program): Change[] {
  const { now, profile } = program;
  const followed = laidOut.mesocycleIds[at.mesocycle];
  if (followed === undefined) return [];
  return [
    ...ending(program, laidOut.id),
    saved({
      ...laidOut, status: 'active', iteration: laidOut.status === 'notStarted' ? laidOut.iteration : laidOut.iteration + 1, mesocycleIndex: at.mesocycle,
      mesocycleStartedAt: now, startMicrocycleIndex: at.microcycle > 0 ? at.microcycle : undefined, skips: [], dateModified: now,
    }),
    follow(profile.userId, followed),
  ];
}

/** Its mesocycles stay. */
export const deletingMacrocycle = ({ id }: Macrocycle, uid: string): Change[] => [{ path: `${paths.macrocycles(uid)}/${id}` }];

export const deletingMesocycle = ({ id }: Mesocycle, uid: string): Change[] => [{ path: mesocyclePath(uid, id) }];

/** The first name of "Push", "Push (copy)", "Push (copy) (copy)" that no workout has. */
export function freeName(name: string, taken: readonly WorkoutTemplate[], copyName: (name: string) => string): string {
  const names = new Set(taken.map((workout) => workout.name.toLowerCase()));
  let free = name;
  while (names.has(free.toLowerCase())) free = copyName(free);
  return free;
}

/** A day of a mesocycle, as a workout of the user's own that no longer follows it. */
export function savingCopy(day: WorkoutTemplate, name: string, { uid, now, newId }: { uid: string; now: Date; newId: () => string }): Change[] {
  const copy = { ...day, workoutId: newId(), authorId: uid, name, imageUrl: undefined, dateCreated: now, dateModified: now };
  return [{ path: `${paths.workouts(uid)}/${copy.workoutId}`, stored: workoutTemplate.encode(copy) }];
}
