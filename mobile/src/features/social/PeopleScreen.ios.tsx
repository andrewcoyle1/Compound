import { Button, ContentUnavailableView, ContextMenu, List, Section, SwipeActions } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, tint } from '@expo/ui/swift-ui/modifiers';


import { confirmed } from '@/confirm';
import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, useWhileShown } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { nothing } from '@/data/live';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import type { User } from '@/models/user';
import { tellFailure } from '@/tellFailure';

import { hasBlocked } from './circle';
import { FollowRow } from './People';
import { fullName } from './profile';
import { useFollowing } from './usePeople';

type PeopleScreenProps = { list: 'followers' | 'following' | 'mutual'; userId: string };

const titles = { followers: 'socialFollowers', following: 'socialFollowing', mutual: 'socialPeopleYouBothFollowTitle' } as const;

/** Who follows a person, whom they follow, or whom the user and they both follow. */
export function PeopleScreen({ list, userId }: PeopleScreenProps) {
  const { profile } = useUserData();
  const social = useFollowing();
  const isMine = userId === profile.userId;
  const person = useWhileShown(sources.publicProfile(userId));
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
            <PersonInList key={one.userId} person={one} social={social} canRemove={isMine && list === 'followers'} />
          ))}
        </Section>
      )}
    </List>
  );
}

/** Someone who follows the user can be made to stop, by a swipe. Only the server can change their profile, so it needs a connection. */
function PersonInList({ person, social, canRemove }: { person: User; social: ReturnType<typeof useFollowing>; canRemove: boolean }) {
  const { callables } = useSession();
  const row = <FollowRow person={person} social={social} />;
  if (!canRemove) return row;
  const remove = async () => {
    if (!(await confirmed(t('socialRemoveFollowerTitle'), t('socialRemoveFollowerMessage', { name: fullName(person) ?? t('socialThisPerson') }), t('socialRemove')))) return;
    try {
      await callables.removeFollower(person.userId);
      track('FollowersListView_RemoveFollower_Success');
    } catch (error) {
      reportError('Could not remove a follower', error);
      tellFailure(t('socialRemoveFollowerFailed'), t('socialTryAgain'));
    }
  };
  return (
    <SwipeActions>
      <ContextMenu>
        <ContextMenu.Trigger>{row}</ContextMenu.Trigger>
        <ContextMenu.Items>
          <Button label={t('socialRemove')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
        </ContextMenu.Items>
      </ContextMenu>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        <Button label={t('socialRemove')} systemImage={Symbol.delete} onPress={() => void remove()} modifiers={[tint(Colors.danger)]} />
      </SwipeActions.Actions>
    </SwipeActions>
  );
}
