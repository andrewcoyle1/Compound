import { Button, ContentUnavailableView, HStack, Image, List, Menu, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, buttonStyle, contentShape, disabled, foregroundStyle, frame, labelStyle, lineLimit, monospacedDigit, navigationBarTitleDisplayMode,
  navigationTitle, scrollIndicators, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { confirmed } from '@/confirm';
import { useLive, useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { Avatar } from '@/features/social/Avatar';
import { useOpenPerson } from '@/features/social/People';
import { hasBlocked } from '@/features/social/circle';
import { profilePicture } from '@/features/social/profile';
import { useSocialSave } from '@/features/social/usePeople';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { Challenge } from '@/models/social';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { ChallengeRing, DaysLeft, memberName } from './Challenges';
import { type ChallengeStanding, challengeStandings, leaving } from './challenge';

/** One challenge: how the user is doing, and every member in order. */
export function ChallengeScreen({ challengeId }: { challengeId: string }) {
  const { uid } = useUserData();
  const { pop } = useNavigation();
  const save = useSocialSave();
  // One just made is held already, before the server lets it be read by itself.
  const held = valueOf(useLive(sources.challenges(uid)))?.find(({ id }) => id === challengeId);
  const live = useWhileShown(sources.challenge(challengeId));
  const challenge = held ?? valueOf(live);

  const leave = async () => {
    if (!challenge || !(await confirmed(t('challengeLeaveTitle', { title: challenge.title }), t('challengeLeaveMessage'), t('challengeLeave')))) return;
    if (await save([leaving(challenge, uid)], t('challengeLeaveFailed'), 'ChallengeDetailView_Leave')) pop();
  };
  return (
    <Toolbar modifiers={[navigationTitle(challenge?.title ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {challenge ? (
        <Standings challenge={challenge} />
      ) : live.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('challengeNotFound')} systemImage={Symbol.challenge} />
      )}
      <Toolbar.Content>
        {challenge?.memberIds.includes(uid) ? (
          <ToolbarItem placement="topBarTrailing">
            <Menu label={t('socialMoreActions')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
              <Button label={t('challengeLeaveMenu')} systemImage={Symbol.leave} role="destructive" onPress={() => void leave()} />
            </Menu>
          </ToolbarItem>
        ) : null}
      </Toolbar.Content>
    </Toolbar>
  );
}

function Standings({ challenge }: { challenge: Challenge }) {
  const { uid, profile } = useUserData();
  const now = useNow();
  const progress = valueOf(useWhileShown(sources.challengeProgress([challenge.id]))) ?? [];
  const people = (valueOf(useWhileShown(sources.people([...challenge.memberIds].sort()))) ?? []).filter(({ userId }) => !hasBlocked(profile, userId));
  const standings = challengeStandings(challenge, progress, [profile, ...people]);
  const own = standings.find(({ userId }) => userId === uid)?.sessions ?? 0;
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <HStack spacing={Spacing.l}>
          <ChallengeRing sessions={own} target={challenge.targetSessions} size={ControlSize.portrait} />
          <VStack alignment="leading" spacing={Spacing.s}>
            <Text modifiers={[Type.sectionTitle]}>{t('challengeTrainTimes', { count: challenge.targetSessions })}</Text>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{`${format.dayMonth(challenge.startsAt)} – ${format.dayMonth(challenge.endsAt)}`}</Text>
            <DaysLeft challenge={challenge} now={now} />
          </VStack>
        </HStack>
      </Section>
      <Section title={t('challengeStandings')}>
        {standings.map((entry) => (
          <StandingRow key={entry.userId} entry={entry} target={challenge.targetSessions} />
        ))}
      </Section>
    </List>
  );
}

function StandingRow({ entry, target }: { entry: ChallengeStanding; target: number }) {
  const { uid } = useUserData();
  const open = useOpenPerson();
  const { userId, user, sessions, isComplete, place } = entry;
  const name = memberName(entry, uid);
  const figure = [Type.rowDetailStrong, monospacedDigit(), foregroundStyle(Ink.secondary)];
  return (
    <Button
      onPress={() => open(userId)}
      modifiers={[
        buttonStyle('plain'), disabled(!user), accessibilityElement('ignore'),
        accessibilityLabel(place ? t('challengeRowLabel', { rank: place, name, sessions, target }) : `${name}, ${t('challengeRingLabel', { sessions, target })}`),
      ]}>
      <HStack spacing={Spacing.m} modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        <Text modifiers={[...figure, frame({ minWidth: Spacing.xl })]}>{place ? formatNumber(place) : ' '}</Text>
        <Avatar url={user && profilePicture(user)} name={name} size={ControlSize.thumbnail} />
        <Text modifiers={[Type.rowTitle, lineLimit(1)]}>{name}</Text>
        <Spacer />
        {isComplete ? <Image systemName={Symbol.success} modifiers={[Type.rowTitle, foregroundStyle(Colors.success)]} /> : null}
        <Text modifiers={figure}>{`${formatNumber(sessions)}/${formatNumber(target)}`}</Text>
      </HStack>
    </Button>
  );
}
