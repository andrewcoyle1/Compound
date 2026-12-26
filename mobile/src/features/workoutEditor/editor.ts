/** Making and changing a planned workout (`workout_editor_rules.dart`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { planLink, targetsIn } from '@/features/library/workouts';
import type { GymProfile } from '@/models/gym';
import { type Exercise, type SetTarget, type WorkoutTemplate, type WorkoutTemplateExercise, workoutTemplate } from '@/models/training';

type NewId = () => string;
type Exercises = readonly WorkoutTemplateExercise[];
export type WeekTargets = WorkoutTemplateExercise['setTargetsByMicrocycle'][number];

/** What is being made or changed. Nothing is saved until the end, so the exercises outlive going back to the name. */
export type WorkoutForm = { name: string; gymProfileId?: string; exercises: WorkoutTemplateExercise[] };

export const formOf = (plan: WorkoutTemplate | undefined): WorkoutForm => ({ name: plan?.name ?? '', gymProfileId: plan?.gymProfileId, exercises: plan?.exercises ?? [] });

/** Whether closing would lose anything. */
export const hasChanges = (form: WorkoutForm, plan: WorkoutTemplate | undefined) => JSON.stringify(form) !== JSON.stringify(formOf(plan));

/** The gym saved without asking: the workout's own while it exists, else the only one. */
const knownGym = (id: string | undefined, gyms: readonly GymProfile[]) => gyms.find((gym) => gym.id === id) ?? (gyms.length === 1 ? gyms[0] : undefined);

/** The gyms to choose from, or none when there is nothing to ask. */
export const gymsToAsk = (form: WorkoutForm, gyms: readonly GymProfile[]): readonly GymProfile[] => (knownGym(form.gymProfileId, gyms) ? [] : gyms);

/** How many pieces a gym has in use. */
export function activeEquipment(gym: GymProfile): number {
  return Object.values(gym).reduce<number>((sum, value) => sum + (Array.isArray(value) ? value.filter((item: { isActive: boolean }) => item.isActive).length : 0), 0);
}

/** What stops the workout being saved: an exercise whose link isn't a web address. */
export const badLink = (exercises: Exercises) => exercises.find((exercise) => !isLinkFine(exercise));
export const isLinkFine = (exercise: WorkoutTemplateExercise) => !exercise.linkUrl?.trim() || planLink(exercise) !== undefined;

/** `gyms` is missing until they are read, which leaves the workout's as it is. */
type Saving = { uid: string; now: Date; newId: NewId; gyms: readonly GymProfile[] | undefined };

/** The workout as saved, changed in place or new. */
export function saving(form: WorkoutForm, plan: WorkoutTemplate | undefined, { uid, now, newId, gyms }: Saving): Change {
  const saved: WorkoutTemplate = {
    ...(plan ?? { workoutId: newId(), authorId: uid, dateCreated: now }),
    name: form.name.trim(),
    gymProfileId: gyms ? knownGym(form.gymProfileId, gyms)?.id : form.gymProfileId,
    exercises: form.exercises.map(tidied),
    dateModified: now,
  };
  // A field left out of a merge would stay as it was.
  const withoutGym = plan?.gymProfileId !== undefined && saved.gymProfileId === undefined ? { [workoutTemplate.keys.gymProfileId]: removed } : {};
  return { path: `${paths.workouts(uid)}/${saved.workoutId}`, stored: { ...workoutTemplate.encode(saved), ...withoutGym } };
}

export const tidied = (exercise: WorkoutTemplateExercise): WorkoutTemplateExercise => ({
  ...exercise,
  notes: exercise.notes?.trim() || undefined,
  linkUrl: planLink(exercise),
  setTargets: exercise.setTargets.map(inOrder),
  setTargetsByMicrocycle: exercise.setTargetsByMicrocycle.map((week) => ({ ...week, setTargets: week.setTargets.map(inOrder) })),
});

/** A least typed above the most is the two the wrong way round. */
const inOrder = (target: SetTarget): SetTarget =>
  target.minReps !== undefined && target.maxReps !== undefined && target.minReps > target.maxReps ? { ...target, minReps: target.maxReps, maxReps: target.minReps } : target;

// Exercises

/** Compound's own choice of where a new exercise starts, not a finding. */
const startingReps = { minReps: 8, maxReps: 12 };

/** With `picked` after them, each once: one set of 8–12 to start from. */
export function adding(exercises: Exercises, picked: readonly Exercise[], newId: NewId): WorkoutTemplateExercise[] {
  const there = new Set(exercises.map(({ exercise }) => exercise.id));
  const fresh = picked.filter(({ id }) => !there.has(id));
  return [
    ...exercises,
    ...fresh.map((exercise): WorkoutTemplateExercise => ({
      id: newId(), exercise, setTargets: [{ id: newId(), setNumber: 1, setType: 'standard', ...startingReps }], setRestTimers: false, substituteExerciseIds: [], setTargetsByMicrocycle: [],
    })),
  ];
}

