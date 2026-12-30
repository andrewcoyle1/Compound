import { MUSCLES, type Muscle, type MuscleGroups, VOLUME_BAND, weeklyMuscleSets } from './muscleVolume.ts';
import { mean, median, roundHalfAway } from './numbers.ts';
import { recentBestSets } from './oneRepMax.ts';
import { type LoggedSession, completedWorkingSets } from './workout.ts';

// A suggestion, per muscle, for the next two to three weeks' hard sets. It changes nothing on its own. The
// direction is from the literature (Scarpelli 2022, Camargo 2026, Spiering 2021); every threshold below is
// Compound's own.
export const VOLUME_RECOMMENDATION = {
  // Weeks of history the baseline and trend are read from.
  windowWeeks: 4,
  // A trend within this many percent a week either way is flat.
  flatTrendPercentPerWeek: 0.5,
  // Below this share of planned sets done, consistency comes first.
  minimumAdherence: 0.8,
  // A rise in RPE at the same load of at least this much is fatigue.
  rpeDriftThreshold: 1,
  // The step up and the step down, as fractions of the baseline.
  increaseLow: 0.1,
  increaseHigh: 0.2,
  decreaseLow: 0.2,
  decreaseHigh: 0.33,
  floorSets: 4,
  olderAdultFloorSets: 6,
  olderAdultAge: 60,
  // A trend needs this many sessions over at least this many days.
  minimumTrendPoints: 3,
  minimumTrendSpanDays: 7,
} as const;

/**
 * `keep`: progressing. `add`: flat strength with steady effort. `reduce`: strength falling, or effort
 * rising at the same load. `beConsistent`: under 80% of the planned sets were done.
 */
export type VolumeAction = 'keep' | 'add' | 'reduce' | 'beConsistent' | 'needsMoreData';

export type VolumeInputs = {
  /** Weekly hard sets for the muscle, oldest first. */
  weeklySets: readonly number[];
  /** Strength change on the exercises that train the muscle directly, % a week. */
  trendPercentPerWeek?: number | null;
  /** The share of planned sets done. */
  adherence?: number | null;
  /** The rise in RPE at an unchanged load. */
  rpeDrift?: number | null;
  age?: number | null;
};

export type VolumeSuggestion = {
  action: VolumeAction;
  /** Median weekly hard sets over the window. */
  baselineSets: number;
  /** Over 20 sets a week: worth a word. */
  isHighVolume: boolean;
  /** Weekly hard sets, in whole sets. */
  suggestedSets: { low: number; high: number } | null;
  trendPercentPerWeek: number | null;
  adherence: number | null;
  rpeDrift: number | null;
};

export function recommendVolume({ weeklySets, trendPercentPerWeek: trend = null, adherence = null, rpeDrift: drift = null, age }: VolumeInputs): VolumeSuggestion {
  const c = VOLUME_RECOMMENDATION;
  const window = weeklySets.slice(-c.windowWeeks);
  const trainedWeeks = window.filter((sets) => sets > 0).length;
  const baseline = median(window) ?? 0;
  const least = (age ?? 0) >= c.olderAdultAge ? c.olderAdultFloorSets : c.floorSets;

  const suggest = (action: VolumeAction, range?: readonly [number, number]): VolumeSuggestion => {
    const low = range && Math.max(roundHalfAway(range[0]), least);
    return {
      action,
      baselineSets: baseline,
      isHighVolume: baseline > VOLUME_BAND.productiveHigh,
      suggestedSets: range && low !== undefined ? { low, high: Math.max(roundHalfAway(range[1]), low) } : null,
      trendPercentPerWeek: trend,
      adherence,
      rpeDrift: drift,
    };
  };

  if (trainedWeeks < 2) return suggest('needsMoreData');
  // A new user, without a full window behind them, starts from the productive band.
  const base = trainedWeeks < c.windowWeeks ? Math.min(Math.max(baseline, VOLUME_BAND.productiveLow), VOLUME_BAND.productiveHigh) : baseline;
  if (adherence != null && adherence < c.minimumAdherence) return suggest('beConsistent', [base, base]);
  if (trend == null) return suggest('needsMoreData');
  if (trend < -c.flatTrendPercentPerWeek || (drift ?? 0) >= c.rpeDriftThreshold) {
    return suggest('reduce', [base * (1 - c.decreaseHigh), base * (1 - c.decreaseLow)]);
  }
  if (trend > c.flatTrendPercentPerWeek) return suggest('keep', [base, base]);
  return suggest('add', [Math.max(base * (1 + c.increaseLow), base + 1), base * (1 + c.increaseHigh)]);
}

