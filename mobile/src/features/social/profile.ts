/** A person's name, picture and training as a profile shows them (`social_rules.dart`, `profile_summary.dart`). */
import { weekStartOf } from '@maths';

import { addDays, dayKeyOf, startOfDay } from '@/day';
import { activeSeconds, sessionVolumeKg } from '@/features/workout/stats';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

/** The name the user typed, else their account's. */
export const firstName = (user: User) => user.submittedFirstName || user.firstName || undefined;
export const fullName = (user: User) => [firstName(user), user.submittedLastName || user.lastName].filter(Boolean).join(' ') || undefined;

export const profilePicture = ({ submittedProfileImage, photoUrl }: User) => submittedProfileImage || photoUrl || undefined;

/** The weeks the consistency chart shows. */
const consistencyWeeks = 12;

/** What `finished` workouts, newest first, come to: this week's figures and how many there were on each day trained. */
export function trainingSummary(finished: readonly WorkoutSession[], now: Date, firstWeekday: number) {
  const today = dayKeyOf(now);
  const weekStart = weekStartOf(today, firstWeekday);
  const from = addDays(weekStart, -7 * (consistencyWeeks - 1));
  const thisWeek = finished.filter(({ dateCreated }) => dayKeyOf(dateCreated) >= weekStart);
  const perDay = new Map<string, number>();
  for (const { dateCreated } of finished) {
    const day = dayKeyOf(dateCreated);
    if (day >= from && day <= today) perDay.set(day, (perDay.get(day) ?? 0) + 1);
  }
  return {
    workouts: thisWeek.length,
    seconds: thisWeek.reduce((total, session) => total + (activeSeconds(session) ?? 0), 0),
    volumeKg: thisWeek.reduce((total, session) => total + sessionVolumeKg(session), 0),
    trainingDays: [...perDay].map(([day, value]) => ({ at: startOfDay(day), value })).sort((a, b) => a.at.getTime() - b.at.getTime()),
  };
}

/**
 * The streak of weeks someone's latest workout was saved with, while it can still be going: that workout was
 * this week or last. `finished` is newest first.
 */
export function currentStreak([latest]: readonly WorkoutSession[], now: Date, firstWeekday: number): number | undefined {
  const weeks = latest?.weekStreakCount ?? 0;
  if (!latest || weeks < 2) return undefined;
  return dayKeyOf(latest.dateCreated) >= addDays(weekStartOf(dayKeyOf(now), firstWeekday), -7) ? weeks : undefined;
}
