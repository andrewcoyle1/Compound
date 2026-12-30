/**
 * The workout under way (`active_session_controller.dart`): logging, editing and correcting its sets, its
 * exercises, the rest and the pause. Pure: what it depends on, the time and new ids are passed in.
 */
import {
  type ProgressionSuggestion, type SetProblem, type SetTypeChoice, type SlotAction, type SubSetKind, type SuggestedSet, RIR_CHOICES, addingSubSet, adjustRemaining,
  changingSetType, dropWeightKg, exactRirChoice, fillingFromPrevious, focusAfterLogging, focusWhenRestEnds, fullyCompletedSetCount, historyKeyFor, idsRemovedByDeleting,
  joiningSides, latestCompletedSet, logSet, movingBlock, pairedSetCount, primaryAction, propagatingEdit, restAnchor, roundedDeloadWeight, rpeFromRir, setProblem, slotAction,
  splittingSides, stampingSet, weightToKg,
} from '@maths';
import type * as rules from '@maths';

import type { GymProfile } from '@/models/gym';
import type { Exercise, SetTarget, WorkoutExercise, WorkoutSession, WorkoutSet, WorkoutSettings } from '@/models/training';

import { lastTimes, suggestionsFor } from './history';
import { type EntryUnits, type Keypad, type SetField, type Typed, backspaced, fieldsOf, opened, showing, signed, stepped, typed } from './keypad';
import { type UnitPreference, exerciseStep, isAssisted, machineBaseKg, roundingFor, variationsOf, weightUnitFor, withMachineBase } from './load';
import { addedExercise, swapped, swappedInPlace, withAnotherSet } from './plan';
import { activeVariation, occurrenceOf, rulesExercise, rulesSession, rulesSet, rulesSettings, rulesTarget, storedSets } from './rules';

type Filled = Pick<WorkoutSet, 'weightKg' | 'reps'>;

/** What the workout is worked with. */
export type Surroundings = {
  uid: string;
  settings: WorkoutSettings;
  library: ReadonlyMap<string, Exercise>;
  /** Where the workout is. */
  gym?: GymProfile;
  unitsFor: (exerciseId: string) => UnitPreference;
  /** The rest the user keeps for an exercise, by its id. */
  restOverrides: Readonly<Record<string, number | undefined>>;
};
export type At = { now: Date; newId: () => string };

/** Times are in milliseconds. */
export type Tracker = {
  session: WorkoutSession;
  /** The exercise that is open. */
  cardId?: string;
  restEndsAt?: number;
  /** Kept after the rest runs out, so its row reads Ready until the next set. */
  restStartedAt?: number;
  pausedAt?: number;
  /** Before `pausedAt`. */
  pausedSeconds: number;
  /** Rests set by hand on a row, by set id. */
  customRests: Readonly<Record<string, number>>;
  /** What was filled in for the user, by set id. A set that still holds it may be suggested anew. */
  baseline: Readonly<Record<string, Filled>>;
  /** Exercises whose progression note was dismissed. */
  acknowledged: readonly string[];
  lastSeen?: number;
  /** The timed set being held, with its stopwatch running. It counts up to `targetSeconds`. */
  hold?: { setId: string; startedAt: number; targetSeconds?: number };
  /** It was finished, but the server refused it, so it is offered again. */
  wasRefused?: boolean;
  keypad?: Keypad;
  /** The set being typed into, as it was before the first key. */
  pendingEdit?: WorkoutSet;
  /** The workout before the last thing worth taking back. Any other change drops it. */
  undo?: { kind: 'log' | 'unlog' | 'delete' | 'reps'; setId: string; session: WorkoutSession; cardId?: string };
};

export type Action =
  | { type: 'openExercise'; exerciseId: string }
  | { type: 'log' | 'unlog' | 'deleteSet' | 'nextField'; setId: string }
  | { type: 'setType'; setId: string; choice: SetTypeChoice }
  | { type: 'addSubSet'; setId: string; kind: SubSetKind }
  | { type: 'customRest'; setId: string; seconds?: number }
  | { type: 'fillFromLast'; setId: string; last: WorkoutSet }
  /** Starts a timed set's stopwatch, or stops it and writes the time held. `at` is by the real clock, which a past workout's isn't. */
  | { type: 'toggleHold'; setId: string; at: number; targetSeconds?: number }
  | { type: 'correctReps'; setId: string; delta: number }
  | { type: 'toggleRir'; setId: string; rir: number }
  | { type: 'addSet'; exerciseIds: readonly string[] }
  | { type: 'toggleSides' | 'deleteExercise' | 'doLater' | 'doNext' | 'dismissNote'; exerciseId: string }
  /** A superset moves as one, named by its first exercise. `index` is among such blocks. */
  | { type: 'moveBlock'; blockId: string; index: number }
  | { type: 'exerciseNotes'; exerciseId: string; text: string }
  | { type: 'workoutNotes'; text: string }
  | { type: 'addExercises'; exercises: readonly Exercise[] }
  | { type: 'swap'; exerciseId: string; replacement: Exercise }
  /** Corrects which exercise was done: its sets move to `replacement`, or without `keepsLogged` start over. */
  | { type: 'swapInPlace'; exerciseId: string; replacement: Exercise; keepsLogged: boolean }
  | { type: 'setTargets'; exerciseId: string; targets: SetTarget[] }
  | { type: 'pair'; exerciseId: string; partnerId: string }
  | { type: 'leaveSuperset'; exerciseId: string }
  | { type: 'chooseVariation'; exerciseId: string; variationId: string }
  /** Its equipment changed in the gym. */
  | { type: 'refit'; exerciseId: string }
  /** `converts`: the open sets too, onto weights the equipment makes in `unit`. Else only what is shown changes. */
  | { type: 'weightUnit'; exerciseId: string; unit: rules.WeightUnit; converts: boolean }
  | { type: 'openKeypad'; setId: string; field: SetField }
  | { type: 'key'; key: string }
  | { type: 'step'; direction: 1 | -1 }
  | { type: 'band'; name: string }
  | { type: 'reps'; reps: number }
  /** In the unit the set is typed in, a machine's own weight included. */
  | { type: 'weight'; value: number }
  | { type: 'closeKeypad' | 'backspace' | 'sign' | 'skipRest' | 'addRest' | 'restEnded' | 'togglePause' | 'seen' | 'undo' };

