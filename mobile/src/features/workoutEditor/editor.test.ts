import { removed } from '@/data/store';
import { exerciseLibrary } from '@/features/library/exercises';
import { workout } from '@/features/settings/documents';
import type { GymProfile } from '@/models/gym';
import { type SetTarget, type WorkoutTemplate, type WorkoutTemplateExercise, workoutTemplate } from '@/models/training';

import {
  adding, addingSet, addingWeek, badLink, deletingSet, formOf, grouping, gymsToAsk, hasChanges, leavingSuperset, moving, nextWeek, removing, restChoices, saving, typedReps,
  weekSegments, weekSpan, withKind, withTargets,
} from './editor';
import { kindChip, planSummary, rirText, setSummary, weeksSummary } from './text';

const now = new Date(2026, 11, 26, 19);
const before = new Date(2026, 10, 1);
const ids = () => {
  let made = 0;
  return () => `new-${++made}`;
};
const library = exerciseLibrary([]);
const target = (over: Partial<SetTarget> = {}): SetTarget => ({ id: 'set', setNumber: 1, setType: 'standard', ...over });
const planned = (id: string, over: Partial<WorkoutTemplateExercise> = {}): WorkoutTemplateExercise => ({
  id, exercise: library[0]!, setTargets: [target()], setRestTimers: false, substituteExerciseIds: [], setTargetsByMicrocycle: [], ...over,
});
const inGroup = (id: string, supersetGroupId: string) => planned(id, { supersetGroupId });
const names = (exercises: readonly WorkoutTemplateExercise[]) => exercises.map(({ id, supersetGroupId }) => (supersetGroupId ? `${id}:${supersetGroupId}` : id)).join(' ');
const gym = (id: string) => ({ id, name: id }) as GymProfile;
const plan: WorkoutTemplate = {
  workoutId: 'mine', authorId: 'me', name: 'Push', description: 'Heavy', gymProfileId: 'home', dateCreated: before, dateModified: before, exercises: [planned('a')],
};
const settings = { ...workout.defaults, authorId: 'me' };

describe('saving a workout', () => {
  const make = { uid: 'me', now, newId: ids(), gyms: [gym('home')] };

  test('a new one reads back as it was made', () => {
    const { path, stored } = saving({ name: ' Pull ', exercises: [planned('a')] }, undefined, make);
    expect(path).toBe('users/me/workout_templates/new-1');
    expect(workoutTemplate.decode(stored!)).toMatchObject({ workoutId: 'new-1', authorId: 'me', name: 'Pull', gymProfileId: 'home', dateCreated: now, dateModified: now });
  });

  test('a changed one keeps its id, date and description', () => {
    const { path, stored } = saving({ ...formOf(plan), name: 'Press' }, plan, make);
    expect(path).toBe('users/me/workout_templates/mine');
    expect(workoutTemplate.decode(stored!)).toMatchObject({ name: 'Press', description: 'Heavy', dateCreated: before, dateModified: now });
  });

  test('puts reps the wrong way round in order, and trims what was typed', () => {
    const exercise = planned('a', { notes: '  slow ', linkUrl: ' https://a.example/b ', setTargets: [target({ minReps: 12, maxReps: 8 })] });
    const { stored } = saving({ name: 'Pull', exercises: [exercise] }, undefined, make);
    expect(workoutTemplate.decode(stored!).exercises[0]).toMatchObject({ notes: 'slow', linkUrl: 'https://a.example/b', setTargets: [{ minReps: 8, maxReps: 12 }] });
  });

  test('keeps the gym until the gyms are read, and drops one that is gone', () => {
    const gymOf = (gyms: GymProfile[] | undefined) => saving(formOf(plan), plan, { ...make, gyms }).stored!.gym_profile_id;
    expect(gymOf(undefined)).toBe('home');
    expect(gymOf([])).toBe(removed);
    expect(gymOf([gym('work')])).toBe('work');
  });

  test('asks for a gym only when there is a choice', () => {
    expect(gymsToAsk({ name: '', exercises: [] }, [])).toEqual([]);
    expect(gymsToAsk({ name: '', exercises: [] }, [gym('a')])).toEqual([]);
    expect(gymsToAsk({ name: '', exercises: [] }, [gym('a'), gym('b')])).toHaveLength(2);
    expect(gymsToAsk(formOf(plan), [gym('home'), gym('b')])).toEqual([]);
  });

  test('knows a change, and a link that is not a web address', () => {
    expect(hasChanges(formOf(plan), plan)).toBe(false);
    expect(hasChanges({ ...formOf(plan), name: 'Pull' }, plan)).toBe(true);
    expect(badLink([planned('a', { linkUrl: ' ' }), planned('b', { linkUrl: 'example' })])?.id).toBe('b');
  });
});

