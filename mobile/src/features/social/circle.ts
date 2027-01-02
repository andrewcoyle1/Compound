/** The user, the people they follow, and how everyone's week is going (`circle_week.dart`, `circle_state.dart`, `people.dart`). */
import { weekStartOf, weeklySessionGoal } from '@maths';

import { addDays, dayKeyOf } from '@/day';
import { isFinishedWorkout, sessionVolumeKg } from '@/features/workout/stats';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

import { firstName, fullName } from './profile';

/** What the button beside a person offers. `requested` waits on the owner of a private profile. */
export type FollowState = 'follow' | 'following' | 'requested';

/** Following wins, so a request the owner has accepted reads as following as soon as the profile says so. */
export const followState = ({ followingIds = [] }: User, requested: readonly string[], userId: string): FollowState =>
  followingIds.includes(userId) ? 'following' : requested.includes(userId) ? 'requested' : 'follow';

export const hasBlocked = ({ blockedUserIds = [] }: User, userId: string) => blockedUserIds.includes(userId);

/** Whom the user can invite or send something to: people they follow who follow them back. */
export const mutuals = (me: User, following: readonly User[]) =>
  following.filter((person) => person.userId !== me.userId && !hasBlocked(me, person.userId) && person.followingIds?.includes(me.userId));

/** The name the circle shows: the one they chose to be shown, else their first, else what there is. */
export const commonName = (user: User) => user.displayName || firstName(user) || fullName(user);
const sortName = (user: User) => (commonName(user) ?? '').toLowerCase();
const byName = (a: User, b: User) => (sortName(a) < sortName(b) ? -1 : sortName(a) > sortName(b) ? 1 : 0);

export type Week = { today: string; firstWeekday: number };

/** How many workouts each person finished in the week of `day`, and the volume lifted in them. */
function weekTotals(sessions: readonly WorkoutSession[], day: string, firstWeekday: number) {
  const week = weekStartOf(day, firstWeekday);
  const totals = new Map<string, { sessions: number; volumeKg: number }>();
  for (const session of sessions) {
    if (!isFinishedWorkout(session) || weekStartOf(dayKeyOf(session.dateCreated), firstWeekday) !== week) continue;
    const total = totals.get(session.authorId) ?? { sessions: 0, volumeKg: 0 };
    totals.set(session.authorId, { sessions: total.sessions + 1, volumeKg: total.volumeKg + sessionVolumeKg(session) });
  }
  return totals;
}

export type Member = {
  user: User;
  isMe: boolean;
  trainedToday: boolean;
  canNudge: boolean;
  sessions: number;
  goal: number;
  /** On the week's last day only, what the user is still short of their own goal. */
  toGo?: number;
};

/** The faces: those who have trained today first, then by name. Nobody when the user follows no one, as they would be alone. */
export function circleMembers(me: User, following: readonly User[], sessions: readonly WorkoutSession[], nudged: readonly string[], { today, firstWeekday }: Week): Member[] {
  const others = following.filter(({ userId }) => userId !== me.userId && !hasBlocked(me, userId));
  if (others.length === 0) return [];
  const totals = weekTotals(sessions, today, firstWeekday);
  const trained = new Set(sessions.filter((session) => isFinishedWorkout(session) && dayKeyOf(session.dateCreated) === today).map(({ authorId }) => authorId));
  const isLastDay = weekStartOf(addDays(today, 1), firstWeekday) === addDays(today, 1);
  return [me, ...others]
    .map((user): Member => {
      const isMe = user.userId === me.userId;
      const trainedToday = trained.has(user.userId);
      const count = totals.get(user.userId)?.sessions ?? 0;
      const goal = weeklySessionGoal(user.weeklySessionGoal);
      return {
        user, isMe, trainedToday, goal, sessions: count,
        canNudge: !isMe && !trainedToday && !nudged.includes(user.userId),
        ...(isMe && isLastDay && count < goal ? { toGo: goal - count } : {}),
      };
    })
    .sort((a, b) => Number(b.trainedToday) - Number(a.trainedToday) || byName(a.user, b.user));
}

export type Standing = {
  user: User;
  sessions: number;
  goal: number;
  /** Shared by a tie. Undefined before the week's first workout: a place nobody has earned isn't shown. */
  place?: number;
};

/** The week's table: most workouts, then most volume, then by name. */
export function standings(users: readonly User[], sessions: readonly WorkoutSession[], { today, firstWeekday }: Week): Standing[] {
  const totals = weekTotals(sessions, today, firstWeekday);
  const rows = users.map((user) => ({ user, ...(totals.get(user.userId) ?? { sessions: 0, volumeKg: 0 }) }));
  return rows
    .sort((a, b) => b.sessions - a.sessions || b.volumeKg - a.volumeKg || byName(a.user, b.user))
    .map(({ user, sessions: count }) => ({
      user,
      sessions: count,
      goal: weeklySessionGoal(user.weeklySessionGoal),
      ...(count > 0 ? { place: 1 + rows.filter((other) => other.sessions > count).length } : {}),
    }));
}

/** Last week in the circle, on the first day of a week only. `me` is counted in the circle. */
export function lastWeek(me: User, following: readonly User[], sessions: readonly WorkoutSession[], { today, firstWeekday }: Week) {
  if (weekStartOf(today, firstWeekday) !== today) return undefined;
  const totals = weekTotals(sessions, addDays(today, -1), firstWeekday);
  const count = ({ userId }: User) => totals.get(userId)?.sessions ?? 0;
  const others = following.filter(({ userId }) => userId !== me.userId && !hasBlocked(me, userId));
  return { own: count(me), goal: weeklySessionGoal(me.weeklySessionGoal), circle: [me, ...others].reduce((total, user) => total + count(user), 0) };
}

export type FeedEntry = { session: WorkoutSession; author: User };

/** The finished workouts to show, newest first. One hidden after reports is shown only to its author. */
export function feed(me: User, following: readonly User[], sessions: readonly WorkoutSession[]): FeedEntry[] {
  const authors = new Map([...following.filter(({ userId }) => !hasBlocked(me, userId)), me].map((user) => [user.userId, user]));
  return sessions
    .filter((session) => isFinishedWorkout(session) && (!session.hidden || session.authorId === me.userId))
    .flatMap((session) => {
      const author = authors.get(session.authorId);
      return author ? { session, author } : [];
    })
    .sort((a, b) => b.session.dateCreated.getTime() - a.session.dateCreated.getTime());
}

/** Who has been nudged today, from what the device kept: one nudge a day each. */
export function nudgedToday(kept: string | undefined, today: string): string[] {
  try {
    const { dayKey, userIds } = JSON.parse(kept ?? '{}') as { dayKey?: unknown; userIds?: unknown };
    return dayKey === today && Array.isArray(userIds) ? userIds.filter((id) => typeof id === 'string') : [];
  } catch {
    return [];
  }
}
export const keepNudges = (today: string, userIds: readonly string[]) => JSON.stringify({ dayKey: today, userIds: [...userIds].sort() });

/** The card that offers an invite waits for the user's fifth workout with a set done. */
export const hasTrainedEnoughToInvite = (own: readonly WorkoutSession[]) =>
  own.filter(({ isRestDay, deletedAt, exercises }) => !isRestDay && !deletedAt && exercises.some(({ sets }) => sets.some(({ completedAt }) => completedAt))).length >= 5;
