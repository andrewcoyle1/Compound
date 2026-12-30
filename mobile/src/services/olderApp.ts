/**
 * What the Flutter app kept on this device, taken over the first time this app opens in its place. Both have the
 * same bundle id, so what it left is still there. Firebase finds its own: who is signed in, and the changes not yet sent.
 */
import { requireOptionalNativeModule } from 'expo';

import { type DeviceStore, deviceStore } from '@/data/deviceStore';
import { type ReportError, reportError } from '@/data/store';
import { keptWorkouts } from '@/features/workout/keptWorkout';
import type { Tracker } from '@/features/workout/model';
import type { StravaState } from '@/features/strava/account';
import type { Stored } from '@/models/codec';
import { fromTagged } from '@/models/tagged';
import { workoutSession } from '@/models/training';

export type LeftBehind = {
  /** `UserDefaults`, where the Flutter app's `device_store` is. */
  preferences: Record<string, unknown>;
  /** `active_workout_session.json`. */
  workout?: string;
  /** The files in `strava/`, by name. */
  strava: Record<string, string>;
};

const doneKey = 'took_over_from_older_app';

/** This app keeps these under the same names. The rest is the system's, or a library's. */
const isOurs = (key: string) =>
  [
    'hasDismissedUsernameBanner', 'circleWeeklySummaryDismissedWeekId', 'review_prompt_invite_card_dismissed', 'nudged_user_ids_today', 'last_ratings_request_date',
    'hasShownReminderOffer_meal_reminders', 'hasShownReminderOffer_streak_reminder',
  ].includes(key) || ['today_day_complete_', 'today_weekly_review_opened_', 'today_starter_dismissed_', 'dismissedTargetProposalKcal.', 'exercise_unit_preference_'].some((start) => key.startsWith(start));
const isDraft = (key: string) => key.startsWith('draft_meal_log_');

/** Answers whether this was the first time. What is here already stays, and so does what was left. */
export function takeOver(readLeftBehind: () => LeftBehind | undefined, device: DeviceStore, report: ReportError): boolean {
  if (device.get(doneKey)) return false;
  const attempt = (what: string, work: () => void) => {
    try {
      work();
    } catch (error) {
      report(`Could not take over ${what} from the older app`, error);
    }
  };
  const keep = (key: string, value: string) => device.get(key) === undefined && device.set(key, value);

  attempt('what was kept', () => {
    const left = readLeftBehind();
    if (!left) return;
    for (const [key, value] of Object.entries(left.preferences)) {
      if (isOurs(key)) keep(key, String(value));
      else if (isDraft(key)) attempt('a meal', () => keep(key, JSON.stringify(fromTagged(JSON.parse(String(value))))));
    }
    for (const [name, json] of Object.entries(left.strava)) {
      const uid = /^strava_(.+)\.json$/.exec(name)?.[1];
      if (uid) attempt('Strava', () => keep(`strava_${decodeURIComponent(uid)}`, JSON.stringify(stravaState(json))));
    }
    const { workout } = left;
    if (workout) attempt('the workout under way', () => keepWorkout(workout, device, report));
  });
  device.set(doneKey, 'true');
  return true;
}

function stravaState(json: string): StravaState {
  const { athlete, pending_session_ids: pending, offer_answered: hasAnswered } = JSON.parse(json) as { athlete?: StravaState['athlete']; pending_session_ids: string[]; offer_answered: boolean };
  return { athlete, pending, hasAnswered };
}

/** `ActiveSessionState.toJson` (`active_session_store.dart`). */
type FlutterWorkout = {
  version: number;
  session: Stored;
  card_exercise_id?: string;
  rest_end?: Date;
  rest_started_at?: Date;
  paused_at?: Date;
  paused_seconds: number;
  custom_rest_seconds: Record<string, number>;
  progression_baseline: Record<string, { weight_kg?: number; reps?: number }>;
  acknowledged_note_template_ids: string[];
  last_seen_set_completion?: Date;
  /** For one finished: whether the server is still to have it, or refused it. */
  saved?: 'awaitingServer' | 'refused';
};

function keepWorkout(json: string, device: DeviceStore, report: ReportError) {
  const left = fromTagged(JSON.parse(json)) as FlutterWorkout;
  if (left.version !== 1) throw new Error(`Unknown version ${left.version}`);
  const tracker: Tracker = {
    session: workoutSession.decode(left.session),
    cardId: left.card_exercise_id,
    restEndsAt: left.rest_end?.getTime(),
    restStartedAt: left.rest_started_at?.getTime(),
    pausedAt: left.paused_at?.getTime(),
    pausedSeconds: left.paused_seconds,
    customRests: left.custom_rest_seconds,
    baseline: Object.fromEntries(Object.entries(left.progression_baseline).map(([id, { weight_kg: weightKg, reps }]) => [id, { weightKg, reps }])),
    acknowledged: left.acknowledged_note_template_ids,
    lastSeen: left.last_seen_set_completion?.getTime(),
    wasRefused: left.saved === 'refused' || undefined,
  };
  const kept = keptWorkouts(device, report);
  const uid = tracker.session.authorId;
  if (left.saved === 'awaitingServer') kept.addFinished(uid, tracker);
  else if (!kept.read(uid)) kept.keep(uid, tracker);
}

type NativeCompanion = { leftBehind(): { preferences: string; workout?: string; strava: Record<string, string> } };

/** Before anything reads the device store. */
export const takeOverFromOlderApp = (): boolean =>
  takeOver(
    () => {
      const left = requireOptionalNativeModule<NativeCompanion>('CompoundCompanion')?.leftBehind();
      return left && { preferences: JSON.parse(left.preferences) as Record<string, unknown>, workout: left.workout, strava: left.strava };
    },
    deviceStore,
    reportError,
  );