describe('the exercises', () => {
  test('each is added once, with a set of 8 to 12', () => {
    const [first, second] = library;
    const added = adding([planned('a')], [first!, second!], ids());
    expect(added.map(({ exercise }) => exercise.id)).toEqual([first!.id, second!.id]);
    expect(added[1]!.setTargets).toMatchObject([{ setNumber: 1, minReps: 8, maxReps: 12 }]);
  });

  test('a superset is gathered where its first is', () => {
    const all = ['a', 'b', 'c', 'd'].map((id) => planned(id));
    expect(names(grouping(all, new Set(['b', 'd']), 'x'))).toBe('a b:x d:x c');
    expect(names(grouping(all, new Set(['b']), 'x'))).toBe('a b c d');
  });

  test('one left on its own is no longer in a superset', () => {
    const all = [inGroup('a', 'x'), inGroup('b', 'x'), planned('c')];
    expect(names(removing(all, 'a'))).toBe('b c');
    expect(names(leavingSuperset(all, 'a'))).toBe('a b c');
    expect(names(grouping(all, new Set(['b', 'c']), 'y'))).toBe('a b:y c:y');
  });

  test('a superset moves together, and nothing lands inside another', () => {
    const all = [planned('a'), inGroup('b', 'x'), inGroup('c', 'x'), planned('d')];
    expect(names(moving(all, [0], 4))).toBe('b:x c:x d a');
    expect(names(moving(all, [1], 3))).toBe('a c:x b:x d');
    expect(names(moving(all, [1], 0))).toBe('b:x c:x a d');
    expect(names(moving(all, [2], 4))).toBe('a d b:x c:x');
    expect(names(moving(all, [0], 2))).toBe('b:x c:x a d');
    expect(names(moving(all, [3], 2))).toBe('a d b:x c:x');
  });
});

describe('the sets', () => {
  test('another asks for what the last did, and the rest are numbered again', () => {
    const two = addingSet([target({ minReps: 5, maxReps: 7, rirTarget: 2, setType: 'drop' })], ids());
    expect(two[1]).toEqual({ id: 'new-1', setNumber: 2, setType: 'standard', minReps: 5, maxReps: 7, rirTarget: 2 });
    expect(deletingSet(two, 'set')).toMatchObject([{ id: 'new-1', setNumber: 1 }]);
  });

  test('reps are a whole number from 1', () => {
    expect(['', '0', ' 12 ', '1.5', '4000'].map(typedReps)).toEqual([undefined, 1, 12, undefined, 999]);
  });

  test('a kind starts with a plan', () => {
    expect(withKind(target(), 'drop')).toMatchObject({ setType: 'drop', dropCount: 2 });
    expect(withKind(target({ miniSetCount: 5 }), 'myo')).toMatchObject({ miniSetCount: 5 });
    expect(withKind(target({ minReps: 8 }), 'amrap')).toMatchObject({ amrapTargetReps: 8 });
    expect(withKind(target(), 'hold')).toMatchObject({ holdSeconds: 30 });
  });

  test('a rest from an import is still offered', () => {
    expect(restChoices(planned('a', { restSeconds: 100 }))).toContain(100);
  });
});

