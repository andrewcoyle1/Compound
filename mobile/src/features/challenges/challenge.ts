/** Challenges: train a number of times before a date, with friends (`challenge_standings.dart`, `create_challenge_cubit.dart`). */
import type { Change } from '@/data/changes';
import { type MemberProgress, paths } from '@/data/sources';
import { taking } from '@/data/store';
import { commonName, hasBlocked } from '@/features/social/circle';
import { type Challenge, challenge as challengeModel } from '@/models/social';
import type { User } from '@/models/user';

export const challengeDays = [7, 14, 30] as const;
export const longestTitle = 60;
export const mostSessions = 100;

export type ChallengeStanding = {
  userId: string;
  /** Missing for a member who can't be named. */
  user?: User;
  sessions: number;
  isComplete: boolean;
  /** Shared by a tie, and missing until they have trained. */
  place?: number;
};

/** Every member, most sessions first, then by name. */
export function challengeStandings({ id, memberIds, targetSessions }: Challenge, progress: readonly MemberProgress[], people: readonly User[]): ChallengeStanding[] {
  const counts = new Map(progress.filter(({ challengeId }) => challengeId === id).map(({ memberId, sessions }) => [memberId, sessions]));
  const rows = memberIds.map((userId) => ({ userId, user: people.find((one) => one.userId === userId), sessions: counts.get(userId) ?? 0 }));
  const nameOf = ({ user }: { user?: User }) => ((user && commonName(user)) ?? '\uffff').toLowerCase();
  return rows
    .sort((a, b) => b.sessions - a.sessions || (nameOf(a) < nameOf(b) ? -1 : nameOf(a) > nameOf(b) ? 1 : 0))
    .map(({ userId, user, sessions }) => ({
      userId, sessions,
      ...(user ? { user } : {}),
      isComplete: sessions >= targetSessions,
      ...(sessions > 0 ? { place: 1 + rows.filter((other) => other.sessions > sessions).length } : {}),
    }));
}

/** Whole days left, counting today; none once it is over. */
export function daysLeft({ endsAt }: Challenge, now: Date): number {
  if (now >= endsAt) return 0;
  const midnight = (date: Date) => Date.UTC(date.getFullYear(), date.getMonth(), date.getDate());
  return Math.max(1, (midnight(endsAt) - midnight(now)) / 86_400_000);
}

/** Those still going, the first to end first. */
export const runningChallenges = (challenges: readonly Challenge[], now: Date) => challenges.filter(({ endsAt }) => endsAt > now).sort((a, b) => a.endsAt.getTime() - b.endsAt.getTime());

/** Whom the user can invite: people they follow who follow them back. */
export const mutuals = (me: User, following: readonly User[]) =>
  following.filter((person) => person.userId !== me.userId && !hasBlocked(me, person.userId) && person.followingIds?.includes(me.userId));

export type ChallengeForm = { title: string; targetSessions: number; days: (typeof challengeDays)[number]; memberIds: readonly string[] };

/** With one person to invite there is no choice to make, so it is made. */
export const newChallengeForm = (candidates: readonly User[]): ChallengeForm => ({ title: '', targetSessions: 8, days: 14, memberIds: candidates.length === 1 ? [candidates[0]!.userId] : [] });

export const isTitleTooLong = ({ title }: ChallengeForm) => [...title.trim()].length > longestTitle;
export const canCreate = (form: ChallengeForm) => form.title.trim() !== '' && !isTitleTooLong(form) && form.memberIds.length > 0;

/** Starts now, and ends at the same time of day `days` later. */
export function creating({ title, targetSessions, days, memberIds }: ChallengeForm, { uid, id, now }: { uid: string; id: string; now: Date }): Change {
  const endsAt = new Date(now);
  endsAt.setDate(endsAt.getDate() + days);
  return {
    path: paths.challenge(id),
    stored: challengeModel.encode({
      id, ownerId: uid, title: title.trim(), targetSessions, startsAt: now, endsAt, memberIds: [uid, ...memberIds.filter((member) => member !== uid)], dateCreated: now,
    }),
  };
}

export const leaving = ({ id }: Challenge, uid: string): Change => ({ path: paths.challenge(id), stored: { [challengeModel.keys.memberIds]: taking(uid) }, isUpdate: true });
