import { ContentUnavailableView, List, Section } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, useWhileShown } from '@/data/LiveProvider';
import { nothing } from '@/data/live';
import { sources } from '@/data/sources';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { User } from '@/models/user';

import { hasBlocked } from './circle';
import { FollowRow } from './People';
import { useFollowing } from './usePeople';

type PeopleScreenProps = { list: 'followers' | 'following' | 'mutual'; userId: string };

const titles = { followers: 'socialFollowers', following: 'socialFollowing', mutual: 'socialPeopleYouBothFollowTitle' } as const;

/** Who follows a person, whom they follow, or whom the user and they both follow. */
export function PeopleScreen({ list, userId }: PeopleScreenProps) {
  const { profile } = useUserData();
  const social = useFollowing();
  const isMine = userId === profile.userId;
  const person = useWhileShown(sources.profile(userId));
  const ids = isMine ? profile.followingIds : person.status === 'ready' ? person.value?.followingIds : undefined;
  const shownIds = (ids ?? []).filter((id) => list === 'following' || profile.followingIds?.includes(id));
  const people = useWhileShown(list === 'followers' ? sources.followers(userId) : shownIds.length > 0 ? sources.people(shownIds) : nothing<User>('nobody'));
  // For the others, whom they follow has to be read first.
  const isWaiting = people.status === 'loading' || (list !== 'followers' && !isMine && person.status === 'loading');
  const failed = people.status === 'failed' ? people : list !== 'followers' && !isMine && person.status === 'failed' ? person : undefined;
  const shown = people.status === 'ready' ? people.value.filter((one) => !hasBlocked(profile, one.userId)) : [];
  return (
    <List modifiers={[navigationTitle(t(titles[list])), navigationBarTitleDisplayMode('inline'), scrollIndicators('hidden')]}>
      {failed ? (
        <LoadFailure title={t('peopleLoadFailed')} onRetry={failed.retry} />
      ) : isWaiting ? (
        <LoadingView />
      ) : shown.length === 0 ? (
        <ContentUnavailableView
          title={t(list === 'followers' ? 'socialNoFollowersTitle' : 'peopleNoFollowing')}
          systemImage={Symbol.friends}
          description={t('socialNoFollowersMessage')}
        />
      ) : (
        <Section>
          {shown.map((one) => (
            <FollowRow key={one.userId} person={one} social={social} />
          ))}
        </Section>
      )}
    </List>
  );
}
