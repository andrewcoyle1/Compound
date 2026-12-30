import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { memoryDeviceStore } from '@/data/deviceStore';
import { mealDrafts } from '@/features/nutrition/mealDraft';
import { keptWorkouts, unitPreference } from '@/features/workout/keptWorkout';
import type { Stored } from '@/models/codec';
import { mealLog } from '@/models/nutrition';
import { fromTagged } from '@/models/tagged';
import { workoutSession } from '@/models/training';

import { type LeftBehind, takeOver } from './olderApp';

jest.mock('expo-sqlite/kv-store', () => ({}));

const fixture = (model: string) => JSON.parse(readFileSync(join(__dirname, '../../../contracts/firestore', model, 'full.json'), 'utf8')) as Stored;
const session = fixture('workout_session');
const { authorId: uid, id } = workoutSession.decode(fromTagged(session) as Stored);
const at = (iso: string) => ({ $timestamp: iso });
/** As `ActiveSessionState.toJson` writes it. */
const workout = {
  version: 1,
  session,
  card_exercise_id: 'card',
  rest_end: at('2026-12-27T10:02:00.000Z'),
  rest_started_at: at('2026-12-27T10:00:00.000Z'),
  paused_seconds: 12.5,
  custom_rest_seconds: { a: 90 },
  progression_baseline: { a: { weight_kg: 60, reps: 8 }, b: {} },
  acknowledged_note_template_ids: ['bench'],
  last_seen_set_completion: at('2026-12-27T10:00:00.000Z'),
};
const nothing: LeftBehind = { preferences: {}, strava: {} };

function tookOver(left: Partial<LeftBehind>, device = memoryDeviceStore()) {
  const report = jest.fn();
  const isFirst = takeOver(() => ({ ...nothing, ...left }), device, report);
  return { device, report, isFirst, workouts: keptWorkouts(device, report) };
}

it('carries on with the workout under way', () => {
  const { workouts, report } = tookOver({ workout: JSON.stringify(workout) });
  expect(workouts.read(uid)).toMatchObject({
    session: workoutSession.decode(fromTagged(session) as Stored),
    cardId: 'card',
    restEndsAt: Date.UTC(2026, 11, 27, 10, 2),
    restStartedAt: Date.UTC(2026, 11, 27, 10),
    pausedSeconds: 12.5,
    customRests: { a: 90 },
    baseline: { a: { weightKg: 60, reps: 8 }, b: {} },
    acknowledged: ['bench'],
    lastSeen: Date.UTC(2026, 11, 27, 10),
  });
  expect(report).not.toHaveBeenCalled();
});

it('waits for the server to have a finished workout, and offers a refused one again', () => {
  const finished = tookOver({ workout: JSON.stringify({ ...workout, saved: 'awaitingServer' }) }).workouts;
  expect([finished.read(uid), finished.finished(uid).map(({ session }) => session.id)]).toEqual([undefined, [id]]);
  expect(tookOver({ workout: JSON.stringify({ ...workout, saved: 'refused' }) }).workouts.read(uid)?.wasRefused).toBe(true);
});

it('keeps what was chosen, hidden and half logged, and none of a library’s', () => {
  const meal = fixture('meal_log');
  const { authorId } = mealLog.decode(fromTagged(meal) as Stored);
  const { device } = tookOver({
    preferences: {
      hasDismissedUsernameBanner: true,
      'dismissedTargetProposalKcal.me': 2450.5,
      today_day_complete_me: '2026-12-27',
      exercise_unit_preference_me_bench: JSON.stringify({ exerciseModelId: 'bench', weightUnit: 'pounds', distanceUnit: 'miles', weightUnitIsChosen: true }),
      [`draft_meal_log_${authorId}`]: JSON.stringify(meal),
      FIRAAppCheckDebugToken: 'secret',
    },
  });
  expect(['hasDismissedUsernameBanner', 'dismissedTargetProposalKcal.me', 'today_day_complete_me', 'FIRAAppCheckDebugToken'].map(device.get)).toEqual(['true', '2450.5', '2026-12-27', undefined]);
  expect(unitPreference(device, 'me', 'bench', { weightUnit: 'kilograms', isChosen: false, distanceUnit: 'meters' })).toEqual({ weightUnit: 'pounds', isChosen: true, distanceUnit: 'miles' });
  expect(mealDrafts(device).read(authorId)).toEqual(mealLog.decode(fromTagged(meal) as Stored));
});

it('keeps the workouts waiting for Strava', () => {
  const { device } = tookOver({ strava: { 'strava_a%20b.json': JSON.stringify({ athlete: { id: 7, firstname: 'Ana' }, pending_session_ids: ['w1'], offer_answered: true }), 'strava_c.json.tmp': '{' } });
  expect(JSON.parse(device.get('strava_a b') ?? '')).toEqual({ athlete: { id: 7, firstname: 'Ana' }, pending: ['w1'], hasAnswered: true });
});

it('happens once, over nothing this app has kept', () => {
  const device = memoryDeviceStore();
  device.set('today_day_complete_me', 'here');
  expect(tookOver({ preferences: { today_day_complete_me: 'there' } }, device).isFirst).toBe(true);
  expect(tookOver({ workout: JSON.stringify(workout) }, device).isFirst).toBe(false);
  expect([device.get('today_day_complete_me'), keptWorkouts(device).read(uid)]).toEqual(['here', undefined]);
});

it('loses nothing else to a file it can’t read', () => {
  const { device, report } = tookOver({ workout: '{"version":2}', strava: { 'strava_x.json': 'no' }, preferences: { today_day_complete_me: 'x' } });
  expect([device.get('today_day_complete_me'), report.mock.calls.length]).toEqual(['x', 2]);
});
