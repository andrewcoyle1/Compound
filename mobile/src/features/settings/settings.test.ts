import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import { exerciseLibrary } from '@/features/library/exercises';
import type { ExerciseSettings, WorkoutSettings } from '@/models/training';

import { type SettingsDocument, analytics, foodLog, settingsWrite, strategy, workout } from './documents';
import {
  addsWeightAtCeiling, amrapCeiling, canHide, endHours, exerciseTimers, including, intraSetRest, restFor, showingAll, startHours, toggled, unitsOf, withSection,
} from './rules';

const uid = 'me';
const defaults: WorkoutSettings = { ...workout.defaults, authorId: uid };

it.each([
  ['analytics', analytics],
  ['food log', foodLog],
  ['strategy', strategy],
  ['workout', workout],
] as [string, SettingsDocument<any>][])('writes a whole %s document the first time, so every client can read it', async (_name, document) => {
  const store = memoryStore();
  await store.merge(document.path(uid), settingsWrite(document, uid, undefined, {}));
  expect(document.model.decode(store.documents.get(document.path(uid))!)).toEqual({ ...document.defaults, authorId: uid });
});

it('then writes only what changed, and removes what was cleared', () => {
  expect(settingsWrite(workout, uid, defaults, { keepAlive: false })).toEqual({ keep_alive: false });
  expect(settingsWrite(workout, uid, { ...defaults, supersetTransitionRestSeconds: 15 }, { supersetTransitionRestSeconds: undefined })).toEqual({
    superset_transition_rest_seconds: removed,
  });
  expect(settingsWrite(workout, uid, defaults, { restDurationsByExerciseType: {} })).toEqual({ rest_durations_by_exercise_type: {} });
});

it('keeps one section of the Progress tab, and leaves alone one it doesn’t know', () => {
  const settings = (...hiddenSectionIds: string[]) => ({ id: 'analytics_settings', authorId: uid, hiddenSectionIds });
  const allButHabits = settings('insights_and_analytics', 'nutrition', 'body_metrics', 'muscle_groups', 'exercises', 'from_later');
  expect(canHide('habits', settings())).toBe(true);
  expect(canHide('habits', allButHabits)).toBe(false);
  expect(canHide('nutrition', allButHabits)).toBe(true);
  expect(withSection('habits', false, settings('nutrition'))).toEqual(['nutrition', 'habits']);
  expect(withSection('nutrition', true, settings('nutrition', 'from_later'))).toEqual(['from_later']);
  expect(showingAll(allButHabits)).toEqual(['from_later']);
});

it('never lets the food log end before it starts', () => {
  expect(startHours(9)).toEqual([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
  expect(endHours(21)).toEqual([21, 22, 23]);
  expect(toggled(['g', 'oz'], 'g')).toEqual(['oz']);
  expect(toggled(['g'], 'ml')).toEqual(['g', 'ml']);
});

it('shows metric units until some are chosen', () => {
  expect(unitsOf({ userId: uid, didCompleteOnboarding: true, submittedWeightUnitPreference: 'pounds' })).toEqual({
    submittedWeightUnitPreference: 'pounds',
    submittedLengthUnitPreference: 'centimeters',
    submittedDistanceUnitPreference: 'kilometers',
  });
});

it('reads the target that adds weight, and the older builds’ never', () => {
  // As Firestore gives back the largest 64-bit integer.
  const never = { ...defaults, amrapAddsWeightAtTarget: 9223372036854775807 };
  expect([amrapCeiling(defaults), addsWeightAtCeiling(defaults)]).toEqual([12, true]);
  expect([amrapCeiling(never), addsWeightAtCeiling(never)]).toEqual([12, false]);
  expect(addsWeightAtCeiling({ ...never, amrapAddsWeight: true })).toBe(true);
  expect(amrapCeiling({ ...defaults, amrapAddsWeightAtTarget: 15 })).toBe(15);
});

it('reads each rest from the user’s own, then its default', () => {
  expect(['myo', 'restPause', 'cluster'].map((kind) => intraSetRest(kind as 'myo', defaults))).toEqual([15, 20, 15]);
  expect(intraSetRest('myo', { ...defaults, intraSetRestSeconds: 25 })).toBe(25);
  expect(restFor('compoundLower', defaults)).toBe(120);
  expect(restFor('core', { ...defaults, restDurationsByExerciseType: { core: 0 } })).toBe(0);
  expect(including([10, 15, 20], 25)).toEqual([10, 15, 20, 25]);
});

it('lists the exercises with a rest of their own by name', () => {
  const timer = (id: string, restDurationOverride?: number): ExerciseSettings => ({ id, authorId: uid, restDurationOverride });
  const library = exerciseLibrary([]);
  const found = exerciseTimers([timer('system-barbell-squat', 200), timer('system-barbell-bench-press', 100), timer('gone', 60), timer(library[0]!.id)], library);
  expect(found.map(({ seconds }) => seconds)).toEqual([100, 200]);
});
