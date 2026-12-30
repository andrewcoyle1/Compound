/** The user's workouts and what a planned one asks for (`training_library.dart` and `template_summary.dart`). */
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { Exercise, Mesocycle, Muscle, MuscleTargetType, SetTarget, WorkoutTemplate, WorkoutTemplateExercise } from '@/models/training';
import { search } from '@/search';

import { muscleName } from './exercises';
import { prebuiltMesocycles, prebuiltWorkouts } from './prebuilt';

type Named = { name: string };
export const byName = <T extends Named>(items: readonly T[]) => [...items].sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }));

const fields = ({ name, exercises, description }: WorkoutTemplate) => [[name], exercises.map(({ exercise }) => exercise.name), [description]];

/** The user's workouts and the app's that match, best first. */
export const findWorkouts = (own: readonly WorkoutTemplate[], query: string) => search(byName([...own, ...prebuiltWorkouts()]), query, fields);

export type MesocycleDays = { mesocycle: Mesocycle; days: WorkoutTemplate[] };

/** Each mesocycle's workouts, in their order in it. A query leaves only those that match. */
export function mesocycleDays(mesocycles: readonly Mesocycle[], query = ''): MesocycleDays[] {
  return byName(mesocycles).flatMap((mesocycle) => {
    const days = mesocycle.workoutTemplates.filter(({ exercises }) => exercises.length > 0);
    const hits = query ? new Set(search(days, query, fields)) : undefined;
    const shown = hits ? days.filter((day) => hits.has(day)) : days;
    return shown.length > 0 ? { mesocycle, days: shown } : [];
  });
}

type Owned = { workouts: readonly WorkoutTemplate[]; mesocycles: readonly Mesocycle[] };

/** A workout by its id, and the mesocycle it is a day of. Two mesocycles can hold the same day, so the one it was opened from comes first. */
export function findPlan({ workouts, mesocycles }: Owned, workoutId: string, mesocycleId?: string): { plan: WorkoutTemplate; mesocycle?: Mesocycle } | undefined {
  const dayIn = (mesocycle: Mesocycle) => mesocycle.workoutTemplates.find((day) => day.workoutId === workoutId);
  const inside = [...mesocycles, ...prebuiltMesocycles()].find(({ id }) => id === mesocycleId);
  const opened = inside && dayIn(inside);
  if (opened) return { plan: opened, mesocycle: inside };
  const own = workouts.find((workout) => workout.workoutId === workoutId);
  if (own) return { plan: own };
  const mesocycle = mesocycles.find(dayIn);
  if (mesocycle) return { plan: dayIn(mesocycle)!, mesocycle };
  const prebuilt = prebuiltWorkouts().find((workout) => workout.workoutId === workoutId);
  return prebuilt && { plan: prebuilt };
}

/** An exercise's targets in a microcycle, counted from 1: the latest change made at or before it, else its own. */
export function targetsIn({ setTargets, setTargetsByMicrocycle }: WorkoutTemplateExercise, microcycle?: number): SetTarget[] {
  const changes = setTargetsByMicrocycle.filter(({ fromMicrocycle }) => microcycle !== undefined && microcycle >= 1 && fromMicrocycle <= microcycle);
  return changes.sort((a, b) => b.fromMicrocycle - a.fromMicrocycle)[0]?.setTargets ?? setTargets;
}

/** "8", or "8–12" */
const range = (low: number, high: number) => (low === high ? formatNumber(low) : `${formatNumber(low)}–${formatNumber(high)}`);
const least = (values: number[]) => (values.length > 0 ? Math.min(...values) : undefined);
const most = (values: number[]) => (values.length > 0 ? Math.max(...values) : undefined);

/** "3 sets · 8–12 · RIR 1–2" */
export function targetsText(targets: readonly SetTarget[]): string {
  const low = least(targets.flatMap(({ minReps }) => minReps ?? []));
  const high = most(targets.flatMap(({ maxReps }) => maxReps ?? []));
  const rirs = targets.flatMap(({ rirTarget }) => rirTarget ?? []);
  const parts = [t('setCount', { count: targets.length })];
  if (high !== undefined) parts.push(range(low ?? 1, high));
  else if (low !== undefined) parts.push(`${formatNumber(low)}+`);
  if (rirs.length > 0) parts.push(t('rirRange', { range: range(least(rirs)!, most(rirs)!) }));
  return parts.join(' · ');
}

