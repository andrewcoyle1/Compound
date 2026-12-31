import { Button, ContentUnavailableView, Divider, HStack, List, Menu, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { foregroundStyle, frame, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { nothing } from '@/data/live';
import { sources } from '@/data/sources';
import { firstWeekday } from '@/day';
import { IconLine, ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { finishedWorkouts } from '@/features/history/describe';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { Avatar } from './Avatar';
import { hasBlocked } from './circle';
import { FollowButton } from './People';
import { currentStreak, fullName, profilePicture } from './profile';
import { Activities, FollowCounts, Notice, type ProfileTab, ProfileTabs, Training } from './ProfileParts';
import { useFollowing } from './usePeople';

/** Someone else's profile: who they are, how they have trained, and following, blocking or reporting them. */
export function PersonScreen({ userId }: { userId: string }) {
  const { profile } = useUserData();
  const { present } = useNavigation();
  const social = useFollowing();
  const live = useWhileShown(sources.publicProfile(userId));
  // Someone followed is known already.
  const person = valueOf(live) ?? social.following.find((one) => one.userId === userId);
  const isBlocked = hasBlocked(profile, userId);
  const name = person && (fullName(person) ?? t('socialUser'));
  return (
    <Toolbar modifiers={[navigationTitle(person?.username ? t('profileUsernameHandle', { username: person.username }) : t('profileTitle')), navigationBarTitleDisplayMode('inline')]}>
      {person ? (
        <Profile person={person} isBlocked={isBlocked} social={social} />
      ) : live.status === 'failed' ? (
        <LoadFailure title={t('socialProfileNotFound')} onRetry={live.retry} />
      ) : live.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('socialProfileNotFound')} systemImage={Symbol.profile} />
      )}
      <Toolbar.Content>
        {person && name ? (
          <ToolbarItem placement="topBarTrailing">
            <Menu label={t('socialMoreActions')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
              {isBlocked ? (
                <Button label={t('socialUnblock')} systemImage={Symbol.unblock} onPress={() => void social.pressUnblock(person)} />
              ) : (
                <Button label={t('socialBlockMenu', { name })} systemImage={Symbol.block} role="destructive" onPress={() => void social.pressBlock(person)} />
              )}
              <Button label={t('reportMenu')} systemImage={Symbol.report} onPress={() => present({ sheet: 'report', type: 'user', id: userId, authorId: userId })} />
            </Menu>
          </ToolbarItem>
        ) : null}
      </Toolbar.Content>
    </Toolbar>
  );
}

function Profile({ person, isBlocked, social }: { person: User; isBlocked: boolean; social: ReturnType<typeof useFollowing> }) {
  const { userId } = person;
  const now = useNow();
  const isPrivate = person.isPrivate === true && social.stateOf(userId) !== 'following';
  const isLocked = isPrivate || isBlocked;
  const live = useWhileShown(isLocked ? nothing<WorkoutSession>('locked') : sources.sessionsBy(userId));
  const sessions = valueOf(live);
  const finished = useMemo(() => finishedWorkouts((sessions ?? []).filter(({ hidden }) => !hidden)), [sessions]);
  const [tab, setTab] = useState<ProfileTab>('progress');
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <Header person={person} isBlocked={isBlocked} isPrivate={isPrivate} finished={finished} social={social} now={now} />
      </Section>
      {isLocked ? null : <Mutuals person={person} following={social.following} />}
      {isLocked ? null : <ProfileTabs tab={tab} onChange={setTab} />}
      {isLocked ? null : live.status === 'failed' ? (
        <LoadFailure title={t('socialSessionsLoadFailed')} onRetry={live.retry} />
      ) : live.status === 'loading' ? (
        <LoadingView />
      ) : tab === 'progress' ? (
        <Training finished={finished} now={now} />
      ) : (
        <Activities person={person} finished={finished} />
      )}
    </List>
  );
}

type HeaderProps = { person: User; isBlocked: boolean; isPrivate: boolean; finished: readonly WorkoutSession[]; social: ReturnType<typeof useFollowing>; now: Date };

function Header({ person, isBlocked, isPrivate, finished, social, now }: HeaderProps) {
  const { profile } = useUserData();
  const { userId } = person;
  const followers = valueOf(useWhileShown(sources.followers(userId)))?.filter((one) => !hasBlocked(profile, one.userId));
  const streak = currentStreak(finished, now, firstWeekday());
  const detail = [Type.label, foregroundStyle(Ink.secondary)];
  return (
    <VStack alignment="leading" spacing={Spacing.l}>
      <HStack spacing={Spacing.l}>
        <Avatar url={profilePicture(person)} name={fullName(person) ?? person.displayName} size={ControlSize.portrait} />
        <VStack alignment="leading" spacing={Spacing.xs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          <Text modifiers={[Type.pageTitle]}>{fullName(person) ?? person.displayName ?? t('socialUnknown')}</Text>
          {person.followingIds?.includes(profile.userId) ? <Text modifiers={detail}>{t('socialFollowsYou')}</Text> : null}
          {streak ? (
            <IconLine title={t('highlightStreak', { weeks: streak })} systemImage={Symbol.streak} iconInk={Colors.metric.workouts} modifiers={[Type.labelStrong, foregroundStyle(Ink.primary)]} />
          ) : null}
        </VStack>
        {isBlocked ? null : <FollowButton state={social.stateOf(userId)} onPress={() => void social.pressFollow(person)} />}
      </HStack>
      <Divider />
      {isBlocked ? <Notice title={t('socialBlockedAccount')} systemImage={Symbol.block} /> : <FollowCounts person={person} followers={followers?.length} isLocked={isPrivate} />}
      {isPrivate && !isBlocked ? <Notice title={t('socialPrivateLocked')} systemImage={Symbol.private} /> : null}
    </VStack>
  );
}

/** Whom the user and this person both follow. */
function Mutuals({ person: { userId, followingIds = [] }, following }: { person: User; following: readonly User[] }) {
  const { push } = useNavigation();
  const count = following.filter((one) => followingIds.includes(one.userId)).length;
  if (count === 0) return null;
  return (
    <Section>
      <ListRowButton
        title={t('socialPeopleYouBothFollow')}
        systemImage={Symbol.friends}
        detail={formatNumber(count)}
        onPress={() => push({ screen: 'people', list: 'mutual', userId })}
      />
    </Section>
  );
}
