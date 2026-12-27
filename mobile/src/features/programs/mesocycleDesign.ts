/** Laying out a mesocycle's days (`mesocycle_design.dart`). */
import type { Mesocycle, WorkoutTemplate, WorkoutTemplateExercise } from '@/models/training';

import { isRest } from './schedule';

/** The colors a mesocycle can have, as stored. The first is the accent. */
export const mesocycleColors = ['#000000', '#FF3B30', '#FF9500', '#FFCC00', '#34C759', '#007AFF', '#AF52DE'] as const;

/** The SF Symbols a mesocycle can have. */
export const mesocycleIcons = [
  'flag.pattern.checkered', 'arcade.stick', 'gamecontroller', 'figure.walk', 'airplane.up.right', 'sailboat.fill', 'gauge.with.dots.needle.bottom.100percent',
] as const;

export const mostCycles = 16;

/** What a day is called until the user names it, in their language: "Rest Day", and "Workout A" for a letter. */
export type DayNames = { restDay: string; workout: (letter: string) => string };

type Made = { uid: string; now: Date; newId: () => string };

const restDay = (authorId: string, name: string, { now, newId }: Pick<Made, 'now' | 'newId'>): WorkoutTemplate => ({
  workoutId: newId(), authorId, name, dateCreated: now, dateModified: now, exercises: [],
});

/** Eight weeks of one rest day, to build on. */
export const newMesocycle = (name: string, names: DayNames, made: Made): Mesocycle => ({
  id: made.newId(), authorId: made.uid, name, icon: mesocycleIcons[0], colour: mesocycleColors[0], numMicrocycles: 8, deload: 'none', periodisation: false,
  workoutTemplates: [restDay(made.uid, names.restDay, made)], dateCreated: made.now, dateModified: made.now,
});

/** A, B … Z, then A1, B1 … */
export function workoutLetter(index: number): string {
  const letter = String.fromCharCode(65 + (index % 26));
  return index < 26 ? letter : `${letter}${Math.floor(index / 26)}`;
}

/** Whether a name was made here and not by the user. The English ones are from before they were translated. */
function isGenerated(name: string, days: number, names: DayNames): boolean {
  const trimmed = name.trim();
  return (
    ['Rest', 'Rest Day', names.restDay].includes(trimmed) ||
    /^Workout \p{L}$/u.test(trimmed) ||
    Array.from({ length: days + 1 }, (_, index) => names.workout(workoutLetter(index))).includes(trimmed)
  );
}

/** Days still on a made name are named for what they now are, the workouts lettered in order. */
export function withDayNames(mesocycle: Mesocycle, names: DayNames): Mesocycle {
  const { workoutTemplates: days } = mesocycle;
  let workouts = 0;
  return {
    ...mesocycle,
    workoutTemplates: days.map((day) => {
      const name = isRest(day) ? names.restDay : names.workout(workoutLetter(workouts++));
      return isGenerated(day.name, days.length, names) ? { ...day, name } : day;
    }),
  };
}

const withDays = (mesocycle: Mesocycle, workoutTemplates: WorkoutTemplate[], names: DayNames) => withDayNames({ ...mesocycle, workoutTemplates }, names);

/** With a rest day at the end. */
export const addingDay = (mesocycle: Mesocycle, names: DayNames, made: Pick<Made, 'now' | 'newId'>) =>
  withDays(mesocycle, [...mesocycle.workoutTemplates, restDay(mesocycle.authorId, names.restDay, made)], names);

/** Without the day, unless it is the last one. */
export const removingDay = (mesocycle: Mesocycle, dayId: string, names: DayNames) =>
  mesocycle.workoutTemplates.length < 2 ? mesocycle : withDays(mesocycle, mesocycle.workoutTemplates.filter(({ workoutId }) => workoutId !== dayId), names);

const changingDay = (mesocycle: Mesocycle, dayId: string, change: (day: WorkoutTemplate) => WorkoutTemplate) =>
  mesocycle.workoutTemplates.map((day) => (day.workoutId === dayId ? change(day) : day));

export const renamingDay = (mesocycle: Mesocycle, dayId: string, name: string): Mesocycle => ({
  ...mesocycle,
  workoutTemplates: changingDay(mesocycle, dayId, (day) => ({ ...day, name })),
});

/** A rest day given exercises becomes a workout, and the reverse. */
export const settingExercises = (
  mesocycle: Mesocycle, dayId: string, change: (exercises: readonly WorkoutTemplateExercise[]) => WorkoutTemplateExercise[], names: DayNames,
) => withDays(mesocycle, changingDay(mesocycle, dayId, (day) => ({ ...day, exercises: change(day.exercises) })), names);

export const movingDays = (mesocycle: Mesocycle, days: WorkoutTemplate[], names: DayNames) => withDays(mesocycle, days, names);

/** Rest days alone leave nothing to train. */
export const hasWorkoutDay = ({ workoutTemplates }: Mesocycle) => workoutTemplates.some((day) => !isRest(day));

export const isChanged = (mesocycle: Mesocycle, opened: Mesocycle) => JSON.stringify(mesocycle) !== JSON.stringify(opened);