/** "8–12 reps" */
export function repsText({ minReps, maxReps }: SetTarget): string {
  if (maxReps !== undefined) return t('templateRepRange', { range: range(minReps ?? 1, maxReps) });
  return minReps === undefined ? t('templateNoTarget') : t('templateRepFloor', { min: minReps });
}

/** "3 warm-ups · Rest 2:00" */
export function setupText({ warmupSetCount = 0, restSeconds = 0 }: WorkoutTemplateExercise): string {
  return [warmupSetCount > 0 && t('warmupCount', { count: warmupSetCount }), restSeconds > 0 && t('restValue', { time: format.duration(restSeconds) })].filter(Boolean).join(' · ');
}

export type MuscleTag = { muscle: Muscle; name: string; isPrimary: boolean };

function sorted(targets: Partial<Record<Muscle, MuscleTargetType>>): MuscleTag[] {
  return (Object.keys(targets) as Muscle[])
    .map((muscle) => ({ muscle, name: muscleName(muscle), isPrimary: targets[muscle] !== 'secondary' }))
    .sort((a, b) => Number(b.isPrimary) - Number(a.isPrimary) || a.name.localeCompare(b.name));
}

/** The muscles a workout trains, its primary ones first. */
export function muscleTags({ exercises }: Pick<WorkoutTemplate, 'exercises'>): MuscleTag[] {
  const merged: Partial<Record<Muscle, MuscleTargetType>> = {};
  for (const { exercise } of exercises) {
    for (const [muscle, target] of Object.entries(exercise.muscleGroups) as [Muscle, MuscleTargetType][]) {
      if (!merged[muscle] || target === 'primary') merged[muscle] = target;
    }
  }
  return sorted(merged);
}

/** Planned sets for a muscle: a set counts one for its primary muscles and half for its secondary ones. */
export type PlannedMuscle = { muscle: Muscle; name: string; sets: number; exercises: number };

export function plannedMuscles(exercises: readonly WorkoutTemplateExercise[]): PlannedMuscle[] {
  const planned = new Map<Muscle, PlannedMuscle>();
  for (const { exercise, setTargets } of exercises) {
    if (setTargets.length === 0) continue;
    for (const [muscle, target] of Object.entries(exercise.muscleGroups) as [Muscle, MuscleTargetType][]) {
      const one = planned.get(muscle) ?? { muscle, name: muscleName(muscle), sets: 0, exercises: 0 };
      planned.set(muscle, { ...one, sets: one.sets + setTargets.length * (target === 'secondary' ? 0.5 : 1), exercises: one.exercises + 1 });
    }
  }
  return byName([...planned.values()]);
}

/** "3 sets", "2.5 sets" */
export const plannedSetsText = (sets: number) => (Number.isInteger(sets) ? t('setCount', { count: sets }) : t('setCountDecimal', { count: formatNumber(sets, 1) }));

/** "A" for the first superset, and so on, by its id. One exercise on its own is not a superset. */
export function supersetLetters(exercises: readonly WorkoutTemplateExercise[]): Map<string, string> {
  const groups = exercises.flatMap(({ supersetGroupId }) => supersetGroupId ?? []);
  const shared = [...new Set(groups)].filter((group) => groups.filter((other) => other === group).length > 1);
  return new Map(shared.slice(0, 26).map((group, index) => [group, String.fromCharCode(65 + index)]));
}

/** The exercises that can stand in for this one, that still exist. */
export const alternativeNames = ({ substituteExerciseIds }: WorkoutTemplateExercise, library: readonly Exercise[]) =>
  substituteExerciseIds.flatMap((id) => library.find((exercise) => exercise.id === id)?.name ?? []);

/** The plan's web link, if it is one. */
export function planLink({ linkUrl = '' }: WorkoutTemplateExercise): string | undefined {
  const link = linkUrl.trim();
  return /^https?:\/\/[^\s/?#]+/i.test(link) ? link : undefined;
}
