import type { ProgressionSuggestion } from './progression.ts';
import { isEmptySuggestion } from './progression.ts';
import { type RestContext, type SetProblem, restAfterCompleting, setProblem } from './rest.ts';
import {
  type WorkoutExercise, type WorkoutSession, type WorkoutSet, type WorkoutSettings, fullyCompletedSetCount, isSubSet, sideInitial, stampingSet,
  workingSetNumber, workingSets,
} from './training.ts';
import { pairedSetCount } from './workout.ts';

// What the active-workout screen works out from the session: the next set, the blocks a workout is worked
// in, where the card goes, the rest, and logging, correcting and propagating a set. The words the screen
// shows are the app's; these return the decisions they are worded from.

// MARK: - Rows

export type SetRowState = 'done' | 'current' | 'upcoming';

/** The first set not yet logged, warm-ups included. */
export const currentSet = (exercise: WorkoutExercise): WorkoutSet | undefined => exercise.sets.find((set) => set.completedAt == null);

export function setRowState(set: WorkoutSet, exercise: WorkoutExercise): SetRowState {
  if (set.completedAt != null) return 'done';
  return currentSet(exercise)?.id === set.id ? 'current' : 'upcoming';
}

/** "2", "1L": the set's number among the working sets, and its side. */
export const setNumberLabel = (set: WorkoutSet, exercise: WorkoutExercise): string =>
  `${workingSetNumber(set, exercise)}${sideInitial(set.side)}`;

/** Why today's numbers differ from last time, as the figures the sentence is worded from. */
export type ProgressionReason =
  /** `lastMinReps`: the fewest reps of last time's working sets. */
  | { rationale: 'progressWeight'; changeKg: number; lastMinReps: number | null }
  | { rationale: 'deload'; changeKg: number }
  | { rationale: 'addReps'; addedReps: number };

/** `null` when held, with no history, when a change rounded to nothing, or once `planned`'s first working set was edited. */
export function progressionReason({ suggestion, last, planned }: {
  suggestion: ProgressionSuggestion | null;
  last: WorkoutExercise | null;
  planned?: WorkoutExercise | null;
}): ProgressionReason | null {
  if (!suggestion || !last || isEdited(planned, suggestion)) return null;
  const lastWorking = last.sets.filter((set) => !set.isWarmup && set.completedAt != null && set.side !== 'right');
  const was = lastWorking[0];
  const today = suggestion.sets.find((set) => !isEmptySuggestion(set));
  if (!was || !today) return null;

  const { rationale } = suggestion;
  if (rationale === 'addReps') {
    return today.reps != null && was.reps != null && today.reps > was.reps ? { rationale, addedReps: today.reps - was.reps } : null;
  }
  if (rationale !== 'progressWeight' && rationale !== 'deload') return null;
  if (today.weightKg == null || was.weightKg == null || Math.abs(today.weightKg - was.weightKg) <= 0.001) return null;
  const changeKg = today.weightKg - was.weightKg;
  if (rationale === 'deload') return { rationale, changeKg };
  const reps = lastWorking.flatMap((set) => set.reps ?? []);
  return { rationale, changeKg, lastMinReps: reps.length > 0 ? Math.min(...reps) : null };
}

function isEdited(planned: WorkoutExercise | null | undefined, suggestion: ProgressionSuggestion): boolean {
  const first = planned && workingSets(planned)[0];
  const suggested = suggestion.sets[0];
  if (!first || !suggested) return false;
  if (suggested.weightKg != null && Math.abs((first.weightKg ?? -1) - suggested.weightKg) > 0.001) return true;
  return suggested.reps != null && first.reps !== suggested.reps;
}

// MARK: - Blocks

/** The workout as it is worked, as exercise ids: a superset is one block, placed where its first member is. */
export function workoutBlocks(exercises: readonly WorkoutExercise[]): string[][] {
  const blocks: string[][] = [];
  const byGroup = new Map<string, string[]>();
  for (const { id, supersetGroupId: group } of exercises) {
    const existing = group == null ? undefined : byGroup.get(group);
    if (existing) {
      existing.push(id);
      continue;
    }
    const block = [id];
    blocks.push(block);
    if (group != null) byGroup.set(group, block);
  }
  return blocks;
}

