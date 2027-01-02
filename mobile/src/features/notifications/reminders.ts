/** The notifications the app sets itself, and when each is due (`local_reminders.dart`). */
import type { MessageKey } from '@/l10n';
import type { PrivateUserSettings } from '@/models/user';

/** A name for good: a repeating one under a name no longer known here could never be withdrawn. */
export type ReminderKind = 'comeBack1' | 'comeBack3' | 'comeBack5' | 'breakfast' | 'lunch' | 'dinner' | 'restOver' | 'idleWorkout';
export type Reminder = {
  kind: ReminderKind;
  /** Once, or every day at a time on the device's clock. */
  when: { at: Date } | { hour: number; minute: number };
  title: MessageKey;
  body: string | { key: MessageKey };
  /** `passive` waits without lighting the screen, and `timeSensitive` breaks through a Focus. */
  level?: 'passive' | 'timeSensitive';
  isSilent?: boolean;
  /** Where a tap goes, as a push says it. */
  data?: Record<string, string>;
};

const day = 24 * 60 * 60 * 1000;

/** One, three and five days after the app was last open. */
export const comeBackReminders = (now: Date): Reminder[] =>
  ([1, 3, 5] as const).map((days) => ({
    kind: `comeBack${days}`,
    when: { at: new Date(now.getTime() + days * day) },
    title: `notifComeBack${days}Title`,
    body: { key: `notifComeBack${days}Body` },
  }));

const meals = [
  ['breakfast', 8, 0, 'notifBreakfastTitle', 'notifBreakfastBody'],
  ['lunch', 12, 30, 'notifLunchTitle', 'notifLunchBody'],
  ['dinner', 18, 30, 'notifDinnerTitle', 'notifDinnerBody'],
] as const;
export const mealReminders = (): Reminder[] =>
  meals.map(([kind, hour, minute, title, body]) => ({ kind, when: { hour, minute }, title, body: { key: body }, level: 'passive', data: { tab: 'nutrition' } }));

export const habitKinds: readonly ReminderKind[] = ['comeBack1', 'comeBack3', 'comeBack5', 'breakfast', 'lunch', 'dinner'];

/** What a switch that was never touched reads as. */
export const switchDefaults = {
  socialPushLikes: true, socialPushComments: true, socialPushMentions: true, socialPushFollows: true, socialPushNudges: true, socialPushShares: true, socialPushChallenges: true,
  socialPushStreakReminder: false, socialPushWeeklyDigest: false, pushComeBackReminders: true, pushMealReminders: false,
} as const satisfies Partial<Record<keyof PrivateUserSettings, boolean>>;
export type PushSwitch = keyof typeof switchDefaults;
export const isOn = (settings: PrivateUserSettings | undefined, key: PushSwitch) => settings?.[key] ?? switchDefaults[key];

/** The streak reminder's hour, as `functions/lib.js` takes it to be. */
export const defaultReminderHour = 19;

/** The reminders the user's settings ask for. */
export const habitReminders = (settings: PrivateUserSettings | undefined, now: Date): Reminder[] => [
  ...(isOn(settings, 'pushComeBackReminders') ? comeBackReminders(now) : []),
  ...(isOn(settings, 'pushMealReminders') ? mealReminders() : []),
];

export const restOver = (at: Date, next: string | undefined, hasSound: boolean): Reminder => ({
  kind: 'restOver', when: { at }, title: 'notifRestOverTitle', body: next ?? '', level: 'timeSensitive', isSilent: !hasSound,
});

/** "Still training?", an hour after the last set. */
export const idleWorkout = (lastSetAt: Date): Reminder => ({
  kind: 'idleWorkout', when: { at: new Date(lastSetAt.getTime() + 60 * 60 * 1000) }, title: 'notifIdleTitle', body: { key: 'notifIdleBody' }, data: { deep_link: 'compound://workout' },
});

/** What `functions/lib.js` sends for what others do, which the app shows itself. */
const social = new Set(['like', 'comment', 'mention', 'follow', 'followAccepted', 'follow_request', 'nudge', 'share', 'challenge_complete', 'challenge_added']);

/** How one shows while the app is in front. The end of a rest makes its own sound and haptic. */
export function shownInFront({ kind, type }: { kind?: string; type?: unknown }): 'none' | 'list' | 'banner' {
  if (kind === 'restOver') return 'none';
  return typeof type === 'string' && social.has(type) ? 'list' : 'banner';
}

export type Offer = 'meal' | 'streak';
const offered = { meal: 'pushMealReminders', streak: 'socialPushStreakReminder' } as const;

/** Each is offered once, where it starts to matter: unanswered on any device, and not yet shown on this one. One week's streak is only this week's goal. */
export const shouldOffer = (offer: Offer, { settings, wasShown, weeks = 0 }: { settings: PrivateUserSettings | undefined; wasShown: boolean; weeks?: number }) =>
  !wasShown && settings?.[offered[offer]] === undefined && (offer === 'meal' || weeks >= 2);
export const offerSwitch = (offer: Offer): PushSwitch => offered[offer];
