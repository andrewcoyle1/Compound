import { Button, Divider, Menu, ToolbarItem } from '@expo/ui/swift-ui';
import { labelStyle } from '@expo/ui/swift-ui/modifiers';

import { track } from '@/data/analytics';
import { useUserData } from '@/data/LiveProvider';
import { firstWeekday } from '@/day';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

import { type ShareFormat, webLink, workoutCard } from './shareCard';
import { copyLink, useShareCard } from './useShareCard';

/** `author` is missing until they are read. `history` is what tells a record. */
type SharedWorkout = { session: WorkoutSession; author?: User; history: readonly WorkoutSession[] };

/** A finished workout as a picture, for a story or a square post. */
export function ShareImageItems({ session, author, history }: SharedWorkout) {
  const { profile } = useUserData();
  const shareCard = useShareCard(t('shareImageFailed'));
  const share = (shape: ShareFormat) =>
    void shareCard(workoutCard({ session, author, history, distanceUnit: profile.submittedDistanceUnitPreference ?? 'kilometers', firstWeekday: firstWeekday() }, shape));
  return (
    <>
      <Button label={t('shareImageStory')} systemImage={Symbol.story} onPress={() => share('story')} />
      <Button label={t('shareImageSquare')} systemImage={Symbol.squarePost} onPress={() => share('square')} />
    </>
  );
}

/** The share button over a finished workout. */
export function ShareWorkoutItem(workout: SharedWorkout) {
  const link = webLink(workout.session, workout.author);
  if (!workout.session.endedAt) return null;
  return (
    <ToolbarItem placement="topBarTrailing">
      <Menu label={t('shareWorkout')} systemImage={Symbol.share} modifiers={[labelStyle('iconOnly')]}>
        <ShareImageItems {...workout} />
        {link ? (
          <>
            <Divider />
            <Button label={t('copyLink')} systemImage={Symbol.link} onPress={() => void copyLink(link).then(() => track('WorkoutSessionDetailView_CopyLink'))} />
          </>
        ) : null}
      </Menu>
    </ToolbarItem>
  );
}