const blockIndexOf = (exerciseId: string | null, blocks: readonly (readonly string[])[]): number =>
  exerciseId == null ? -1 : blocks.findIndex((block) => block.includes(exerciseId));

/** A set's round in a superset: its set number; warm-ups are round 0. */
export const setRound = (set: WorkoutSet, exercise: WorkoutExercise): number => (set.isWarmup ? 0 : workingSetNumber(set, exercise));

/** A set, by the exercise it is in. */
export type SetRef = { exerciseId: string; setId: string };

/**
 * The set a block is up to, in rounds (A1, B1, A2…): a set under way finishes its pieces first, then the
 * earliest open round, from `startMember` on, wrapping.
 */
export function nextSetInBlock(block: readonly string[], exercises: readonly WorkoutExercise[], startMember = 0): SetRef | null {
  const members = block.flatMap((id) => exercises.find((exercise) => exercise.id === id) ?? []);
  const open = members.flatMap((member, place) => {
    const set = currentSet(member);
    return set ? [{ ref: { exerciseId: member.id, setId: set.id }, isPiece: isSubSet(set), round: setRound(set, member), place }] : [];
  });
  const underWay = open.find((entry) => entry.isPiece);
  if (underWay) return underWay.ref;
  const turn = (place: number) => (place - (startMember % members.length) + members.length) % members.length;
  return open.sort((a, b) => a.round - b.round || turn(a.place) - turn(b.place))[0]?.ref ?? null;
}

/** The first exercise to open in the next block with sets left after `blockIndex` (-1 for before the first), wrapping round. */
export function nextBlockExercise(
  blockIndex: number, blocks: readonly (readonly string[])[], exercises: readonly WorkoutExercise[],
): string | null {
  for (let offset = 1; offset <= blocks.length; offset++) {
    const candidate = (blockIndex + offset) % blocks.length;
    const next = candidate === blockIndex ? null : nextSetInBlock(blocks[candidate]!, exercises);
    if (next) return next.exerciseId;
  }
  return null;
}

/** What the button at the foot of the screen does. */
export type WorkoutAction = ({ type: 'log' } & SetRef) | { type: 'next'; exerciseId: string } | { type: 'finish' };

/** Log the card's next set; once its block has none, open the next block with sets left; once nothing is left, finish. */
export function primaryAction(exercises: readonly WorkoutExercise[], currentExerciseId: string | null): WorkoutAction | null {
  const blocks = workoutBlocks(exercises);
  const blockIndex = blockIndexOf(currentExerciseId, blocks);
  const block = blocks[blockIndex];
  const here = block && nextSetInBlock(block, exercises, block.indexOf(currentExerciseId!));
  if (here) return here.exerciseId === currentExerciseId ? { type: 'log', ...here } : { type: 'next', exerciseId: here.exerciseId };
  const next = nextBlockExercise(blockIndex, blocks, exercises);
  if (next != null) return { type: 'next', exerciseId: next };
  return exercises.some((exercise) => exercise.sets.length > 0) ? { type: 'finish' } : null;
}

/**
 * Where the card goes once `setId` is logged (`exercises` holding it logged), or `null` to stay: on to the
 * next member in a superset round; stay when a rest follows the end of a block; else on to the next block.
 */
export function focusAfterLogging(setId: string, exercises: readonly WorkoutExercise[], { settings, restFollows }: {
  settings: WorkoutSettings;
  restFollows: boolean;
}): string | null {
  const exercise = exercises.find(({ sets }) => sets.some((set) => set.id === setId));
  if (!exercise) return null;
  const blocks = workoutBlocks(exercises);
  const blockIndex = blockIndexOf(exercise.id, blocks);
  const block = blocks[blockIndex]!;
  const next = nextSetInBlock(block, exercises, block.indexOf(exercise.id) + 1);
  if (next) return settings.supersetAutoScroll && next.exerciseId !== exercise.id ? next.exerciseId : null;
  return restFollows || !settings.exerciseAutoNext ? null : nextBlockExercise(blockIndex, blocks, exercises);
}

/** Where the card goes when a rest ends with the card on `current`: on from a finished exercise. */
export function focusWhenRestEnds(current: string | null, exercises: readonly WorkoutExercise[], settings: WorkoutSettings): string | null {
  const exercise = exercises.find(({ id }) => id === current);
  if (!settings.exerciseAutoNext || !exercise || currentSet(exercise)) return null;
  const action = primaryAction(exercises, current);
  return action?.type === 'next' ? action.exerciseId : null;
}