describe('the weeks', () => {
  const exercise = planned('a', {
    setTargetsByMicrocycle: [
      { fromMicrocycle: 9, setTargets: [target(), target({ id: 'b' }), target({ id: 'c' })] },
      { fromMicrocycle: 2, setTargets: [target(), target({ id: 'b' })] },
    ],
  });

  test('each runs until the next', () => {
    expect(weekSegments(exercise)).toEqual([{ from: 1, through: 1, sets: 1 }, { from: 2, through: 8, sets: 2 }, { from: 9, through: undefined, sets: 3 }]);
    expect(weekSegments(planned('a'))).toEqual([]);
  });

  test('a new one follows the last and starts from its targets', () => {
    const weeks = addingWeek(exercise, ids());
    expect(weeks.map(({ fromMicrocycle }) => fromMicrocycle)).toEqual([2, 9, 10]);
    expect(weeks[2]!.setTargets.map(({ id }) => id)).toEqual(['new-1', 'new-2', 'new-3']);
    expect(weekSpan(weeks, 1)).toEqual({ min: 3, max: 9 });
    expect(weekSpan(weeks, 2)).toEqual({ min: 10, max: 52 });
  });

  test('fills a gap when week 52 is taken, until there is none', () => {
    const week = (fromMicrocycle: number) => ({ fromMicrocycle, setTargets: [] });
    expect(nextWeek([])).toBe(2);
    expect(nextWeek([week(2), week(52)])).toBe(3);
    expect(nextWeek(Array.from({ length: 51 }, (_, index) => week(index + 2)))).toBeUndefined();
  });

  test('only its own targets change', () => {
    const changed = withTargets(exercise, 2, () => []);
    expect(changed.setTargetsByMicrocycle.map(({ setTargets }) => setTargets.length)).toEqual([3, 0]);
    expect(changed.setTargets).toHaveLength(1);
  });
});

describe('the words', () => {
  test('a set past its reps', () => {
    const say = (over: Partial<SetTarget>) => setSummary(target({ minReps: 8, maxReps: 8, ...over }), settings);
    expect(say({})).toBeUndefined();
    expect(say({ setType: 'drop', dropCount: 2 })).toBe('8 reps, then −20% ×2 to failure');
    expect(say({ setType: 'drop', dropCount: 1, dropReps: 6, maxReps: 10 })).toBe('8–10 reps, then −20% ×1, 6 reps each');
    expect(say({ setType: 'myo', miniSetCount: 3 })).toMatch(/^3 mini-sets, \d+ s breath$/);
    expect(say({ setType: 'failure', amrapTargetReps: 12 })).toBe('As many as possible, target 12');
    expect(say({ setType: 'partials' })).toBe('8 reps, then partials to failure');
    expect(say({ setType: 'hold', holdSeconds: 30 })).toBe('8 reps, then a 30 s hold');
    expect(kindChip(target({ setType: 'amrap', amrapTargetReps: 8 }))).toBe('Failure 8+');
    expect([rirText(5), rirText(6)]).toEqual(['5', '6+']);
  });

  test('the plan and its weeks', () => {
    const exercise = planned('a', {
      warmupSetCount: 3, restSeconds: 120, substituteExerciseIds: ['b', 'c'], notes: 'x', linkUrl: 'https://a.example',
      setTargetsByMicrocycle: [{ fromMicrocycle: 2, setTargets: [target(), target({ id: 'b' })] }],
    });
    expect(planSummary(exercise)).toBe('3 warm-ups · 2:00 rest · 2 alternatives · notes · link · varies by week');
    expect(planSummary(planned('a'))).toBeUndefined();
    expect(weeksSummary(exercise)).toBe('Week 1: 1 set · From week 2: 2 sets');
    expect(weeksSummary(planned('a'))).toBe('Same every week');
  });
});
