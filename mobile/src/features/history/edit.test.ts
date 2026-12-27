import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import { sessionPath, refreshedStreak } from '@/features/workout/finish';
import { type Action, type Tracker, finished, reduce } from '@/features/workout/model';
import { trackingModeOf } from '@/features/workout/load';
import { measuresAlike } from '@/features/workout/plan';
import { type WorkoutSession, workoutSession } from '@/models/training';
import type { User } from '@/models/user';
import { sampleWorkout } from '@/sample/workout';

import { editedFields, hasChanges, hourChoices, lasting, latestStart, lengthOf, momentOf, opened, startedAt, whileEditing } from './edit';

const start = new Date(2026, 11, 20, 18);
const end = new Date(2026, 11, 20, 19, 5);
const now = new Date(2026, 11, 26, 9);
const minute = 60 * 1000;

/** Last Sunday's pull day, its first exercise done. */
function lastSunday() {
  const { tracker, surroundings, at } = sampleWorkout(start);
  const done = tracker.session.exercises[0]!.sets.reduce<Tracker>((next, { id }) => reduce(next, { type: 'log', setId: id }, surroundings, at), tracker);
  const session: WorkoutSession = { ...finished(done, surroundings, { ...at, now: end }), pausedSeconds: 300 };
  const edit = (...actions: Action[]) => {
    let made = 0;
    const editing = { now: momentOf(session), newId: () => `edit-${++made}` };
    return actions.reduce((next, action) => reduce(next, action, whileEditing(surroundings), editing), opened(session));
  };
  const run = (...actions: Action[]) => edit(...actions).session;
  const { library } = surroundings;
  const named = (name: string) => [...library.values()].find((exercise) => exercise.name === name)!;
  return { session, edit, run, library, named, exercise: session.exercises[0]! };
}

describe('editing a finished workout', () => {
  it('has nothing to save until something changes, or once it is changed back', () => {
    const { session, run, exercise } = lastSunday();
    const [set] = exercise.sets;
    expect(hasChanges(run({ type: 'openKeypad', setId: set!.id, field: 'reps' }, { type: 'closeKeypad' }), session)).toBe(false);
    expect(hasChanges(run({ type: 'workoutNotes', text: 'Slept badly' }), session)).toBe(true);
    expect(hasChanges(run({ type: 'workoutNotes', text: 'Slept badly' }, { type: 'workoutNotes', text: '' }), session)).toBe(false);
  });

  it('dates a set logged now by the workout, and leaves the others alone', () => {
    const { edit, exercise } = lastSunday();
    const open = edit({ type: 'addSet', exerciseIds: [exercise.id] });
    const setsOf = ({ session }: Tracker) => session.exercises[0]!.sets;
    const added = setsOf(open).at(-1)!;
    expect(added.completedAt).toBeUndefined();
    const logged = edit({ type: 'addSet', exerciseIds: [exercise.id] }, { type: 'log', setId: added.id });
    expect(setsOf(logged).at(-1)!.completedAt).toEqual(end);
    expect(setsOf(logged).slice(0, -1)).toEqual(exercise.sets);
    expect(logged.restEndsAt).toBeUndefined();
  });

  it('moves the logged sets to an exercise measured the same way', () => {
    const { run, named, exercise } = lastSunday();
    const replacement = named('Barbell Bench Press');
    expect(measuresAlike(exercise, replacement)).toBe(true);
    const swapped = run({ type: 'swapInPlace', exerciseId: exercise.id, replacement, keepsLogged: true }).exercises[0]!;
    expect(swapped).toMatchObject({ id: exercise.id, index: exercise.index, templateId: replacement.id, name: replacement.name });
    expect(swapped.sets.map(({ weightKg, reps, completedAt }) => [weightKg, reps, completedAt])).toEqual(exercise.sets.map(({ weightKg, reps, completedAt }) => [weightKg, reps, completedAt]));
    expect(swapped.setTargets).toMatchObject([{ setNumber: 1, minReps: 8, maxReps: 12 }]);
  });

  it('starts over with one measured differently', () => {
    const { run, library, exercise } = lastSunday();
    const replacement = [...library.values()].find((one) => trackingModeOf(one) === 'repsOnly')!;
    expect(measuresAlike(exercise, replacement)).toBe(false);
    const swapped = run({ type: 'swapInPlace', exerciseId: exercise.id, replacement, keepsLogged: false }).exercises[0]!;
    expect(swapped.trackingMode).toBe('repsOnly');
    expect(swapped.sets.map(({ index, completedAt }) => [index, completedAt])).toEqual([[1, undefined], [2, undefined], [3, undefined]]);
  });

  it('pairs exercises, grows a circuit and splits up a pair', () => {
    const { session, run } = lastSunday();
    const [a, b, c] = session.exercises.filter(({ supersetGroupId }) => !supersetGroupId).map(({ id }) => id) as [string, string, string];
    const groups = ({ exercises }: WorkoutSession) => [a, b, c].map((id) => exercises.find((one) => one.id === id)!.supersetGroupId);
    const pair: Action = { type: 'pair', exerciseId: a, partnerId: b };
    const [first, second, third] = groups(run(pair));
    expect(first).toBeDefined();
    expect([second, third]).toEqual([first, undefined]);
    const circuit = groups(run(pair, { type: 'pair', exerciseId: c, partnerId: a }));
    expect(new Set(circuit).size).toBe(1);
    expect(groups(run(pair, { type: 'leaveSuperset', exerciseId: a }))).toEqual([undefined, undefined, undefined]);
    expect(groups(run(pair, pair, { type: 'pair', exerciseId: a, partnerId: a }))[2]).toBeUndefined();
  });
});