export const removing = (exercises: Exercises, id: string) => withoutLoneMembers(exercises.filter((one) => one.id !== id));

/** One exercise on its own is not a superset. */
function withoutLoneMembers(exercises: Exercises): WorkoutTemplateExercise[] {
  const isAlone = (group: string) => exercises.filter(({ supersetGroupId }) => supersetGroupId === group).length < 2;
  return exercises.map((one) => (one.supersetGroupId !== undefined && isAlone(one.supersetGroupId) ? { ...one, supersetGroupId: undefined } : one));
}

/** The chosen ones as one superset, gathered where the first of them is. */
export function grouping(exercises: Exercises, ids: ReadonlySet<string>, groupId: string): WorkoutTemplateExercise[] {
  if (exercises.filter(({ id }) => ids.has(id)).length < 2) return [...exercises];
  const grouped = withoutLoneMembers(exercises.map((one) => (ids.has(one.id) ? { ...one, supersetGroupId: groupId } : one)));
  const seen = new Set<string>();
  return grouped.flatMap((one) => {
    const group = one.supersetGroupId;
    if (group === undefined) return [one];
    if (seen.has(group)) return [];
    seen.add(group);
    return grouped.filter(({ supersetGroupId }) => supersetGroupId === group);
  });
}

export const leavingSuperset = (exercises: Exercises, id: string) => withoutLoneMembers(exercises.map((one) => (one.id === id ? { ...one, supersetGroupId: undefined } : one)));

/** Where a superset's members sit together, first and last. */
function run(exercises: Exercises, group: string | undefined): [first: number, last: number] | undefined {
  if (group === undefined) return undefined;
  const at = exercises.flatMap(({ supersetGroupId }, index) => (supersetGroupId === group ? [index] : []));
  const [first] = at;
  const last = at.at(-1);
  return first !== undefined && last !== undefined && at.length > 1 && last - first + 1 === at.length ? [first, last] : undefined;
}

/**
 * Moved as SwiftUI's lists do it, `to` counted before the move. A superset stays together: a member
 * moved within it changes places, and one moved out takes the others along. Nothing lands inside another.
 */
export function moving(exercises: Exercises, from: readonly number[], to: number): WorkoutTemplateExercise[] {
  const place = (indexes: ReadonlySet<number>, target: number) => {
    const where = (isIn: (index: number) => boolean) => exercises.filter((_, index) => isIn(index));
    return [...where((i) => i < target && !indexes.has(i)), ...where((i) => indexes.has(i)), ...where((i) => i >= target && !indexes.has(i))];
  };
  const [only] = from;
  if (from.length === 1 && only !== undefined) {
    const own = run(exercises, exercises[only]?.supersetGroupId);
    if (own && to >= own[0] && to <= own[1] + 1) return place(new Set(from), to);
  }
  const groups = new Set(from.flatMap((index) => exercises[index]?.supersetGroupId ?? []));
  const moved = new Set(exercises.flatMap(({ supersetGroupId }, index) => (from.includes(index) || (supersetGroupId !== undefined && groups.has(supersetGroupId)) ? [index] : [])));
  const group = exercises[to]?.supersetGroupId;
  const other = run(exercises, group);
  const isInside = other && group !== undefined && !groups.has(group) && exercises[to - 1]?.supersetGroupId === group;
  return place(moved, isInside ? (Math.min(...moved) < to ? other[1] + 1 : other[0]) : to);
}

// Sets

/** With one more, asking for what the last did. */
export function addingSet(targets: readonly SetTarget[], newId: NewId): SetTarget[] {
  const last = targets.at(-1);
  const { minReps, maxReps } = last ?? startingReps;
  return [...targets, { id: newId(), setNumber: targets.length + 1, setType: 'standard', minReps, maxReps, rirTarget: last?.rirTarget }];
}

export const deletingSet = (targets: readonly SetTarget[], id: string): SetTarget[] =>
  targets.filter((target) => target.id !== id).map((target, index) => ({ ...target, setNumber: index + 1 }));

/** A typed count, from 1 to 999. A target of no reps would be progressed from. */
export function typedReps(typed: string): number | undefined {
  const digits = /^\d+$/.exec(typed.trim())?.[0];
  return digits === undefined ? undefined : Math.min(Math.max(Number(digits), 1), 999);
}

export type SetKind = Exclude<SetTarget['setType'], 'failure'>;
export const setKinds = ['standard', 'amrap', 'myo', 'restPause', 'cluster', 'drop', 'partials', 'stretch', 'hold'] as const satisfies readonly SetKind[];

/** A failure set from before there were AMRAP sets is one. */
export const kindOf = ({ setType }: SetTarget): SetKind => (setType === 'failure' ? 'amrap' : setType);
export const plansMiniSets = (kind: SetKind) => kind === 'myo' || kind === 'restPause' || kind === 'cluster';

