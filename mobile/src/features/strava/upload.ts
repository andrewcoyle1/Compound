/** A finished workout as Strava takes it (`strava_strength_file.dart`): its sets as a file, and in words. https://developers.strava.com/docs/uploads/ */
import { type DistanceUnit, type WeightUnit, duration, inUnit, weightSymbol } from '@/format';
import type { Exercise, WorkoutSession, WorkoutSet } from '@/models/training';

import { exerciseType } from './exerciseType';

/** What sending a workout needs besides it. */
export type StravaContext = { library: readonly Exercise[]; weightUnit: WeightUnit; distanceUnit: DistanceUnit };

/** Working sets that were done. Strava has no sides, so a left and the right after it are one, and drops and mini-sets are part of their set. */
export function uploadedSets(sets: readonly WorkoutSet[]): WorkoutSet[] {
  const done = sets.filter(({ isWarmup, completedAt, parentSetId }) => !isWarmup && completedAt && !parentSetId);
  return done.filter(({ side }, index) => !(side === 'right' && done[index - 1]?.side === 'left'));
}

/** As the set reads in the app, without a machine's own weight. None for a bodyweight set, or one with assistance. */
function loadKg({ weightKg, machineBaseKg }: WorkoutSet): number | undefined {
  const load = weightKg === undefined ? 0 : weightKg - (machineBaseKg ?? 0);
  return load > 0 ? load : undefined;
}

/** Undefined for a workout with nothing Strava can take: it refuses a file without a set. */
export function strengthFile({ dateCreated, endedAt, pausedSeconds, exercises }: WorkoutSession, library: readonly Exercise[]) {
  if (!endedAt) return undefined;
  const sets = exercises.flatMap((exercise) => {
    const type = exerciseType(exercise.templateId, library);
    return type ? uploadedSets(exercise.sets).map((set) => ({ exercise_type: type, repetitions: set.reps, weight: loadKg(set), duration: set.durationSec })) : [];
  });
  if (sets.length === 0) return undefined;
  const elapsed = (endedAt.getTime() - dateCreated.getTime()) / 1000;
  return {
    version: '1.0',
    start_time: `${dateCreated.toISOString().slice(0, 19)}Z`,
    utc_offset: dateCreated.getTimezoneOffset() * -60,
    elapsed_time: Math.trunc(elapsed),
    active_time: Math.trunc(Math.max(0, elapsed - (pausedSeconds ?? 0))),
    creator: { name: 'Compound' },
    sets,
  };
}

/** At most one decimal, with a half going to the even one, as the older apps write it. */
function number(value: number): string {
  const tenths = value * 10;
  const down = Math.floor(tenths);
  const rounded = tenths - down === 0.5 ? down + (down % 2) : Math.round(tenths);
  return (rounded / 10).toLocaleString('en-US', { maximumFractionDigits: 1 });
}

function setInWords(set: WorkoutSet, { weightUnit, distanceUnit }: StravaContext): string | undefined {
  const { reps, durationSec, distanceMeters } = set;
  const kilograms = loadKg(set);
  // In the unit it was lifted in, where it says.
  const unit = (['pounds', 'kilograms'] as const).find((one) => one === set.weightUnit) ?? weightUnit;
  const weight = kilograms === undefined ? undefined : `${number(inUnit(kilograms, unit))} ${weightSymbol(unit)}`;
  if (reps !== undefined) return weight ? `${weight} × ${reps}` : reps === 1 ? '1 rep' : `${number(reps)} reps`;
  if (weight && durationSec !== undefined) return `${weight} × ${duration(durationSec)}`;
  if (distanceMeters) return distanceUnit === 'miles' ? `${number(distanceMeters * 0.000621371)} mi` : `${number(distanceMeters / 1000)} km`;
  return durationSec === undefined ? weight : duration(durationSec);
}

/** The notes, then a line for each exercise: "Bench Press: 100 kg × 8, 95 kg × 7". In English whatever the app speaks, as the older apps send it. */
export function describe({ notes, exercises }: WorkoutSession, context: StravaContext): string | undefined {
  const lines = exercises.flatMap(({ name, sets }) => {
    const words = uploadedSets(sets).flatMap((set) => setInWords(set, context) ?? []);
    return words.length > 0 ? `${name}: ${words.join(', ')}` : [];
  });
  return [notes?.trim(), lines.join('\n')].filter(Boolean).join('\n\n') || undefined;
}
