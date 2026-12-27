import { daysBetween } from './dayKey.ts';
import type { LoggedExercise, LoggedSession, LoggedSet, SetSide } from './workout.ts';

/** The muscles an exercise can train, as Firestore stores them. */
export const MUSCLES = [
  'triceps', 'upperTraps', 'obliques', 'neck', 'lats', 'forearms', 'sideDelts', 'rearDelts', 'frontDelts', 'chest', 'biceps',
  'upperBack', 'lowerBack', 'abs', 'serratus', 'quads', 'hamstrings', 'glutes', 'calves', 'abductors', 'adductors', 'tibialis',
] as const;
export type Muscle = (typeof MUSCLES)[number];
export type MuscleTarget = 'primary' | 'secondary';
export type MuscleGroups = Partial<Record<Muscle, MuscleTarget>>;

/** A set logged below this RPE does not count. Compound's own cut-off. */
export const MIN_HARD_SET_RPE = 6;
/** What each drop or mini-set adds to its set. */
export const MINI_SET_CREDIT = 0.5;
/** The most one set and its drops or mini-sets can count for. */
export const MAX_CREDIT_PER_SET = 2;

/** A muscle trained directly gets the whole set; one assisting gets half. */
const muscleFactor = (target: MuscleTarget) => (target === 'secondary' ? 0.5 : 1);

/** A finished working set close enough to failure to count; a set with no RPE counts. */
export const isHardSet = (set: LoggedSet): boolean =>
  !set.isWarmup && set.completed === true && (set.rpe == null || set.rpe >= MIN_HARD_SET_RPE);

function setCredit(set: LoggedSet, sets: readonly LoggedSet[]): number {
  const extras = sets.filter(
    (piece) =>
      piece.parentSetId != null &&
      piece.parentSetId === set.id &&
      !piece.isWarmup &&
      piece.completed &&
      (piece.kind === 'drop' || set.kind === 'myo' || set.kind === 'restPause'),
  ).length;
  return Math.min(MAX_CREDIT_PER_SET, 1 + MINI_SET_CREDIT * extras);
}

/**
 * The hard sets in one logged exercise. Each counts 1, plus 0.5 for every finished drop (or mini-set
 * of a myo-rep or rest-pause set), up to 2. A left/right pair is one set, worth its better half.
 */
export function hardSets(exercise: Pick<LoggedExercise, 'sets'>): number {
  const sets = exercise.sets ?? [];
  let total = 0;
  let previous: { side: SetSide | null; credit: number } | null = null;
  // The pair is the row before, hard or not: a right side after an easy left is worth its own
  // credit, not nothing.
  for (const set of sets) {
    if (set.isWarmup || !set.completed || set.parentSetId != null) continue;
    const credit = isHardSet(set) ? setCredit(set, sets) : 0;
    total += set.side === 'right' && previous?.side === 'left' ? Math.max(0, credit - previous.credit) : credit;
    previous = { side: set.side ?? null, credit };
  }
  return total;
}

/**
 * Weighted hard sets per muscle in `weeks` rolling seven-day windows ending on `endDay`, oldest
 * first. `templates` maps a template id to the muscles it trains. `muscles` are always present,
 * zero-filled; any other muscle appears once it has sets.
 */
export function weeklyMuscleSets(
  sessions: readonly LoggedSession[],
  templates: Readonly<Record<string, MuscleGroups | undefined>>,
  endDay: string,
  weeks = 12,
  muscles: readonly string[] = [],
): Record<string, number[]> {
  const result: Record<string, number[]> = Object.fromEntries(muscles.map((muscle) => [muscle, Array<number>(weeks).fill(0)]));
  for (const session of sessions) {
    const daysAgo = daysBetween(session.day, endDay);
    if (daysAgo < 0 || daysAgo >= weeks * 7) continue;
    const bucket = weeks - 1 - Math.floor(daysAgo / 7);
    for (const [muscle, sets] of weightedSets(session, templates)) {
      const buckets = (result[muscle] ??= Array<number>(weeks).fill(0));
      buckets[bucket]! += sets;
    }
  }
  return result;
}

/** Weighted hard sets per muscle on each day a session ended. A muscle or day with none is absent. */
export function dailyMuscleSets(
  sessions: readonly LoggedSession[],
  templates: Readonly<Record<string, MuscleGroups | undefined>>,
): Partial<Record<Muscle, Record<string, number>>> {
  const result: Partial<Record<Muscle, Record<string, number>>> = {};
  for (const session of sessions) {
    for (const [muscle, sets] of weightedSets(session, templates)) {
      const days = (result[muscle] ??= {});
      days[session.day] = (days[session.day] ?? 0) + sets;
    }
  }
  return result;
}

function* weightedSets(session: LoggedSession, templates: Readonly<Record<string, MuscleGroups | undefined>>): Generator<[Muscle, number]> {
  for (const exercise of session.exercises ?? []) {
    const groups = templates[exercise.templateId];
    if (!groups) continue;
    const sets = hardSets(exercise);
    if (sets <= 0) continue;
    for (const [muscle, target] of Object.entries(groups)) yield [muscle as Muscle, sets * muscleFactor(target)];
  }
}

/**
 * Where a week's hard sets for one muscle fall, one band for every muscle. Only 10–20 rests on the
 * meta-analyses; the cut-point at 4 is Compound's own.
 */
export type VolumeTier = 'belowMaintenance' | 'maintaining' | 'productive' | 'high';
export const VOLUME_BAND = { maintenance: 4, productiveLow: 10, productiveHigh: 20 } as const;

export function volumeTier(sets: number): VolumeTier {
  if (sets < VOLUME_BAND.maintenance) return 'belowMaintenance';
  if (sets < VOLUME_BAND.productiveLow) return 'maintaining';
  return sets > VOLUME_BAND.productiveHigh ? 'high' : 'productive';
}