/** What the rest's +15s adds. */
export const addedRestSeconds = 15;
/** An hour with nothing logged asks whether the workout is still going. */
const idleAfter = 60 * 60 * 1000;
export const rirChoices = RIR_CHOICES;

// Reading

export const findSet = ({ exercises }: Pick<WorkoutSession, 'exercises'>, setId: string | undefined) => {
  for (const exercise of exercises) {
    const set = exercise.sets.find(({ id }) => id === setId);
    if (set) return { exercise, set };
  }
  return undefined;
};

const findExercise = ({ exercises }: Pick<WorkoutSession, 'exercises'>, id: string | undefined) => exercises.find((exercise) => exercise.id === id);
const isComplete = ({ sets }: WorkoutExercise) => sets.length > 0 && sets.every(({ completedAt }) => completedAt);
const hasOpenSet = ({ sets }: WorkoutExercise) => sets.some(({ completedAt }) => !completedAt);
const firstOpen = (exercises: readonly WorkoutExercise[]) => exercises.find(hasOpenSet);

/** The exercise that is open: the one chosen, else the first with sets left, else the last. */
export const currentExercise = ({ session, cardId }: Tracker) => findExercise(session, cardId) ?? firstOpen(session.exercises) ?? session.exercises.at(-1);

/** What the button at the foot of the screen does. */
export const slotAt = (tracker: Tracker, now: number): SlotAction | null =>
  slotAction({
    primary: primaryAction(rulesSession(tracker.session).exercises, currentExercise(tracker)?.id ?? null),
    restEnd: tracker.restEndsAt ?? null,
    isPaused: tracker.pausedAt !== undefined,
    now,
  });

/** The set logged last, to correct while the rest it started runs. */
export function correctionTarget(tracker: Tracker, now: number) {
  if (slotAt(tracker, now)?.type !== 'skipRest') return undefined;
  const found = findSet(tracker.session, latestCompletedSet(rulesSession(tracker.session).exercises)?.id);
  return found && !found.set.isWarmup ? found : undefined;
}

/** Where the rest shows in an exercise's table: at the top, or under a set. */
export function restPlace(tracker: Tracker, exercise: WorkoutExercise) {
  if (tracker.restEndsAt === undefined && tracker.restStartedAt === undefined) return undefined;
  return restAnchor(rulesExercise(exercise), latestCompletedSet(rulesSession(tracker.session).exercises), tracker.restStartedAt ?? null) ?? undefined;
}

/** Working sets done and in all, a left and right pair counting once. */
export function progress(exercises: readonly WorkoutExercise[]) {
  const all = exercises.map((exercise) => rulesExercise(exercise).sets.filter(({ isWarmup }) => !isWarmup));
  const count = (of: (sets: readonly rules.WorkoutSet[]) => number) => all.reduce((sum, sets) => sum + of(sets), 0);
  return { done: count(fullyCompletedSetCount), total: count(pairedSetCount) };
}

/** Working sets not logged yet, which finishing leaves out. */
export function setsLeft({ session }: Tracker): number {
  const { done, total } = progress(session.exercises);
  return total - done;
}

export const lastLoggedAt = ({ session }: Tracker): Date | undefined =>
  session.exercises.flatMap(({ sets }) => sets.flatMap(({ completedAt }) => completedAt ?? [])).reduce<Date | undefined>((last, at) => (last && last >= at ? last : at), undefined);
export const hasLoggedSet = ({ session }: Tracker) => session.exercises.some(({ sets }) => sets.some(({ completedAt }) => completedAt));

const pausedBy = ({ pausedAt, pausedSeconds }: Tracker, at: number) => pausedSeconds + (pausedAt === undefined ? 0 : Math.max(0, (at - pausedAt) / 1000));

/** The moment a clock that never paused would have started. */
export const clockStart = ({ session, pausedSeconds }: Tracker) => new Date(session.dateCreated.getTime() + pausedSeconds * 1000);

