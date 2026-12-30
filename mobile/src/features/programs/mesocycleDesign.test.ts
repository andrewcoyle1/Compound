import { exerciseLibrary } from '@/features/library/exercises';
import { type Mesocycle, type WorkoutTemplateExercise, mesocycle as model } from '@/models/training';

import {
  type DayNames, addingDay, hasWorkoutDay, isChanged, movingDays, newMesocycle, removingDay, renamingDay, settingExercises, withDayNames, workoutLetter,
} from './mesocycleDesign';

const now = new Date(2026, 11, 26, 19);
let made = 0;
const newId = () => `new-${++made}`;
const spanish: DayNames = { restDay: 'Día de descanso', workout: (letter) => `Entrenamiento ${letter}` };
const english: DayNames = { restDay: 'Rest Day', workout: (letter) => `Workout ${letter}` };
const exercise: WorkoutTemplateExercise = {
  id: 'one', exercise: exerciseLibrary([])[0]!, setTargets: [], setRestTimers: false, substituteExerciseIds: [], setTargetsByMicrocycle: [],
};
const names = ({ workoutTemplates }: Mesocycle) => workoutTemplates.map(({ name }) => name);
const start = newMesocycle('Block', english, { uid: 'me', now, newId });
const dayId = (mesocycle: Mesocycle, index: number) => mesocycle.workoutTemplates[index]!.workoutId;
const train = (mesocycle: Mesocycle, index: number, dayNames = english) => settingExercises(mesocycle, dayId(mesocycle, index), () => [exercise], dayNames);
const withDay = (mesocycle: Mesocycle, dayNames = english) => addingDay(mesocycle, dayNames, { now, newId });

test('a new one is eight weeks of a rest day, and reads back as it was made', () => {
  expect(start).toMatchObject({ authorId: 'me', name: 'Block', numMicrocycles: 8, deload: 'none', icon: 'flag.pattern.checkered', colour: '#000000' });
  expect(names(start)).toEqual(['Rest Day']);
  expect(model.decode(model.encode(start))).toMatchObject({ id: start.id, workoutTemplates: [{ name: 'Rest Day', authorId: 'me' }] });
});

test('days are lettered as they become workouts, and rest days take no letter', () => {
  const three = withDay(withDay(start));
  const push = train(train(three, 0), 2);
  expect(names(push)).toEqual(['Workout A', 'Rest Day', 'Workout B']);
  expect(names(train(push, 1))).toEqual(['Workout A', 'Workout B', 'Workout C']);
  expect(names(removingDay(push, dayId(push, 0), english))).toEqual(['Rest Day', 'Workout A']);
  expect(names(settingExercises(push, dayId(push, 0), () => [], english))).toEqual(['Rest Day', 'Rest Day', 'Workout A']);
  expect(names(movingDays(push, [...push.workoutTemplates].reverse(), english))).toEqual(['Workout A', 'Rest Day', 'Workout B']);
});

test('a name the user gave stays', () => {
  const two = train(withDay(start), 0);
  const named = renamingDay(two, dayId(two, 0), 'Workout Push A');
  expect(names(train(withDay(named), 1))).toEqual(['Workout Push A', 'Workout B', 'Rest Day']);
});

test('English names from before the language changed are named again', () => {
  expect(names(withDayNames(train(withDay(start), 0), spanish))).toEqual(['Entrenamiento A', 'Día de descanso']);
});

test('the last day stays', () => {
  expect(removingDay(start, dayId(start, 0), english)).toBe(start);
});

test('there must be something to train, and a change is noticed', () => {
  expect(hasWorkoutDay(start)).toBe(false);
  expect(hasWorkoutDay(train(start, 0))).toBe(true);
  expect(isChanged(start, { ...start })).toBe(false);
  expect(isChanged(train(start, 0), start)).toBe(true);
});

test('letters go on past Z', () => {
  expect([0, 25, 26, 53].map(workoutLetter)).toEqual(['A', 'Z', 'A1', 'B2']);
});