/** The workout with the block whose first exercise is `blockId` put at `index` among the other blocks; a superset moves as one. */
export function movingBlock(blockId: string, index: number, exercises: readonly WorkoutExercise[]): WorkoutExercise[] {
  const blocks = workoutBlocks(exercises);
  const moved = blocks.find((block) => block[0] === blockId);
  if (!moved) return [...exercises];
  const order = blocks.filter((block) => block !== moved);
  order.splice(Math.min(Math.max(index, 0), order.length), 0, moved);
  return order.flat().map((id) => exercises.find((exercise) => exercise.id === id)!);
}

/** The edge a card comes in from: leading going back through the blocks, else trailing. */
export function entryEdge(from: string | null, to: string | null, blocks: readonly (readonly string[])[]): 'leading' | 'trailing' {
  const toIndex = blockIndexOf(to, blocks);
  return toIndex >= 0 && toIndex < blockIndexOf(from, blocks) ? 'leading' : 'trailing';
}

// MARK: - Logging

export type LogOutcome = {
  /** With the set stamped, or unchanged when refused. */
  session: WorkoutSession;
  problem: SetProblem | null;
  restSeconds: number | null;
  /** Where the card goes next; `null` stays. */
  focusExerciseId: string | null;
};

/** Logs `setId` at `now`: checks it, stamps it, and works out the rest and the next focus. `null` when it is missing or already logged. */
export function logSet(setId: string, session: WorkoutSession, { settings, context, now, customRestSeconds, isAssisted }: {
  settings: WorkoutSettings;
  context: RestContext;
  now: number;
  customRestSeconds?: number | null;
  isAssisted?: boolean;
}): LogOutcome | null {
  const exercise = session.exercises.find(({ sets }) => sets.some((set) => set.id === setId));
  const set = exercise?.sets.find(({ id }) => id === setId);
  if (!exercise || !set || set.completedAt != null) return null;
  const problem = setProblem(set, exercise.trackingMode, isAssisted);
  if (problem) return { session, problem, restSeconds: null, focusExerciseId: null };

  const logged = stampingSet({ ...set, completedAt: now }, exercise);
  const updated = { ...exercise, sets: exercise.sets.map((other) => (other === set ? logged : other)) };
  const exercises = session.exercises.map((other) => (other === exercise ? updated : other));
  const restSeconds = restAfterCompleting(logged, updated, exercises, settings, context, customRestSeconds);
  const restFollows = settings.useRestTimers && restSeconds != null;
  return {
    session: { ...session, exercises },
    problem: null,
    restSeconds,
    focusExerciseId: focusAfterLogging(setId, exercises, { settings, restFollows }),
  };
}

const logged = (exercises: readonly WorkoutExercise[]): WorkoutSet[] =>
  exercises.flatMap(({ sets }) => sets).filter((set) => set.completedAt != null).sort((a, b) => a.completedAt! - b.completedAt!);

/** The set logged most recently anywhere in the workout; of two at one instant, the first in the workout. */
export function latestCompletedSet(exercises: readonly WorkoutExercise[]): WorkoutSet | null {
  const sets = logged(exercises);
  return sets.find((set) => set.completedAt === sets.at(-1)!.completedAt) ?? null;
}

/** The sets logged after `lastSeen`, oldest first; nothing when never seen. */
export const setsLoggedSince = (exercises: readonly WorkoutExercise[], lastSeen: number | null): WorkoutSet[] =>
  lastSeen == null ? [] : logged(exercises).filter((set) => set.completedAt! > lastSeen);

/** The set the correction row sits under: the last logged anywhere, when it is a working set of `exercise`. */
export function correctionTarget(exercise: WorkoutExercise, latestLogged: WorkoutSet | null): string | null {
  const isHere = exercise.sets.some((set) => set.id === latestLogged?.id);
  return latestLogged && isHere && latestLogged.completedAt != null && !latestLogged.isWarmup ? latestLogged.id : null;
}

/**
 * `sets` with `edit`'s weight and reps carried onto the open siblings, on the same side, that still hold
 * what the edited set held before (`original`). Only from and onto open sets.
 */