/** How an exercise is loaded and typed in this gym. */
export function loadingOf(exercise: WorkoutExercise, { library, gym, unitsFor }: Surroundings) {
  const own = library.get(exercise.templateId);
  const refs = activeVariation(exercise)?.resistanceEquipment;
  const preference = unitsFor(exercise.templateId);
  const unit = exercise.weightUnit ?? preference.weightUnit;
  const step = exerciseStep(refs, own, gym, unit);
  const units: EntryUnits = { weight: unit, distance: preference.distanceUnit, isAssisted: step.isAssisted };
  return { own, refs, unit, units, step, rounding: roundingFor(refs, own, gym, unit) };
}

/** What stops a set being logged. */
export function problemWith({ session, hold }: Tracker, setId: string, { library }: Surroundings): SetProblem | undefined {
  const found = findSet(session, setId);
  const own = found && library.get(found.exercise.templateId);
  // One being held has its time once it is logged.
  const set = found && hold?.setId === setId ? { ...found.set, durationSec: 1 } : found?.set;
  return (found && set && setProblem(rulesSet(set), found.exercise.trackingMode, own && isAssisted(own))) ?? undefined;
}

/** How many logged drops and mini-sets making a set `choice` would delete. */
export function loggedRowsLostBy({ sets }: WorkoutExercise, setId: string, choice: SetTypeChoice): number {
  const kept = changingSetType(choice, setId, sets.map(rulesSet), { firstSubSetId: '', dropWeightKg: null }).map(({ id }) => id);
  return sets.filter(({ id, completedAt }) => completedAt && !kept.includes(id)).length;
}

/** When the last set was logged, if nothing has happened for an hour since. */
export function stillTraining(tracker: Tracker, now: number): Date | undefined {
  const last = latestCompletedSet(rulesSession(tracker.session).exercises)?.completedAt;
  if (last == null || now - Math.max(last, tracker.lastSeen ?? 0) < idleAfter) return undefined;
  return new Date(last);
}

/** Whether an exercise can be put off: it has sets left, and so does something else. */
export function canDoLater({ session }: Tracker, exercise: WorkoutExercise): boolean {
  const moving = blockOf(session, exercise);
  return hasOpenSet(exercise) && session.exercises.some((other) => !moving.includes(other) && !isComplete(other));
}

export type Insights = { last: Record<string, WorkoutExercise | undefined>; suggestions: Record<string, ProgressionSuggestion> };
export const insightKey = (exercise: WorkoutExercise, session: WorkoutSession) => historyKeyFor(exercise.templateId, occurrenceOf(exercise, session));

/** What was done last time and what is suggested today, by `insightKey`. */
export function insightsFor(session: WorkoutSession, sessions: readonly WorkoutSession[], surroundings: Surroundings): Insights {
  const { settings } = surroundings;
  const others = sessions.filter(({ id }) => id !== session.id);
  const loadings = session.exercises.map((exercise) => ({ exercise, ...loadingOf(exercise, surroundings), key: insightKey(exercise, session) }));
  const suggestions = suggestionsFor(
    loadings.map(({ exercise, own, refs, rounding }) => ({
      exercise: own, exerciseId: exercise.templateId, trackingMode: exercise.trackingMode, setTargets: exercise.setTargets, refs, rounding,
      occurrence: occurrenceOf(exercise, session),
    })),
    { sessions: others, settings, workoutTemplateId: session.workoutTemplateId, mesocycleId: session.mesocycleId },
  );
  if (session.isDeload) {
    for (const { key, rounding } of loadings) {
      const suggestion = suggestions[key];
      if (!suggestion) continue;
      const lighter = (set: SuggestedSet) => ({ ...set, weightKg: set.weightKg == null ? set.weightKg : roundedDeloadWeight(set.weightKg, rounding.round) });
      suggestions[key] = { ...suggestion, sets: suggestion.sets.map(lighter) };
    }
  }
  return { last: lastTimes(session, others, settings.previousWorkoutReference), suggestions };
}

// Starting

const filledIn = (exercises: readonly WorkoutExercise[]): Record<string, Filled> =>
  Object.fromEntries(exercises.flatMap(({ sets }) => sets).filter(({ isWarmup }) => !isWarmup).map(({ id, weightKg, reps }) => [id, { weightKg, reps }]));

export const begun = (session: WorkoutSession, surroundings: Surroundings) =>
  carriedOn({ session, pausedSeconds: 0, customRests: {}, baseline: {}, acknowledged: [] }, surroundings);

/** A workout just started, or found on the device. */
export function carriedOn(tracker: Tracker, { settings }: Surroundings): Tracker {
  const isDropped = (set: WorkoutSet) => !settings.addSmartWarmUps && set.isWarmup && !set.completedAt;
  const exercises = tracker.session.exercises.map((exercise) =>
    exercise.sets.some(isDropped)
      ? { ...exercise, sets: exercise.sets.filter((set) => !isDropped(set)).map((set, index) => ({ ...set, index: index + 1 })) }
      : exercise,
  );
  const card = findExercise({ exercises }, tracker.cardId);
  return {
    ...tracker,
    session: { ...tracker.session, exercises },
    baseline: Object.keys(tracker.baseline).length > 0 ? tracker.baseline : filledIn(exercises),
    cardId: (card && hasOpenSet(card) ? card : (firstOpen(exercises) ?? exercises[0]))?.id,
  };
}

