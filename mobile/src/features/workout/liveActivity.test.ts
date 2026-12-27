import type { WorkoutSet } from '@/models/training';
import { sampleWorkout } from '@/sample/workout';

import { activityState, activitySummary, exerciseWithWorkLeft } from './liveActivity';
import { type Action, type Tracker, finished, reduce } from './model';

jest.mock('expo-sqlite/kv-store', () => ({}));

const now = new Date(2026, 11, 26, 18);
const sample = (settings = {}) => {
  const made = sampleWorkout(now, settings);
  const act = (tracker: Tracker, action: Action) => reduce(tracker, action, made.surroundings, made.at);
  return { ...made, act, show: (tracker: Tracker, at = now) => activityState(tracker, made.surroundings, at) };
};
const open = ({ completedAt }: WorkoutSet) => !completedAt;

/** The sample with an exercise's sets replaced. */
const withSets = (tracker: Tracker, change: (sets: WorkoutSet[]) => WorkoutSet[], at = 0): Tracker => ({
  ...tracker,
  session: { ...tracker.session, exercises: tracker.session.exercises.map((exercise, i) => (i === at ? { ...exercise, sets: change(exercise.sets) } : exercise)) },
});

describe('what the Live Activity shows', () => {
  it('names the set to do, and how far the exercise and the workout are', () => {
    const { tracker, show } = sample();
    const [exercise] = tracker.session.exercises;
    const target = exercise!.sets.find(open)!;
    const state = show(tracker);
    expect(state).toMatchObject({
      isActive: true, completedSetsCount: 0, progress: 0, currentExerciseName: exercise!.name, currentExerciseIndex: 0,
      targetSetId: target.id, targetIsWarmup: target.isWarmup, canComplete: true, isAllSetsComplete: false, restLeadsToNewExercise: false,
    });
    expect(state.lastLoggedSetId).toBeUndefined();
    expect(state.totalSetsCount).toBeGreaterThan(0);
  });

  it('shows the rest and the set logged, in seconds since 1970, until the rest is over', () => {
    const { tracker, act, show } = sample();
    const setId = tracker.session.exercises[0]!.sets.find(open)!.id;
    const resting = { ...act(tracker, { type: 'log', setId }), restEndsAt: now.getTime() + 90_000 };
    const state = show(resting);
    expect(state).toMatchObject({ restEndsAt: now.getTime() / 1000 + 90, lastLoggedSetId: setId });
    expect(state.targetSetId).not.toBe(setId);
    expect(show(resting, new Date(now.getTime() + 91_000)).lastLoggedSetId).toBeUndefined();
  });

  it('moves on to an exercise with sets left, and says the rest leads there', () => {
    const { tracker, show } = sample();
    const done = withSets(tracker, (sets) => sets.map((set) => ({ ...set, completedAt: now })));
    const state = show({ ...done, cardId: done.session.exercises[0]!.id, restEndsAt: now.getTime() + 60_000 });
    expect(state).toMatchObject({ currentExerciseIndex: 1, restLeadsToNewExercise: true });
    const all = done.session.exercises.reduce((next, _, at) => withSets(next, (sets) => sets.map((set) => ({ ...set, completedAt: now })), at), done);
    expect(show(all)).toMatchObject({ isAllSetsComplete: true, progress: 1, canComplete: false });
    expect(show(all).targetSetId).toBeUndefined();
  });

  it('turns Complete off for a set the tracker would refuse, and leaves out a picture it can’t draw', () => {
    const { tracker, show } = sample();
    const empty = withSets(tracker, (sets) => sets.map((set) => ({ ...set, reps: undefined })));
    empty.session.exercises[0]!.imageName = 'https://example.com/mine.jpg';
    expect(show(empty)).toMatchObject({ canComplete: false, currentExerciseImageName: undefined });
  });

  it('counts a set in pieces once they are all done, with the set plan on', () => {
    const { tracker, show } = sample({ setPlanning: true });
    const split = withSets(tracker, (sets) => {
      const first = { ...sets.find(({ isWarmup }) => !isWarmup)!, id: 'main', kind: 'drop', completedAt: now };
      return [first, { ...first, id: 'drop-1', parentSetId: 'main', completedAt: undefined }, { ...first, id: 'drop-2', parentSetId: 'main', completedAt: undefined }];
    });
    const state = show(split);
    expect(state).toMatchObject({ completedSetsCount: 0, targetSetId: 'drop-1', targetKind: 'drop', targetPiece: { index: 2, count: 3, isDrop: true } });
    expect(state.progress).toBeCloseTo(1 / 3 / state.totalSetsCount);
    const plain = activityState(split, sample().surroundings, now);
    expect(plain).toMatchObject({ completedSetsCount: 1, targetPiece: undefined, targetKind: undefined });
  });

  it('starts over at the first exercise when nothing is left after the open one', () => {
    const sets = (isDone: boolean) => ({ sets: [{ completedAt: isDone ? 1 : null }] }) as never;
    expect(exerciseWithWorkLeft(1, [sets(false), sets(true), sets(true)])).toBe(0);
    expect(exerciseWithWorkLeft(1, [sets(true), sets(true)])).toBe(1);
    expect(exerciseWithWorkLeft(-1, [])).toBe(-1);
  });

  it('sums up a finished workout without the time it was paused', () => {
    const { tracker, act, surroundings, at } = sample();
    const logged = act(tracker, { type: 'log', setId: tracker.session.exercises[0]!.sets.find(({ isWarmup }) => !isWarmup)!.id });
    const session = finished({ ...logged, pausedSeconds: 60 }, surroundings, { ...at, now: new Date(now.getTime() + 600_000) });
    expect(activitySummary(session)).toMatchObject({ durationSeconds: 540, completedSetsCount: 1, weightUnit: 'kilograms' });
  });
});