export function propagatingEdit({ edit, original, sets }: { edit: WorkoutSet; original: WorkoutSet; sets: readonly WorkoutSet[] }): WorkoutSet[] {
  if (edit.completedAt != null) return [...sets];
  return sets.map((sibling) => {
    const follows =
      sibling.id !== edit.id &&
      sibling.side === edit.side &&
      sibling.completedAt == null &&
      sibling.weightKg === original.weightKg &&
      sibling.reps === original.reps;
    return follows ? { ...sibling, weightKg: edit.weightKg, reps: edit.reps } : sibling;
  });
}

// MARK: - The rest timer and the button

/** Where the rest timer sits in an exercise's table: under the working set it follows, or at the top after a warm-up or another exercise. */
export type RestAnchor = 'top' | { belowSetId: string };

/** `null` leaves the timer out once a set has been logged since the rest began. */
export function restAnchor(exercise: WorkoutExercise, restedSet: WorkoutSet | null, restStartedAt: number | null): RestAnchor | null {
  if (restedSet?.completedAt == null) return 'top';
  if (restStartedAt != null && restedSet.completedAt > restStartedAt) return null;
  const isHere = exercise.sets.some((set) => set.id === restedSet.id);
  return isHere && !restedSet.isWarmup ? { belowSetId: restedSet.id } : 'top';
}

/** What to do with a rest found after a cold launch: count down what is left, end it once, or nothing. */
export const restToRestore = (restEnd: number | null, now: number): 'running' | 'ended' | 'none' =>
  restEnd == null ? 'none' : restEnd > now ? 'running' : 'ended';

/** What the bottom button does at a moment: paused, it resumes; while a rest runs, it ends it; otherwise the workout's next step. */
export type SlotAction = WorkoutAction | { type: 'skipRest' } | { type: 'resume' };

export function slotAction({ primary, restEnd, isPaused, now }: {
  primary: WorkoutAction | null;
  restEnd: number | null;
  isPaused: boolean;
  now: number;
}): SlotAction | null {
  if (isPaused) return { type: 'resume' };
  return restEnd != null && now < restEnd ? { type: 'skipRest' } : primary;
}

/** How long a rest that ran out keeps the button disabled, and how long after its action changes a tap is ignored. */
export const REST_DONE_GRACE_MS = 1000;
export const SLOT_TAP_LOCKOUT_MS = 400;
export const isInRestGrace = (restEnd: number, now: number): boolean => now >= restEnd && now < restEnd + REST_DONE_GRACE_MS;
export const acceptsTap = (lastActionChangeAt: number | null, now: number): boolean =>
  lastActionChangeAt == null || now - lastActionChangeAt >= SLOT_TAP_LOCKOUT_MS;

/** The seconds a timed hold has run, whole; 0 when stopped. */
export const holdElapsed = (startedAt: number | null, now: number): number =>
  startedAt == null ? 0 : Math.max(Math.trunc((now - startedAt) / 1000), 0);

/** The seconds left to the target; `null` when stopped or without one. */
export const holdRemaining = (startedAt: number | null, targetSeconds: number | null, now: number): number | null =>
  startedAt == null || targetSeconds == null ? null : Math.max(targetSeconds - holdElapsed(startedAt, now), 0);

/** The seconds to log for a hold stopped at `now`, to the nearest; `null` under half a second. */
export function heldSeconds(startedAt: number, now: number): number | null {
  const seconds = Math.round((now - startedAt) / 1000);
  return seconds > 0 ? seconds : null;
}

// MARK: - Supersets

/** The members of `exerciseId`'s superset, when it has more than one. */
export function supersetMembers(exerciseId: string | null, exercises: readonly WorkoutExercise[]): WorkoutExercise[] | null {
  const blocks = workoutBlocks(exercises);
  const block = blocks[blockIndexOf(exerciseId, blocks)];
  return block && block.length > 1 ? block.map((id) => exercises.find((exercise) => exercise.id === id)!) : null;
}

/** Each superset's letter by group id, in workout order; none past "Z". */
export function supersetLetters(exercises: readonly WorkoutExercise[]): Map<string, string> {
  const groups = workoutBlocks(exercises)
    .filter((block) => block.length > 1)
    .map((block) => exercises.find((exercise) => exercise.id === block[0])!.supersetGroupId!);
  return new Map(groups.slice(0, 26).map((group, i) => [group, String.fromCharCode(65 + i)]));
}