/** The choices, and what a kind starts from, are Compound's own. */
export const dropSteps = [10, 20, 25, 30] as const;
export const dropStep = ({ dropStepPercent = 20 }: SetTarget) => dropStepPercent;
export const mostDrops = 5;
export const mostMiniSets = 6;
export const holdSeconds = ({ holdSeconds: seconds = 30 }: SetTarget) => seconds;

const sorted = (values: Iterable<number>) => [...new Set(values)].sort((a, b) => a - b);
/** With the current one among them, so that one from an import still shows. */
export const holdChoices = (target: SetTarget) => sorted([15, 20, 30, 45, 60, holdSeconds(target)]);
export const partialChoices = ({ partialReps }: SetTarget) => sorted([...Array.from({ length: 10 }, (_, index) => index + 1), ...(partialReps === undefined ? [] : [partialReps])]);
export const warmUpChoices = ({ warmupSetCount }: WorkoutTemplateExercise) => sorted([0, 1, 2, 3, 4, ...(warmupSetCount === undefined ? [] : [warmupSetCount])]);
/** 15 seconds to 10 minutes. */
export const restChoices = ({ restSeconds }: WorkoutTemplateExercise) =>
  sorted([...Array.from({ length: 40 }, (_, index) => (index + 1) * 15), ...(restSeconds === undefined ? [] : [restSeconds])]);
export const rirChoices = [0, 1, 2, 3, 4, 5, 6] as const;

/** The set as `kind`, with a plan to start from. */
export function withKind(target: SetTarget, kind: SetKind): SetTarget {
  const changed = { ...target, setType: kind };
  if (kind === 'drop') return { ...changed, dropCount: target.dropCount ?? 2 };
  if (plansMiniSets(kind)) return { ...changed, miniSetCount: target.miniSetCount ?? 3 };
  if (kind === 'amrap') return { ...changed, amrapTargetReps: target.amrapTargetReps ?? target.minReps ?? target.maxReps };
  if (kind === 'stretch' || kind === 'hold') return { ...changed, holdSeconds: holdSeconds(target) };
  return changed;
}

// Weeks

const lastWeek = 52;

/** The exercise's own targets, or those of the week that starts on `week`. */
export const targetsFrom = (exercise: WorkoutTemplateExercise, week?: number): readonly SetTarget[] =>
  week === undefined ? exercise.setTargets : (exercise.setTargetsByMicrocycle.find(({ fromMicrocycle }) => fromMicrocycle === week)?.setTargets ?? []);

export const withTargets = (exercise: WorkoutTemplateExercise, week: number | undefined, change: (targets: readonly SetTarget[]) => SetTarget[]): WorkoutTemplateExercise =>
  week === undefined
    ? { ...exercise, setTargets: change(exercise.setTargets) }
    : { ...exercise, setTargetsByMicrocycle: exercise.setTargetsByMicrocycle.map((one) => (one.fromMicrocycle === week ? { ...one, setTargets: change(one.setTargets) } : one)) };

export const inWeekOrder = (weeks: readonly WeekTargets[]): WeekTargets[] => [...weeks].sort((a, b) => a.fromMicrocycle - b.fromMicrocycle);

/** The week after the last one that changes the targets, or the first free one; none once every week does. The first week has the exercise's own. */
export function nextWeek(weeks: readonly WeekTargets[]): number | undefined {
  const taken = weeks.map(({ fromMicrocycle }) => fromMicrocycle);
  const next = Math.max(1, ...taken) + 1;
  if (next <= lastWeek) return next;
  return Array.from({ length: lastWeek - 1 }, (_, index) => index + 2).find((week) => !taken.includes(week));
}

/** With another week, which starts from what the week before asks for. */
export function addingWeek(exercise: WorkoutTemplateExercise, newId: NewId): WeekTargets[] {
  const week = nextWeek(exercise.setTargetsByMicrocycle);
  if (week === undefined) return exercise.setTargetsByMicrocycle;
  return inWeekOrder([...exercise.setTargetsByMicrocycle, { fromMicrocycle: week, setTargets: targetsIn(exercise, week - 1).map((target) => ({ ...target, id: newId() })) }]);
}

/** The weeks the one at `index` can start on: between the ones beside it. */
export const weekSpan = (weeks: readonly WeekTargets[], index: number) => ({
  min: (weeks[index - 1]?.fromMicrocycle ?? 1) + 1,
  max: (weeks[index + 1]?.fromMicrocycle ?? lastWeek + 1) - 1,
});

/** Which weeks have how many sets. `through` is missing for the last, which runs on; there are none when every week is the same. */
export function weekSegments({ setTargets, setTargetsByMicrocycle }: WorkoutTemplateExercise): { from: number; through?: number; sets: number }[] {
  const weeks = inWeekOrder(setTargetsByMicrocycle);
  const [first] = weeks;
  if (!first) return [];
  const own = first.fromMicrocycle > 1 ? [{ fromMicrocycle: 1, setTargets }] : [];
  return [...own, ...weeks].map((week, index, all) => {
    const next = all[index + 1];
    return { from: week.fromMicrocycle, through: next && next.fromMicrocycle - 1, sets: week.setTargets.length };
  });
}
