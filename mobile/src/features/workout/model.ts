import type { ImageSourcePropType } from 'react-native';

/**
 * The active workout's rules for weight-and-reps exercises, as the SwiftUI app and Flutter have
 * them (`ActiveWorkout.swift` at tag `swift-final`, `app/packages/training_rules`). Pure: the
 * time is always passed in. Supersets, drop sets and the other tracking modes come with the port.
 */

export type LastSet = { weightKg: number; reps: number; rir?: number };

export type WorkoutSet = {
  id: string;
  isWarmup: boolean;
  weightKg?: number;
  reps?: number;
  rir?: number;
  completedAt?: number;
  last?: LastSet;
};

export type Exercise = {
  id: string;
  name: string;
  image: ImageSourcePropType;
  restSeconds: number;
  progressionNote?: string;
  sets: WorkoutSet[];
};

export type Rest = { setId: string; startedAt: number; endsAt: number; isOver: boolean };
export type Field = 'weight' | 'reps';
export type Keypad = { setId: string; field: Field; text: string; replacesOnNextKey: boolean };

export type Workout = {
  name: string;
  startedAt: number;
  exercises: Exercise[];
  currentExerciseId: string;
  rest?: Rest;
  keypad?: Keypad;
};

export type Slot =
  | { kind: 'log'; setId: string }
  | { kind: 'skipRest'; endsAt: number }
  | { kind: 'next'; exerciseId: string }
  | { kind: 'finish' };

export type Action =
  | { type: 'selectExercise'; exerciseId: string }
  | { type: 'log'; setId: string; now: number }
  | { type: 'unlog'; setId: string }
  | { type: 'addSet' }
  | { type: 'deleteSet'; setId: string }
  | { type: 'fillFromLast'; setId: string }
  | { type: 'correctReps'; setId: string; delta: number }
  | { type: 'toggleRir'; setId: string; rir: number }
  | { type: 'dismissNote' }
  | { type: 'skipRest' }
  | { type: 'addRest'; seconds: number }
  | { type: 'restEnded'; now: number }
  | { type: 'openKeypad'; setId: string; field: Field }
  | { type: 'closeKeypad' }
  | { type: 'key'; key: string }
  | { type: 'backspace' }
  | { type: 'nextField' }
  | { type: 'step'; direction: 1 | -1 };

/** Reps in reserve a set can be given; the last stands for six or more. */
export const rirChoices = [0, 1, 2, 3, 4, 5, 6] as const;
export const rirText = (rir: number) => (rir >= 6 ? '6+' : `${rir}`);

const weightStepKg = 2.5;
const warmupRestSeconds = 60;
const minimumReps = 1;

export function startWorkout(plan: { name: string; exercises: Exercise[] }, now: number): Workout {
  const first = plan.exercises[0];
  if (!first) throw new Error('A workout needs at least one exercise');
  return { name: plan.name, startedAt: now, exercises: plan.exercises, currentExerciseId: first.id };
}

// Reading

export const currentExercise = (workout: Workout): Exercise | undefined =>
  workout.exercises.find((exercise) => exercise.id === workout.currentExerciseId);

export function findSet(workout: Workout, setId: string): { exercise: Exercise; set: WorkoutSet } | undefined {
  for (const exercise of workout.exercises) {
    const set = exercise.sets.find((candidate) => candidate.id === setId);
    if (set) return { exercise, set };
  }
  return undefined;
}

/** A working set's number, leaving warm-ups out of the count. */
export const workingSetNumber = (exercise: Exercise, setId: string) =>
  exercise.sets.filter((set) => !set.isWarmup).findIndex((set) => set.id === setId) + 1;

export const isReady = (set: WorkoutSet) => set.weightKg !== undefined && (set.reps ?? 0) >= minimumReps;

const nextOpenSet = (exercise: Exercise) => exercise.sets.find((set) => set.completedAt === undefined);

/** What the one button at the foot of the tracker does now. A running rest comes first. */
export function primarySlot(workout: Workout): Slot {
  if (workout.rest && !workout.rest.isOver) return { kind: 'skipRest', endsAt: workout.rest.endsAt };
  const index = workout.exercises.findIndex((exercise) => exercise.id === workout.currentExerciseId);
  const open = workout.exercises[index] && nextOpenSet(workout.exercises[index]);
  if (open) return { kind: 'log', setId: open.id };
  // The next unfinished exercise after this one, then any skipped before it.
  const following = [...workout.exercises.slice(index + 1), ...workout.exercises.slice(0, Math.max(index, 0))];
  const next = following.find((exercise) => nextOpenSet(exercise));
  return next ? { kind: 'next', exerciseId: next.id } : { kind: 'finish' };
}

/** The set to correct: the last one logged, while the rest it started runs. */
export const correctionTarget = (workout: Workout) =>
  workout.rest && !workout.rest.isOver ? findSet(workout, workout.rest.setId) : undefined;

export function progress(exercise: Exercise): { done: number; total: number; fraction: number } {
  const working = exercise.sets.filter((set) => !set.isWarmup);
  const done = working.filter((set) => set.completedAt !== undefined).length;
  return { done, total: working.length, fraction: working.length ? done / working.length : 0 };
}

// Writing

const updateSet = (workout: Workout, setId: string, change: (set: WorkoutSet) => WorkoutSet): Workout => ({
  ...workout,
  exercises: workout.exercises.map((exercise) =>
    exercise.sets.some((set) => set.id === setId)
      ? { ...exercise, sets: exercise.sets.map((set) => (set.id === setId ? change(set) : set)) }
      : exercise,
  ),
});