describe('what an edit writes', () => {
  it('is only what editing changes, so a like that came meanwhile stays', async () => {
    const { session, run } = lastSunday();
    const store = memoryStore({ [sessionPath(session)]: { ...workoutSession.encode({ ...session, notes: 'Old' }), liked_by_user_ids: ['friend'] } });
    const fields = editedFields(run({ type: 'workoutNotes', text: '  ' }), now);
    expect(Object.keys(fields).sort()).toEqual(['date_created', 'date_modified', 'ended_at', 'exercises', 'notes']);
    expect(fields.notes).toBe(removed);
    await store.update(sessionPath(session), fields);
    const stored = await new Promise<WorkoutSession>((resolve) => store.watch(sessionPath(session), (one) => one && resolve(workoutSession.decode(one)), () => undefined));
    expect(stored).toMatchObject({ likedByUserIds: ['friend'], dateCreated: start, endedAt: end, dateModified: now, name: session.name });
    expect(stored.notes).toBeUndefined();
  });
});

describe('when it was and how long it took', () => {
  it('moves the start and keeps the length', () => {
    const { session } = lastSunday();
    const moved = startedAt(session, new Date(2026, 11, 19, 7));
    expect(moved.endedAt).toEqual(new Date(2026, 11, 19, 8, 5));
    expect(latestStart(session, now)).toEqual(new Date(now.getTime() - 65 * minute));
    expect(startedAt({ ...session, endedAt: undefined }, now).endedAt).toBeUndefined();
  });

  it('has the time trained, besides the pauses', () => {
    const { session } = lastSunday();
    expect(lengthOf(session)).toEqual({ hours: 1, minutes: 0 });
    const longer = lasting(session, 90 * 60);
    expect(longer.endedAt).toEqual(new Date(start.getTime() + 95 * minute));
    expect(lengthOf(longer)).toEqual({ hours: 1, minutes: 30 });
  });

  it('offers as many hours as it took', () => {
    expect(hourChoices({ hours: 1, minutes: 0 }).at(-1)).toBe(12);
    expect(hourChoices({ hours: 19, minutes: 0 }).at(-1)).toBe(19);
  });

  it('counts the streak again without a deleted workout', () => {
    const { session } = lastSunday();
    const given = { profile: { userId: session.authorId, weeklySessionGoal: 1 } as User, now: end, firstWeekday: 1, privateSettings: undefined };
    const [counted] = refreshedStreak([session], given);
    const [gone] = refreshedStreak([], given);
    expect(counted!.stored).toMatchObject({ week_sessions: 1 });
    expect(gone!.stored).toMatchObject({ week_sessions: 0, last_trained_at: removed });
  });
});