/** "B2": the superset's letter and the member's place in it. */
export const supersetMemberLabel = (letter: string, index: number): string => `${letter}${index + 1}`;

/** One line of a superset card's table. A member's logged warm-ups fold into one row, with no set or badge. */
export type SupersetRow = { exerciseId: string; setId: string | null; badge: string | null; endsRound: boolean };

/** The superset card's table: each member's warm-ups, then the working sets in rounds, a pair together. */
export function supersetRows(members: readonly WorkoutExercise[], letter: string): SupersetRow[] {
  const row = (exerciseId: string, setId: string | null, badge: string | null): SupersetRow => ({ exerciseId, setId, badge, endsRound: false });
  const warmups = members.flatMap((member, i) => {
    const sets = member.sets.filter((set) => set.isWarmup);
    const open = sets.filter((set) => set.completedAt == null);
    return [
      ...(open.length < sets.length ? [row(member.id, null, null)] : []),
      ...open.map((set) => row(member.id, set.id, `${supersetMemberLabel(letter, i)}W`)),
    ];
  });
  const working = members.flatMap((member, i) =>
    workingSets(member).map((set) => {
      const round = setRound(set, member);
      return { round, row: row(member.id, set.id, `${supersetMemberLabel(letter, i)}·${round}${sideInitial(set.side)}`) };
    }),
  );
  const lastRound = Math.max(0, ...working.map(({ round }) => round));
  const rounds = Array.from({ length: lastRound }, (_, r) => working.filter(({ round }) => round === r + 1).map((entry) => entry.row));
  return [warmups, ...rounds].flatMap((rows) => rows.map((each, i) => (i === rows.length - 1 ? { ...each, endsRound: true } : each)));
}

/** The set the log button logs next on a superset's card. */
export function nextSupersetSetId(members: readonly WorkoutExercise[], current: string | null): string | null {
  const start = Math.max(members.findIndex(({ id }) => id === current), 0);
  return nextSetInBlock(members.map(({ id }) => id), members, start)?.setId ?? null;
}

/** A row's state on a superset's card, where only the round's next set is current. */
export function supersetRowState(set: WorkoutSet, exercise: WorkoutExercise, isNext: boolean): SetRowState {
  const state = setRowState(set, exercise);
  return state === 'current' && !isNext ? 'upcoming' : state;
}

/** Whether one row of headings fits every member: one tracking mode and one unit for it, given the unit each shows. */
export function sharesColumns(members: readonly WorkoutExercise[], unitOf: (exercise: WorkoutExercise) => { weight: string; distance: string }): boolean {
  const columns = members.map((member) => {
    const unit = unitOf(member);
    return `${member.trackingMode}|${{ weightReps: unit.weight, distanceTime: unit.distance, repsOnly: '', timeOnly: '' }[member.trackingMode]}`;
  });
  return new Set(columns).size <= 1;
}

// MARK: - The strip

/** One block on the exercise strip. */
export type StripItem = {
  id: string;
  names: string[];
  imageNames: (string | null)[];
  supersetLetter: string | null;
  doneSets: number;
  totalSets: number;
  isComplete: boolean;
  isCurrent: boolean;
};

/** The strip, block by block, the one holding `currentExerciseId` current. */
export function stripItems(exercises: readonly WorkoutExercise[], currentExerciseId: string | null): StripItem[] {
  const letters = supersetLetters(exercises);
  return workoutBlocks(exercises).map((block) => {
    const members = block.map((id) => exercises.find((exercise) => exercise.id === id)!);
    const total = (count: (sets: WorkoutSet[]) => number) => members.reduce((sum, member) => sum + count(workingSets(member)), 0);
    const doneSets = total(fullyCompletedSetCount);
    const totalSets = total(pairedSetCount);
    return {
      id: block[0]!,
      names: members.map(({ name }) => name),
      imageNames: members.map(({ imageName }) => imageName),
      supersetLetter: letters.get(members[0]!.supersetGroupId ?? '') ?? null,
      doneSets,
      totalSets,
      isComplete: totalSets > 0 && doneSets >= totalSets,
      isCurrent: currentExerciseId != null && block.includes(currentExerciseId),
    };
  });
}