const DAY_MS = 86_400_000;

/** The least-squares slope of `points` as a percentage of their mean per week; `null` with fewer than three positive points or a span under a week. */
export function trendPercentPerWeek(points: readonly { at: number; value: number }[]): number | null {
  const valid = points.filter((point) => point.value > 0);
  if (valid.length < VOLUME_RECOMMENDATION.minimumTrendPoints) return null;
  const first = Math.min(...valid.map((point) => point.at));
  const days = valid.map((point) => (point.at - first) / DAY_MS);
  if (Math.max(...days) < VOLUME_RECOMMENDATION.minimumTrendSpanDays) return null;
  const meanX = mean(days);
  const meanY = mean(valid.map((point) => point.value));
  let covariance = 0;
  let variance = 0;
  valid.forEach((point, i) => {
    covariance += (days[i]! - meanX) * (point.value - meanY);
    variance += (days[i]! - meanX) ** 2;
  });
  return (((covariance / variance) * 7) / meanY) * 100;
}

/** One logged set's effort at its load. */
export type EffortSample = { at: number; weightKg: number; rpe: number };

/** The change in mean RPE, later minus earlier, at the load used most often on both sides of `midpoint`; a tie goes to the larger change. */
export function rpeDrift(sets: readonly EffortSample[], midpoint: number): number | null {
  const byLoad = new Map<number, EffortSample[]>();
  for (const set of sets) {
    const load = Math.round(set.weightKg * 100);
    byLoad.set(load, [...(byLoad.get(load) ?? []), set]);
  }
  let best: { count: number; drift: number } | null = null;
  for (const group of byLoad.values()) {
    const before = group.filter((set) => set.at < midpoint).map((set) => set.rpe);
    const after = group.filter((set) => set.at >= midpoint).map((set) => set.rpe);
    if (before.length === 0 || after.length === 0) continue;
    const drift = mean(after) - mean(before);
    if (!best || group.length > best.count || (group.length === best.count && drift > best.drift)) best = { count: group.length, drift };
  }
  return best?.drift ?? null;
}

/**
 * What `recommendVolume` reads for `muscle`, from finished sessions. The trend is the median of the e1RM
 * trends of the exercises that train it directly; adherence the share of those exercises' planned sets
 * done, deload weeks aside; RPE drift the median of theirs.
 */
export function volumeInputs(muscle: Muscle, { sessions, templates, windowStart, end, endDay, age }: {
  sessions: readonly LoggedSession[];
  templates: Readonly<Record<string, MuscleGroups | undefined>>;
  /** The user's midnight four weeks before `endDay`, and now, in epoch milliseconds. */
  windowStart: number;
  end: number;
  endDay: string;
  age?: number | null;
}): VolumeInputs {
  const recent = sessions.filter((session) => session.at >= windowStart && session.at <= end);
  const trainsDirectly = (templateId: string) => templates[templateId]?.[muscle] === 'primary';

  let planned = 0;
  let done = 0;
  const effort = new Map<string, EffortSample[]>();
  for (const session of recent) {
    for (const exercise of session.exercises ?? []) {
      if (!trainsDirectly(exercise.templateId)) continue;
      // A deload week asks for about half its targets; read against them, it would look skipped.
      const plannedSets = session.isDeload ? 0 : (exercise.plannedSets ?? 0);
      planned += plannedSets;
      done += Math.min(completedWorkingSets(exercise), plannedSets);
      for (const { isWarmup, parentSetId, completed, rpe, weightKg } of exercise.sets ?? []) {
        if (isWarmup || parentSetId != null || !completed || rpe == null || weightKg == null || weightKg <= 0) continue;
        const samples = effort.get(exercise.templateId) ?? [];
        effort.set(exercise.templateId, samples);
        samples.push({ at: session.at, weightKg, rpe });
      }
    }
  }
  const midpoint = windowStart + (end - windowStart) / 2;
  const trends = [...recentBestSets(recent)].flatMap(([id, { points }]) => (trainsDirectly(id) ? (trendPercentPerWeek(points) ?? []) : []));
  return {
    weeklySets: weeklyMuscleSets(sessions, templates, endDay, VOLUME_RECOMMENDATION.windowWeeks, MUSCLES)[muscle]!,
    trendPercentPerWeek: median(trends),
    adherence: planned > 0 ? done / planned : null,
    rpeDrift: median([...effort.values()].flatMap((samples) => rpeDrift(samples, midpoint) ?? [])),
    age: age ?? null,
  };
}
