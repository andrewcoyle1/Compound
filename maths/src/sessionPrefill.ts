import { type ProgressionSuggestion, type SuggestedSet, suggestionAt } from './progression.ts';
import { type TrackingMode, type WorkoutSet, historyKeyFor, isSubSet } from './training.ts';

/**
 * How a new session's working sets are filled in: with what was logged last time, left blank, or with
 * the engine's suggestions by history key, anything missing falling back to last time.
 */
export type SessionPrefill = 'previousValues' | 'empty' | { suggestions: Readonly<Record<string, ProgressionSuggestion>> };

/** The suggestion for one exercise; `null` with none or `noHistory`. */
export function prefillSuggestion(prefill: SessionPrefill, templateId: string, occurrence = 0): ProgressionSuggestion | null {
  const suggestion = typeof prefill === 'string' ? null : prefill.suggestions[historyKeyFor(templateId, occurrence)];
  return suggestion && suggestion.rationale !== 'noHistory' ? suggestion : null;
}

/**
 * `workingSets` filled from the exercise's suggestion, falling back field by field to last time; a set
 * with neither stays as built. Sub-sets are left alone, and last time is read one row per set, a pair's
 * left standing for it.
 */
export function prefillWorkingSets(workingSets: readonly WorkoutSet[], { prefill, templateId, occurrence = 0, previousSets, round }: {
  prefill: SessionPrefill;
  templateId: string;
  occurrence?: number;
  previousSets: readonly WorkoutSet[] | null;
  round: (kg: number) => number;
}): WorkoutSet[] {
  if (prefill === 'empty') return [...workingSets];
  const suggestion = prefillSuggestion(prefill, templateId, occurrence);
  const previousWorking = (previousSets ?? []).filter((set) => !set.isWarmup && set.side !== 'right' && !isSubSet(set));
  let position = 0;
  return workingSets.map((set) => {
    if (isSubSet(set)) return set;
    const suggested = suggestion && suggestionAt(suggestion, position);
    const previous = previousWorking[position];
    position++;
    if (!suggested && !previous) return set;
    const weightKg = suggested?.weightKg ?? previous?.weightKg ?? set.weightKg;
    return {
      ...set,
      reps: suggested?.reps ?? previous?.reps ?? set.reps,
      weightKg: weightKg == null ? null : round(weightKg),
      bands: previous?.bands ?? set.bands,
      durationSec: suggested?.durationSec ?? previous?.durationSec ?? set.durationSec,
      distanceMeters: suggested?.distanceMeters ?? previous?.distanceMeters ?? set.distanceMeters,
      targetReps: suggested?.targetReps ?? set.targetReps,
      isWarmup: false,
      completedAt: null,
    };
  });
}

/** `set` with last time's figures for the tracking mode; a weighted set with no weight last time keeps its own. */
export function fillingFromPrevious(set: WorkoutSet, previous: WorkoutSet, trackingMode: TrackingMode): WorkoutSet {
  const { reps, durationSec, distanceMeters, bands } = previous;
  switch (trackingMode) {
    case 'weightReps':
      return { ...set, weightKg: previous.weightKg ?? set.weightKg, bands, reps };
    case 'repsOnly':
      return { ...set, reps };
    case 'timeOnly':
      return { ...set, durationSec };
    case 'distanceTime':
      return { ...set, distanceMeters, durationSec };
  }
}

/** `set` with a suggestion in place, leaving what it says nothing about. */
export const fillingFromSuggestion = (set: WorkoutSet, suggestion: SuggestedSet): WorkoutSet => ({
  ...set,
  weightKg: suggestion.weightKg ?? set.weightKg,
  reps: suggestion.reps ?? set.reps,
  durationSec: suggestion.durationSec ?? set.durationSec,
  distanceMeters: suggestion.distanceMeters ?? set.distanceMeters,
});