const updateCurrent = (workout: Workout, change: (exercise: Exercise) => Exercise): Workout => ({
  ...workout,
  exercises: workout.exercises.map((exercise) => (exercise.id === workout.currentExerciseId ? change(exercise) : exercise)),
});

const parse = (text: string): number | undefined => (text === '' ? undefined : Number(text));

export const fieldText = (set: WorkoutSet, field: Field): string => {
  const value = field === 'weight' ? set.weightKg : set.reps;
  return value === undefined ? '' : `${value}`;
};

function openKeypad(workout: Workout, setId: string, field: Field): Workout {
  const found = findSet(workout, setId);
  if (!found) return workout;
  return { ...workout, keypad: { setId, field, text: fieldText(found.set, field), replacesOnNextKey: true } };
}

/** Puts what is typed into the set. A logged set never loses its reps to a half-typed number. */
function commit(workout: Workout, keypad: Keypad): Workout {
  const typed = parse(keypad.text);
  const next = { ...workout, keypad };
  return updateSet(next, keypad.setId, (set) => {
    if (keypad.field === 'weight') return { ...set, weightKg: typed };
    if (set.completedAt !== undefined && (typed ?? 0) < minimumReps) return set;
    return { ...set, reps: typed };
  });
}

const isValid = (text: string, field: Field) => (field === 'reps' ? /^\d{1,3}$/ : /^\d{1,4}(\.\d{0,2})?$/).test(text);

export function reduce(workout: Workout, action: Action): Workout {
  switch (action.type) {
    case 'selectExercise':
      return { ...workout, currentExerciseId: action.exerciseId, keypad: undefined };

    case 'log': {
      const found = findSet(workout, action.setId);
      if (!found || found.set.completedAt !== undefined || !isReady(found.set)) return workout;
      const seconds = found.set.isWarmup ? warmupRestSeconds : found.exercise.restSeconds;
      return {
        ...updateSet(workout, action.setId, (set) => ({ ...set, completedAt: action.now })),
        keypad: undefined,
        rest: { setId: action.setId, startedAt: action.now, endsAt: action.now + seconds * 1000, isOver: false },
      };
    }

    case 'unlog': {
      const next = updateSet(workout, action.setId, (set) => ({ ...set, completedAt: undefined, rir: undefined }));
      return workout.rest?.setId === action.setId ? { ...next, rest: undefined } : next;
    }

    case 'addSet':
      return updateCurrent(workout, (exercise) => {
        const previous = exercise.sets.at(-1);
        const taken = exercise.sets.map((set) => Number(set.id.split('-').at(-1)));
        return {
          ...exercise,
          sets: [
            ...exercise.sets,
            {
              id: `${exercise.id}-${Math.max(0, ...taken) + 1}`,
              isWarmup: false,
              weightKg: previous?.weightKg,
              reps: previous?.reps,
            },
          ],
        };
      });

    case 'deleteSet':
      return {
        ...updateCurrent(workout, (exercise) => ({ ...exercise, sets: exercise.sets.filter((set) => set.id !== action.setId) })),
        rest: workout.rest?.setId === action.setId ? undefined : workout.rest,
        keypad: workout.keypad?.setId === action.setId ? undefined : workout.keypad,
      };

    case 'fillFromLast':
      return updateSet(workout, action.setId, (set) =>
        set.last && set.completedAt === undefined ? { ...set, weightKg: set.last.weightKg, reps: set.last.reps } : set,
      );

    case 'correctReps':
      return updateSet(workout, action.setId, (set) =>
        set.reps === undefined ? set : { ...set, reps: Math.max(minimumReps, set.reps + action.delta) },
      );

    case 'toggleRir':
      return updateSet(workout, action.setId, (set) => ({ ...set, rir: set.rir === action.rir ? undefined : action.rir }));

    case 'dismissNote':
      return updateCurrent(workout, (exercise) => ({ ...exercise, progressionNote: undefined }));

    case 'skipRest':
      return { ...workout, rest: undefined };

    case 'addRest':
      return workout.rest && !workout.rest.isOver
        ? { ...workout, rest: { ...workout.rest, endsAt: workout.rest.endsAt + action.seconds * 1000 } }
        : workout;

    case 'restEnded':
      return workout.rest && action.now >= workout.rest.endsAt ? { ...workout, rest: { ...workout.rest, isOver: true } } : workout;

    case 'openKeypad':
      return openKeypad(workout, action.setId, action.field);

    case 'closeKeypad':
      return { ...workout, keypad: undefined };

    case 'key': {
      const { keypad } = workout;
      if (!keypad) return workout;
      const base = keypad.replacesOnNextKey ? '' : keypad.text;
      const text = action.key === '.' ? `${base || '0'}.` : base + action.key;
      return isValid(text, keypad.field) ? commit(workout, { ...keypad, text, replacesOnNextKey: false }) : workout;
    }

    case 'backspace': {
      const { keypad } = workout;
      if (!keypad) return workout;
      const text = keypad.replacesOnNextKey ? '' : keypad.text.slice(0, -1);
      return commit(workout, { ...keypad, text, replacesOnNextKey: false });
    }

    case 'nextField':
      return workout.keypad?.field === 'weight' ? openKeypad(workout, workout.keypad.setId, 'reps') : workout;

    case 'step': {
      const { keypad } = workout;
      if (keypad?.field !== 'weight') return workout;
      const current = (parse(keypad.text) ?? 0) / weightStepKg;
      // To the next loadable weight, so 61 goes to 62.5 rather than 63.5.
      const steps = action.direction > 0 ? Math.floor(current) + 1 : Math.ceil(current) - 1;
      return commit(workout, { ...keypad, text: `${Math.max(0, steps * weightStepKg)}`, replacesOnNextKey: true });
    }
  }
}
