import { sampleWorkout } from '@/sample/workout';
import type { WorkoutExercise, WorkoutSet } from '@/models/training';

import { figures, kindChip, logTitle, nextSetText, planSummary, reasonText, subSetsDeleted, targetPlaceholder } from './text';

const exercise = sampleWorkout(new Date(2026, 11, 26, 18)).tracker.session.exercises[0]!;
const [warmUp, first] = exercise.sets as [WorkoutSet, WorkoutSet];
const kg = { weight: 'kilograms', distance: 'meters' } as const;
const set = (id: string, fields: Partial<WorkoutSet>): WorkoutSet => ({ ...first, id, ...fields });
const doing = (...sets: WorkoutSet[]): WorkoutExercise => ({ ...exercise, sets });

it('words a set in its exercise’s mode and unit', () => {
  expect(figures(set('a', { weightKg: 62.5, reps: 8 }), 'weightReps', kg)).toBe('62.5 kg × 8');
  expect(figures(set('a', { weightKg: 45.3592, reps: 8 }), 'weightReps', { ...kg, weight: 'pounds' })).toBe('100 lb × 8');
  expect(figures(set('a', { weightKg: undefined, reps: 1 }), 'weightReps', kg)).toBe('1 rep');
  expect(figures(set('a', { weightKg: 60, reps: undefined }), 'weightReps', kg)).toBeUndefined();
  expect(figures(set('a', { distanceMeters: 400, durationSec: 90 }), 'distanceTime', kg)).toBe('400 m · 1:30');
});

it('names what the button logs', () => {
  expect(logTitle(warmUp, exercise, kg)).toBe('Log warm-up · 36 kg × 5');
  expect(logTitle(first, exercise, kg)).toBe('Log set 1 · 60 kg × 11');
  expect(logTitle(set('a', { kind: 'amrap', reps: undefined }), exercise, kg)).toBe('Log failure set');
  expect(logTitle(set('b', { parentSetId: first.id, kind: 'drop', weightKg: 48, reps: 8 }), exercise, kg)).toBe('Log drop set · 48 kg × 8');
});

it('marks the kinds of set', () => {
  const toFailure = set('a', { kind: 'amrap', targetReps: 8, reps: undefined });
  expect(kindChip(toFailure)).toBe('Failure 8+');
  expect(targetPlaceholder(toFailure)).toBe('8+');
  expect(targetPlaceholder({ ...toFailure, reps: 9 })).toBeUndefined();
  expect(kindChip(set('b', { parentSetId: 'a', kind: 'partials' }))).toBe('Partials');
  expect(kindChip(first)).toBeUndefined();
});

it('tells the plan until a working set is logged', () => {
  const parent = set('a', { weightKg: 100, reps: 8, kind: 'drop' });
  const drops = [80, 64].map((weightKg, i) => set(`d${i}`, { parentSetId: 'a', kind: 'drop', weightKg, reps: undefined }));
  const plan = doing(parent, ...drops);
  expect(planSummary(plan, 'kilograms')).toBe('Set 1 is a drop set from your plan: 100 × 8, then 80 and 64 to failure, no rest between.');
  expect(planSummary(doing({ ...parent, completedAt: new Date() }, ...drops), 'kilograms')).toBeUndefined();
  expect(planSummary(doing(first), 'kilograms')).toBeUndefined();
  expect(subSetsDeleted(parent, plan)).toBe('This also deletes its 2 drop sets.');
});

it('says why the numbers changed', () => {
  expect(reasonText({ rationale: 'progressWeight', changeKg: 2.5, lastMinReps: 5 }, 'kilograms')).toBe('+2.5 kg today. You hit 5 reps on every working set last time.');
  expect(reasonText({ rationale: 'deload', changeKg: -5 }, 'kilograms')).toMatch(/^−5 kg today/);
  expect(reasonText({ rationale: 'addReps', addedReps: 1 }, 'kilograms')).toMatch(/^\+1 rep today/);
});

it('says what comes after a rest', () => {
  const { tracker, surroundings } = sampleWorkout(new Date(2026, 11, 26, 18));
  const name = exercise.name;
  expect(nextSetText(tracker, surroundings)).toBe(`Next: ${name}, 36 kg × 5`);
  const only = (...exercises: WorkoutExercise[]) => ({ ...tracker, cardId: undefined, session: { ...tracker.session, exercises } });
  expect(nextSetText(only(doing({ ...first, weightKg: undefined, reps: undefined })), surroundings)).toBe(`Next: ${name}`);
  expect(nextSetText(only(doing({ ...first, completedAt: new Date() })), surroundings)).toBe('Rest complete');
});