// Writing

/** Every change to the session comes here. A rest that followed a set now undone or gone is called off. */
function withSession(tracker: Tracker, session: WorkoutSession, { now }: At): Tracker {
  const rested = latestCompletedSet(rulesSession(tracker.session).exercises);
  const isRestOff = rested !== null && !findSet(session, rested.id)?.set.completedAt;
  return {
    ...tracker,
    session: { ...session, dateModified: now },
    lastSeen: now.getTime(),
    undo: undefined,
    ...(isRestOff ? { restEndsAt: undefined, restStartedAt: undefined } : {}),
  };
}

const withExercises = (tracker: Tracker, exercises: readonly WorkoutExercise[], at: At) => withSession(tracker, { ...tracker.session, exercises: [...exercises] }, at);
const withExercise = (tracker: Tracker, changed: WorkoutExercise, at: At) =>
  withExercises(tracker, tracker.session.exercises.map((exercise) => (exercise.id === changed.id ? changed : exercise)), at);
const withRulesSets = (tracker: Tracker, exercise: WorkoutExercise, sets: readonly rules.WorkoutSet[], at: At) =>
  withExercise(tracker, { ...exercise, sets: storedSets(sets, exercise.sets, at.now) }, at);

const replacing = (sets: readonly WorkoutSet[], changed: WorkoutSet) => sets.map((set) => (set.id === changed.id ? changed : set));

/** `sets` with an edit carried onto the open sets that held what it held before. */
const propagated = (sets: readonly WorkoutSet[], edit: WorkoutSet, original: WorkoutSet, { now }: At) =>
  storedSets(propagatingEdit({ edit: rulesSet(edit), original: rulesSet(original), sets: sets.map(rulesSet) }), sets, now);

/** Ends what is being typed, which then carries onto the other sets, all but `sparing`. */
function editEnded(tracker: Tracker, { settings }: Surroundings, at: At, sparing?: string): Tracker {
  const { pendingEdit: original, ...rest } = tracker;
  const found = original && findSet(rest.session, original.id);
  if (!original || !found || !settings.propagateChanges) return rest;
  const { exercise, set } = found;
  const sets = propagated(exercise.sets, set, original, at).map((next, i) => (next.id === sparing ? exercise.sets[i]! : next));
  const isSame = sets.every(({ weightKg, reps }, i) => weightKg === exercise.sets[i]!.weightKg && reps === exercise.sets[i]!.reps);
  return isSame ? rest : withExercise(rest, { ...exercise, sets }, at);
}

/** Writes a set that wasn't typed, onto its open siblings too. */
function written(tracker: Tracker, changed: WorkoutSet, surroundings: Surroundings, at: At): Tracker {
  const ended = editEnded(tracker, surroundings, at, changed.id);
  const found = findSet(ended.session, changed.id);
  if (!found) return ended;
  const sets = replacing(found.exercise.sets, changed);
  return withExercise(ended, { ...found.exercise, sets: surroundings.settings.propagateChanges ? propagated(sets, changed, found.set, at) : sets }, at);
}

/** Writes a set as it is typed. It is carried onto the others once the typing is over. */
function typedInto(tracker: Tracker, { keypad, set }: Typed, surroundings: Surroundings, at: At): Tracker {
  const found = findSet(tracker.session, set.id);
  if (!found) return tracker;
  const isChanged = found.set.weightKg !== set.weightKg || found.set.reps !== set.reps;
  return {
    ...withExercise(tracker, { ...found.exercise, sets: replacing(found.exercise.sets, set) }, at),
    keypad,
    pendingEdit: tracker.pendingEdit ?? (isChanged && surroundings.settings.propagateChanges ? found.set : undefined),
  };
}

const targetAt = (targets: readonly SetTarget[], index: number) => targets[index] ?? targets.at(-1);
const isSameAsk = (a: SetTarget | undefined, b: SetTarget | undefined) =>
  a?.setType === b?.setType && a?.minReps === b?.minReps && a?.maxReps === b?.maxReps && a?.rirTarget === b?.rirTarget;

/** Suggests anew the sets asked for the same as the one just done, where they still hold what was filled in. */
function progressed(tracker: Tracker, setId: string, surroundings: Surroundings, at: At): Tracker {
  const found = findSet(tracker.session, setId);
  if (!found || !surroundings.settings.smartProgressionApplyInSession) return tracker;
  const { exercise, set: completed } = found;
  if (exercise.trackingMode !== 'weightReps' || completed.parentSetId) return tracker;

  const own = exercise.sets.filter(({ isWarmup, parentSetId }) => !isWarmup && !parentSetId);
  const position = own.findIndex(({ id }) => id === setId);
  if (position < 0) return tracker;
  // A left and right pair has one number, as targets do.
  const target = (index: number) => targetAt(exercise.setTargets, Math.max(own.slice(0, index + 1).filter(({ side }) => side !== 'right').length - 1, 0));
  const ask = target(position);
  const { own: library, rounding } = loadingOf(exercise, surroundings);
  const suggestion = adjustRemaining({ completed: rulesSet(completed), target: ask && rulesTarget(ask), mode: 'weightReps', rounding, exerciseType: library?.type });
  if (!suggestion) return tracker;

  const isUntouched = ({ id, weightKg, reps }: WorkoutSet) => tracker.baseline[id]?.weightKg === weightKg && tracker.baseline[id]?.reps === reps;
  const changed = own
    .filter((set, i) => i > position && !set.completedAt && isSameAsk(target(i), ask) && isUntouched(set))
    .map((set) => ({ ...set, weightKg: suggestion.weightKg ?? set.weightKg, reps: suggestion.reps ?? set.reps }));
  if (changed.length === 0) return tracker;
  const next = withExercise(tracker, { ...exercise, sets: changed.reduce(replacing, exercise.sets) }, at);
  return { ...next, baseline: { ...tracker.baseline, ...filledIn([{ ...exercise, sets: changed }]) } };
}

