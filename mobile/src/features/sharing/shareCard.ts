/** What the picture of a finished workout or week says, and a workout's web page (`share_card_content.dart`, `session_web_link.dart`). */
import { startOfDay } from '@/day';
import { streakText, weeklyWorkoutNumber, weeklyWorkoutText } from '@/features/history/describe';
import { firstName, profilePicture } from '@/features/social/profile';
import { type WeeklyReview, takeaway } from '@/features/today/weeklyReview';
import { activeSeconds, personalRecords, recordText, sessionSetCount, sessionVolumeKg, sessionWeightUnit } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, locale, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

export type ShareFormat = 'story' | 'square';
export type ShareCard = {
  isStory: boolean;
  name?: string;
  avatarUrl?: string;
  title: string;
  date: string;
  takeaway?: string;
  stats: { label: string; value: string }[];
  highlights: { text: string; symbol: string; tint: 'yellow' | 'orange' | 'blue' }[];
};

const record = (text: string) => ({ text, symbol: 'trophy.fill', tint: 'yellow' }) as const;

/** "1h 5m", or "45m" under an hour. */
function length(seconds: number) {
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  return hours > 0 ? t('shareCardHoursMinutes', { hours, minutes }) : t('shareCardMinutes', { minutes });
}

type Shared = { session: WorkoutSession; author?: User; history: readonly WorkoutSession[]; distanceUnit: format.DistanceUnit; firstWeekday: number };

/** Its author is on it by first name and picture only. */
export function workoutCard({ session, author, history, distanceUnit, firstWeekday }: Shared, shape: ShareFormat): ShareCard {
  const isStory = shape === 'story';
  const seconds = activeSeconds(session);
  const volume = sessionVolumeKg(session);
  const sets = sessionSetCount(session);
  const streak = streakText(session);
  const weekly = weeklyWorkoutText(weeklyWorkoutNumber(session, history, firstWeekday));
  return {
    isStory,
    name: author && firstName(author),
    avatarUrl: author && profilePicture(author),
    title: session.name,
    date: session.dateCreated.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' }),
    stats: [
      ...(seconds === undefined ? [] : [{ label: t('statDuration'), value: length(seconds) }]),
      ...(volume > 0 ? [{ label: t('statVolume'), value: format.weight(volume, sessionWeightUnit(session), 0) }] : []),
      { label: t('shareCardSets', { count: sets }), value: formatNumber(sets) },
    ],
    highlights: [
      // The square has less room.
      ...personalRecords(session, history).slice(0, isStory ? 3 : 2).map((one) => record(t('shareCardRecord', { record: `${one.exerciseName} ${recordText(one, distanceUnit)}` }))),
      ...(streak ? [{ text: streak, symbol: 'flame.fill', tint: 'orange' as const }] : []),
      ...(weekly ? [{ text: weekly, symbol: 'calendar', tint: 'blue' as const }] : []),
    ],
  };
}

/** Training only: no name, weight or eating. */
export const weekCard = (review: WeeklyReview, isOver: boolean, distanceUnit: format.DistanceUnit): ShareCard => ({
  isStory: true,
  title: t('weeklyReviewTitle'),
  date: `${format.dayMonth(startOfDay(review.weekStart))} – ${format.dayMonth(startOfDay(review.lastDay))}`,
  takeaway: takeaway(review, isOver),
  stats: [
    { label: t('weeklyReviewSessions'), value: t('weeklyReviewOfGoal', { sessions: review.sessionCount, goal: review.goal }) },
    { label: t('statVolume'), value: format.weight(review.volumeKg, review.volumeUnit, 0) },
    { label: t('weeklyReviewCardPrs'), value: formatNumber(review.personalRecords.length) },
  ],
  highlights: review.personalRecords.slice(0, 3).map((one) => record(`${one.exerciseName} ${recordText(one, distanceUnit)}`)),
});

/** The pages are served by the Firebase project the app talks to, which is only ever the development one (`services/firebase.ts`). */
const pages = 'https://compound-development.web.app/s';

/** A finished workout's page; nothing where there is none, as for a private account. */
export const webLink = ({ id, authorId, endedAt, deletedAt, hidden }: WorkoutSession, author: User | undefined) =>
  author && !author.isPrivate && endedAt && !deletedAt && !hidden ? `${pages}/${encodeURIComponent(authorId)}/${encodeURIComponent(id)}` : undefined;

/** The workout a page's address leads to. */
export function readWebLink(url: string): { authorId: string; sessionId: string } | undefined {
  const [path = ''] = url.split(/[?#]/);
  if (!path.toLowerCase().startsWith(`${pages}/`)) return undefined;
  const [authorId, sessionId, ...rest] = path.slice(pages.length).split('/').filter(Boolean);
  if (!authorId || !sessionId || rest.length > 0) return undefined;
  try {
    return { authorId: decodeURIComponent(authorId), sessionId: decodeURIComponent(sessionId) };
  } catch {
    return undefined;
  }
}
