import type { Mesocycle, SetTarget, WorkoutTemplate, WorkoutTemplateExercise } from '@/models/training';

import { systemExercises } from './exercises';
import { prebuiltMesocycles, prebuiltWorkouts } from './prebuilt';
import {
  alternativeNames, findPlan, findWorkouts, mesocycleDays, muscleTags, planLink, plannedMuscles, plannedSetsText, repsText, setupText, supersetLetters, targetsIn, targetsText,
} from './workouts';

const at = new Date(2026, 11, 26);
const dates = { dateCreated: at, dateModified: at };
const target = (change: Partial<SetTarget> = {}): SetTarget => ({ id: 't', setNumber: 1, setType: 'standard', minReps: 8, maxReps: 12, ...change });
const bench = systemExercises().find(({ id }) => id === 'system-barbell-bench-press')!;
const planned = (change: Partial<WorkoutTemplateExercise> = {}): WorkoutTemplateExercise => ({
  id: 'e', exercise: bench, setTargets: [target(), target()], setRestTimers: true, substituteExerciseIds: [], setTargetsByMicrocycle: [], ...change,
});
const workout = (workoutId: string, name = workoutId, exercises = [planned()]): WorkoutTemplate => ({ workoutId, name, authorId: 'me', exercises, ...dates });
const block = (id: string, workoutTemplates: WorkoutTemplate[]): Mesocycle => ({
  id, name: id, authorId: 'me', icon: 'dumbbell', colour: '#FF0000', numMicrocycles: 4, deload: 'none', periodisation: false, workoutTemplates, ...dates,
});

it('reads every workout and mesocycle that comes with the app', () => {
  expect([prebuiltWorkouts().length, prebuiltMesocycles().length]).toEqual([
    jest.requireActual('@contracts/catalogue/PrebuiltWorkouts.json').workouts.length,
    jest.requireActual('@contracts/catalogue/PrebuiltMesocycles.json').mesocycles.length,
  ]);
  const [first] = prebuiltMesocycles();
  expect(first?.workoutTemplates.map(({ exercises }) => exercises.length > 0)).toEqual([true, true, true, true, true, true, false]);
  expect(first?.workoutTemplates[6]).toMatchObject({ workoutId: 'program-push-pull-legs-rest-6', name: 'Rest Day' });
});

it('finds workouts, and the days of a mesocycle that have exercises', () => {
  expect(findWorkouts([workout('mine', 'Push Day Z')], 'push day z')[0]?.workoutId).toBe('mine');
  const cycles = [block('B', [workout('legs', 'Legs'), workout('rest', 'Rest', [])]), block('A', [workout('pull', 'Pull')])];
  expect(mesocycleDays(cycles).map(({ mesocycle, days }) => [mesocycle.id, days.length])).toEqual([['A', 1], ['B', 1]]);
  expect(mesocycleDays(cycles, 'legs').map(({ mesocycle }) => mesocycle.id)).toEqual(['B']);
});

it('opens a day from the mesocycle it was picked in, when two hold it', () => {
  const mesocycles = [block('first', [workout('day', 'Old')]), block('second', [workout('day', 'New')])];
  expect(findPlan({ workouts: [], mesocycles }, 'day', 'second')).toMatchObject({ plan: { name: 'New' }, mesocycle: { id: 'second' } });
  expect(findPlan({ workouts: [], mesocycles }, 'day')?.mesocycle?.id).toBe('first');
  expect(findPlan({ workouts: [workout('day', 'Mine')], mesocycles }, 'day')).toEqual({ plan: workout('day', 'Mine') });
  expect(findPlan({ workouts: [], mesocycles }, 'workout-push-1')?.plan.name).toBe('Push Day A');
  expect(findPlan({ workouts: [], mesocycles }, 'gone')).toBeUndefined();
});

it('takes a microcycle’s targets from the latest change before it', () => {
  const later = [target({ minReps: 5, maxReps: 5 })];
  const exercise = planned({ setTargetsByMicrocycle: [{ fromMicrocycle: 4, setTargets: [] }, { fromMicrocycle: 2, setTargets: later }] });
  expect(targetsIn(exercise, 1)).toBe(exercise.setTargets);
  expect(targetsIn(exercise)).toBe(exercise.setTargets);
  expect(targetsIn(exercise, 3)).toBe(later);
  expect(targetsIn(exercise, 4)).toEqual([]);
});

it('says what the sets ask for', () => {
  expect(targetsText([target({ rirTarget: 2 }), target({ minReps: 6, rirTarget: 1 })])).toBe('2 sets · 6–12 · RIR 1–2');
  expect(targetsText([target({ minReps: undefined, maxReps: undefined })])).toBe('1 set');
  expect(targetsText([target({ maxReps: undefined })])).toBe('1 set · 8+');
  expect([target({ minReps: 8, maxReps: 8 }), target({ minReps: undefined }), target({ maxReps: undefined }), target({ minReps: undefined, maxReps: undefined })].map(repsText)).toEqual([
    '8 reps', '1–12 reps', '8+ reps', 'No target set',
  ]);
  expect(setupText(planned({ warmupSetCount: 3, restSeconds: 120 }))).toBe('3 warm-ups · Rest 2:00');
  expect(setupText(planned({ warmupSetCount: 0, restSeconds: 0 }))).toBe('');
});

it('counts a set as one for its primary muscles and half for its secondary ones', () => {
  const muscles = Object.fromEntries(plannedMuscles([planned({ setTargets: [target(), target(), target()] })]).map(({ muscle, sets }) => [muscle, sets]));
  expect(muscles['chest']).toBe(3);
  expect(Object.values(muscles)).toContain(1.5);
  expect(plannedMuscles([planned({ setTargets: [] })])).toEqual([]);
  expect([plannedSetsText(1), plannedSetsText(2.5)]).toEqual(['1 set', '2.5 sets']);
  expect(muscleTags(workout('w'))[0]).toMatchObject({ muscle: 'chest', isPrimary: true });
});

it('letters the supersets, and names the alternatives that still exist', () => {
  const groups = ['x', undefined, 'y', 'x', 'alone', 'y'].map((supersetGroupId) => planned({ supersetGroupId }));
  expect([...supersetLetters(groups)]).toEqual([['x', 'A'], ['y', 'B']]);
  expect(alternativeNames(planned({ substituteExerciseIds: ['gone', bench.id] }), systemExercises())).toEqual([bench.name]);
});

it('takes only a web link', () => {
  expect(planLink(planned({ linkUrl: ' https://example.com/bench ' }))).toBe('https://example.com/bench');
  expect(['javascript:alert(1)', 'https://', 'bench', undefined].map((linkUrl) => planLink(planned({ linkUrl })))).toEqual([undefined, undefined, undefined, undefined]);
});