function logged(tracker: Tracker, setId: string, surroundings: Surroundings, at: At): Tracker {
  const found = findSet(tracker.session, setId);
  if (!found) return tracker;
  const { exercise } = found;
  const { settings, library, restOverrides } = surroundings;
  const own = library.get(exercise.templateId);
  const now = at.now.getTime();
  const outcome = logSet(setId, rulesSession(tracker.session), {
    settings: rulesSettings(settings),
    context: { restOverrideSeconds: restOverrides[exercise.templateId], exerciseType: own?.type, planRestSeconds: exercise.restSeconds },
    now,
    customRestSeconds: tracker.customRests[setId],
    isAssisted: own && isAssisted(own),
  });
  const set = outcome && !outcome.problem && outcome.session.exercises.flatMap(({ sets }) => sets).find(({ id }) => id === setId);
  if (!outcome || !set) return tracker;

  const [stored] = storedSets([set], [found.set], at.now);
  let next = written({ ...tracker, keypad: undefined }, stored!, surroundings, at);
  const restFollows = settings.useRestTimers && outcome.restSeconds !== null;
  // The rest that was running is over either way: its set is no longer the last.
  next = { ...next, restStartedAt: restFollows ? now : undefined, restEndsAt: restFollows ? now + outcome.restSeconds! * 1000 : undefined };
  const focus = focusAfterLogging(setId, rulesSession(next.session).exercises, { settings: rulesSettings(settings), restFollows });
  return progressed({ ...next, cardId: focus ?? next.cardId }, setId, surroundings, at);
}

/** Stops the stopwatch and writes the whole seconds held. Under half a second was a double tap, and writes nothing. */
function released(tracker: Tracker, at: number, surroundings: Surroundings, when: At): Tracker {
  const { hold, ...rest } = tracker;
  if (!hold) return tracker;
  const seconds = Math.round((at - hold.startedAt) / 1000);
  const set = findSet(rest.session, hold.setId)?.set;
  return set && !set.completedAt && seconds > 0 ? written(rest, { ...set, durationSec: seconds }, surroundings, when) : rest;
}

const undoable = (next: Tracker, before: Tracker, kind: NonNullable<Tracker['undo']>['kind'], setId: string): Tracker =>
  next.session === before.session ? next : { ...next, undo: { kind, setId, session: before.session, cardId: before.cardId } };

const renumbered = (exercises: readonly WorkoutExercise[]) => exercises.map((exercise, i) => (exercise.index === i + 1 ? exercise : { ...exercise, index: i + 1 }));

/** An exercise with the rest of its superset. */
const blockOf = ({ exercises }: Pick<WorkoutSession, 'exercises'>, { id, supersetGroupId }: WorkoutExercise) =>
  exercises.filter((other) => other.id === id || (supersetGroupId !== undefined && other.supersetGroupId === supersetGroupId));

/** Splits up a superset with one exercise left in it. */
function withoutLone(exercises: readonly WorkoutExercise[], group: string | undefined) {
  if (group === undefined || exercises.filter(({ supersetGroupId }) => supersetGroupId === group).length !== 1) return exercises;
  return exercises.map((one) => (one.supersetGroupId === group ? { ...one, supersetGroupId: undefined } : one));
}

function withoutExercise(tracker: Tracker, exerciseId: string, at: At): Tracker {
  const { exercises } = tracker.session;
  const index = exercises.findIndex(({ id }) => id === exerciseId);
  if (index < 0) return tracker;
  const left = exercises.filter(({ id }) => id !== exerciseId);
  const next = withExercises(tracker, renumbered(withoutLone(left, exercises[index]!.supersetGroupId)), at);
  const isOpen = currentExercise(tracker)?.id === exerciseId;
  return { ...next, keypad: undefined, cardId: isOpen ? (firstOpen(left.slice(index)) ?? firstOpen(left))?.id : tracker.cardId };
}

/** To the end of the workout with its superset. The next exercise with sets left opens instead. */
function postponed(tracker: Tracker, exercise: WorkoutExercise, at: At): Tracker {
  const moving = blockOf(tracker.session, exercise);
  const others = tracker.session.exercises.filter((other) => !moving.includes(other));
  const isOpen = moving.some(({ id }) => id === currentExercise(tracker)?.id);
  const next = withExercises(tracker, renumbered([...others, ...moving]), at);
  return { ...next, cardId: isOpen ? (firstOpen(others)?.id ?? tracker.cardId) : tracker.cardId };
}

/** An exercise on its equipment as the gym now has it, in that equipment's unit unless the user chose one. */
const refittedToGym = (exercise: WorkoutExercise, surroundings: Surroundings) =>
  refitted(exercise, weightUnitFor(surroundings.unitsFor(exercise.templateId), activeVariation(exercise)?.resistanceEquipment, surroundings.gym), surroundings);

/** An exercise in `unit`, its open sets on weights the equipment makes. Logged sets keep what was lifted. */
function refitted(exercise: WorkoutExercise, unit: rules.WeightUnit, { library, gym }: Surroundings): WorkoutExercise {
  const refs = activeVariation(exercise)?.resistanceEquipment;
  const { round } = roundingFor(refs, library.get(exercise.templateId), gym, unit);
  return withMachineBase({
    ...exercise,
    weightUnit: unit,
    machineBaseKg: machineBaseKg(refs, gym),
    sets: exercise.sets.map((set) => (set.completedAt || set.weightKg === undefined ? set : { ...set, weightKg: round(set.weightKg) })),
  });
}

/** What was typed, by a keypad change on its set. */
function keyed(tracker: Tracker, surroundings: Surroundings, at: At, change: (keypad: Keypad, set: WorkoutSet, loading: ReturnType<typeof loadingOf>) => Typed | undefined): Tracker {
  const found = tracker.keypad && findSet(tracker.session, tracker.keypad.setId);
  const result = found && change(tracker.keypad!, found.set, loadingOf(found.exercise, surroundings));
  return result ? typedInto(tracker, result, surroundings, at) : tracker;
}

const trimmed = (text: string) => text.trim() || undefined;

export function reduce(tracker: Tracker, action: Action, surroundings: Surroundings, at: At): Tracker {
  const { session } = tracker;
  const now = at.now.getTime();
  const changeSet = (setId: string, change: (set: WorkoutSet) => WorkoutSet) => {
    const found = findSet(session, setId);
    return found ? written(tracker, change(found.set), surroundings, at) : tracker;
  };
  const changeExercise = (exerciseId: string, change: (exercise: WorkoutExercise) => WorkoutExercise) => {
    const ended = editEnded(tracker, surroundings, at);
    const exercise = findExercise(ended.session, exerciseId);
    return exercise ? withExercise({ ...ended, keypad: undefined }, change(exercise), at) : tracker;
  };

  switch (action.type) {
    case 'openExercise':
      return findExercise(session, action.exerciseId) ? { ...editEnded(tracker, surroundings, at), keypad: undefined, cardId: action.exerciseId } : tracker;

    case 'log': {
      const held = tracker.hold?.setId === action.setId ? released(tracker, now, surroundings, at) : tracker;
      return undoable(logged(held, action.setId, surroundings, at), held, 'log', action.setId);
    }

    case 'toggleHold': {
      const { setId, targetSeconds } = action;
      const isHeld = tracker.hold?.setId === setId;
      const stopped = released(tracker, action.at, surroundings, at);
      const set = findSet(stopped.session, setId)?.set;
      if (isHeld || !set || set.completedAt) return stopped;
      return { ...editEnded(stopped, surroundings, at), keypad: undefined, hold: { setId, startedAt: action.at, targetSeconds } };
    }

    case 'unlog':
      return undoable(changeSet(action.setId, (set) => ({ ...set, completedAt: undefined })), tracker, 'unlog', action.setId);

    case 'deleteSet': {
      const ended = editEnded(tracker, surroundings, at);
      const found = findSet(ended.session, action.setId);
      if (!found) return tracker;
      const removed = idsRemovedByDeleting(action.setId, found.exercise.sets.map(rulesSet));
      const next = withExercise(ended, { ...found.exercise, sets: found.exercise.sets.filter(({ id }) => !removed.includes(id)) }, at);
      return undoable({ ...next, keypad: removed.includes(tracker.keypad?.setId ?? '') ? undefined : tracker.keypad }, ended, 'delete', action.setId);
    }

    case 'setType':
    case 'addSubSet': {
      const found = findSet(session, action.setId);
      if (!found) return tracker;
      const { exercise, set } = found;
      const { step, unit } = loadingOf(exercise, surroundings);
      const drop = dropWeightKg(set.weightKg ?? null, step, unit);
      const sets = exercise.sets.map(rulesSet);
      const id = at.newId();
      return withRulesSets(
        { ...tracker, keypad: undefined, pendingEdit: undefined },
        exercise,
        action.type === 'setType'
          ? changingSetType(action.choice, set.id, sets, { firstSubSetId: id, dropWeightKg: drop })
          : addingSubSet(action.kind, set.id, sets, { id, weightKg: action.kind === 'drop' ? drop : (set.weightKg ?? null) }),
        at,
      );
    }

    case 'customRest': {
      const { [action.setId]: _, ...others } = tracker.customRests;
      return { ...tracker, customRests: action.seconds === undefined ? others : { ...others, [action.setId]: action.seconds } };
    }

    case 'fillFromLast': {
      const found = findSet(session, action.setId);
      if (!found || found.set.completedAt) return tracker;
      const filled = fillingFromPrevious(rulesSet(found.set), rulesSet(action.last), found.exercise.trackingMode);
      return written({ ...tracker, keypad: undefined }, storedSets([filled], [found.set], at.now)[0]!, surroundings, at);
    }

    case 'correctReps': {
      const set = findSet(session, action.setId)?.set;
      const reps = set?.reps === undefined ? undefined : Math.max(1, set.reps + action.delta);
      if (!set?.completedAt || reps === undefined || reps === set.reps) return tracker;
      const next = progressed(changeSet(action.setId, (one) => ({ ...one, reps })), action.setId, surroundings, at);
      // A run of taps is taken back in one.
      const { undo } = tracker;
      return undo?.kind === 'reps' && undo.setId === action.setId ? { ...next, undo } : undoable(next, tracker, 'reps', action.setId);
    }

    case 'toggleRir': {
      const { keypad } = tracker;
      const next = changeSet(action.setId, (set) => ({ ...set, rpe: exactRirChoice(set.rpe ?? null) === action.rir ? undefined : rpeFromRir(action.rir) }));
      return { ...next, keypad };
    }

    case 'addSet': {
      const ended = editEnded(tracker, surroundings, at);
      const making = { uid: surroundings.uid, ...at };
      return withExercises(ended, ended.session.exercises.map((exercise) => (action.exerciseIds.includes(exercise.id) ? withAnotherSet(exercise, making) : exercise)), at);
    }

    case 'toggleSides':
      return changeExercise(action.exerciseId, (exercise) => {
        const sets = exercise.sets.map(rulesSet);
        const isSplit = sets.some(({ side }) => side === 'left' || side === 'right');
        return { ...exercise, sets: storedSets(isSplit ? joiningSides(sets) : splittingSides(sets, at.newId), exercise.sets, at.now) };
      });

    case 'deleteExercise':
      return withoutExercise(editEnded(tracker, surroundings, at), action.exerciseId, at);

    case 'doLater': {
      const exercise = findExercise(session, action.exerciseId);
      return exercise && canDoLater(tracker, exercise) ? { ...postponed(tracker, exercise, at), keypad: undefined } : tracker;
    }

    case 'doNext': {
      const exercise = findExercise(session, action.exerciseId);
      const card = currentExercise(tracker);
      if (!exercise || !card || blockOf(session, exercise).includes(card)) return tracker;
      const moving = blockOf(session, exercise);
      const others = session.exercises.filter((other) => !moving.includes(other));
      const after = others.findLastIndex((other) => blockOf(session, card).includes(other)) + 1;
      return { ...withExercises(tracker, renumbered([...others.slice(0, after), ...moving, ...others.slice(after)]), at), cardId: card.id };
    }

    case 'moveBlock': {
      const moved = movingBlock(action.blockId, action.index, rulesSession(session).exercises).map(({ id }) => findExercise(session, id)!);
      const isSame = moved.every((exercise, i) => exercise === session.exercises[i]);
      return isSame ? tracker : { ...withExercises(tracker, renumbered(moved), at), cardId: currentExercise(tracker)?.id };
    }

    case 'dismissNote': {
      const templateId = findExercise(session, action.exerciseId)?.templateId;
      return templateId ? { ...tracker, acknowledged: [...tracker.acknowledged, templateId] } : tracker;
    }

    case 'exerciseNotes':
      return changeExercise(action.exerciseId, (exercise) => ({ ...exercise, notes: trimmed(action.text) }));

    case 'workoutNotes':
      return withSession(tracker, { ...session, notes: trimmed(action.text) }, at);

    case 'addExercises': {
      const { uid, gym, unitsFor } = surroundings;
      const added = action.exercises.map((exercise, i) =>
        addedExercise(exercise, session.exercises.length + i + 1, { gym, units: unitsFor(exercise.id) }, { uid, ...at }),
      );
      if (added.length === 0) return tracker;
      const next = withExercises(tracker, [...session.exercises, ...added], at);
      return { ...next, cardId: currentExercise(tracker)?.id ?? added[0]!.id, baseline: { ...tracker.baseline, ...filledIn(added) } };
    }

    case 'swap': {
      const old = findExercise(session, action.exerciseId);
      if (!old) return tracker;
      const { uid, gym, unitsFor } = surroundings;
      const fresh = swapped(old, action.replacement, { gym, units: unitsFor(action.replacement.id) }, { uid, ...at });
      const next = withExercises(tracker, renumbered(session.exercises.flatMap((exercise) => (exercise === old ? fresh : [exercise]))), at);
      return { ...next, keypad: undefined, pendingEdit: undefined, cardId: fresh.at(-1)!.id };
    }

    case 'swapInPlace': {
      const { uid, gym, unitsFor } = surroundings;
      const { replacement, keepsLogged } = action;
      return changeExercise(action.exerciseId, (old) => swappedInPlace(old, replacement, { gym, units: unitsFor(replacement.id), keepsLogged }, { uid, ...at }));
    }

    case 'setTargets':
      return changeExercise(action.exerciseId, (exercise) => ({ ...exercise, setTargets: action.targets }));

    case 'pair': {
      const exercise = findExercise(session, action.exerciseId);
      const partner = findExercise(session, action.partnerId);
      if (!exercise || !partner || exercise === partner || exercise.supersetGroupId !== undefined) return tracker;
      const supersetGroupId = partner.supersetGroupId ?? at.newId();
      return withExercises(tracker, session.exercises.map((one) => (one === exercise || one === partner ? { ...one, supersetGroupId } : one)), at);
    }

    case 'leaveSuperset': {
      const group = findExercise(session, action.exerciseId)?.supersetGroupId;
      if (group === undefined) return tracker;
      return withExercises(tracker, withoutLone(session.exercises.map((one) => (one.id === action.exerciseId ? { ...one, supersetGroupId: undefined } : one)), group), at);
    }

    case 'chooseVariation':
      return changeExercise(action.exerciseId, (exercise) =>
        refittedToGym({ ...exercise, equipmentVariations: variationsOf(exercise, surroundings.library), chosenVariationId: action.variationId }, surroundings),
      );

    case 'refit':
      return changeExercise(action.exerciseId, (exercise) => refittedToGym(exercise, surroundings));

    case 'weightUnit':
      return changeExercise(action.exerciseId, (exercise) => (action.converts ? refitted(exercise, action.unit, surroundings) : { ...exercise, weightUnit: action.unit }));

    case 'openKeypad': {
      const ended = tracker.keypad?.setId === action.setId ? tracker : editEnded(tracker, surroundings, at);
      const found = findSet(ended.session, action.setId);
      return found ? { ...ended, keypad: opened(found.set, action.field, loadingOf(found.exercise, surroundings).units) } : tracker;
    }

    case 'nextField': {
      const found = findSet(session, action.setId);
      const fields = found && fieldsOf(found.set, found.exercise.trackingMode);
      const next = tracker.keypad && fields?.[fields.indexOf(tracker.keypad.field) + 1];
      return found && next ? { ...tracker, keypad: opened(found.set, next, loadingOf(found.exercise, surroundings).units) } : tracker;
    }

    case 'closeKeypad':
      return { ...editEnded(tracker, surroundings, at), keypad: undefined };

    case 'key':
      return keyed(tracker, surroundings, at, (keypad, set, { units }) => typed(keypad, action.key, set, units));
    case 'backspace':
      return keyed(tracker, surroundings, at, (keypad, set, { units }) => backspaced(keypad, set, units));
    case 'sign':
      return keyed(tracker, surroundings, at, (keypad, set, { units }) => signed(keypad, set, units));
    case 'step':
      return keyed(tracker, surroundings, at, (keypad, set, { units, step }) => stepped(keypad, action.direction, set, units, step));
    case 'reps':
      return keyed(tracker, surroundings, at, (keypad, set, { units }) => showing(keypad, { ...set, reps: action.reps }, units));
    case 'weight':
      return keyed(tracker, surroundings, at, (keypad, set, { units }) => showing(keypad, { ...set, weightKg: weightToKg(action.value, units.weight) }, units));
    case 'band':
      return keyed(tracker, surroundings, at, (keypad, set) => {
        const { bands = [] } = set;
        const next = bands.includes(action.name) ? bands.filter((name) => name !== action.name) : [...bands, action.name];
        return { keypad, set: { ...set, bands: next.length > 0 ? next : undefined } };
      });

    case 'skipRest':
    case 'restEnded': {
      const card = focusWhenRestEnds(currentExercise(tracker)?.id ?? null, rulesSession(session).exercises, rulesSettings(surroundings.settings));
      const isSkipped = action.type === 'skipRest';
      if (!isSkipped && (tracker.restEndsAt === undefined || now < tracker.restEndsAt)) return tracker;
      return { ...tracker, restEndsAt: undefined, restStartedAt: isSkipped ? undefined : tracker.restStartedAt, cardId: card ?? tracker.cardId };
    }

    case 'addRest':
      return tracker.restEndsAt === undefined || tracker.restEndsAt <= now ? tracker : { ...tracker, restEndsAt: tracker.restEndsAt + addedRestSeconds * 1000 };

    case 'togglePause':
      return tracker.pausedAt === undefined ? { ...tracker, pausedAt: now } : { ...tracker, pausedSeconds: pausedBy(tracker, now), pausedAt: undefined };

    case 'seen':
      return { ...tracker, lastSeen: now };

    case 'undo':
      return tracker.undo ? { ...withSession(tracker, tracker.undo.session, at), cardId: tracker.undo.cardId, keypad: undefined, pendingEdit: undefined } : tracker;
  }
}

/** The workout as it is saved: only what was logged, ended at `endedAt`. */
export function finished(tracker: Tracker, surroundings: Surroundings, at: At, endedAt: Date = at.now): WorkoutSession {
  const { session } = editEnded(tracker, surroundings, at);
  const paused = pausedBy(tracker, endedAt.getTime());
  return {
    ...session,
    endedAt,
    dateModified: at.now,
    pausedSeconds: paused > 0 ? paused : undefined,
    exercises: session.exercises.map((exercise) => {
      const asRules = rulesExercise(exercise);
      const sets = asRules.sets.filter(({ completedAt }) => completedAt !== null).map((set) => stampingSet(set, asRules));
      return { ...exercise, sets: storedSets(sets, exercise.sets, at.now) };
    }),
  };
}
