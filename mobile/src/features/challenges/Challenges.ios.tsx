import { Button, HStack, Section, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityHint, accessibilityLabel, buttonStyle, contentShape, foregroundStyle, frame, monospacedDigit, shapes } from '@expo/ui/swift-ui/modifiers';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { Chip } from '@/design/components';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { Ring } from '@/design/views';
import { commonName } from '@/features/social/circle';
import { formatNumber, t } from '@/l10n';
import type { Challenge } from '@/models/social';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { type ChallengeStanding, challengeStandings, daysLeft, runningChallenges } from './challenge';

const none: readonly Challenge[] = [];

/** The challenges under way, on the Social tab. */
export function Challenges({ following }: { following: readonly User[] }) {
  const { uid, profile } = useUserData();
  const { push, present } = useNavigation();
  const now = useNow();
  const running = runningChallenges(valueOf(useLive(sources.challenges(uid))) ?? none, now);
  const progress = valueOf(useLive(sources.challengeProgress(running.map(({ id }) => id).sort()))) ?? [];
  return (
    <Section
      header={
        <HStack>
          <Text>{t('challengesTitle')}</Text>
          <Spacer />
          <Button label={t('challengesNew')} onPress={() => present({ sheet: 'newChallenge' })} modifiers={[Type.rowDetailStrong, accessibilityLabel(t('challengesNewLabel'))]} />
        </HStack>
      }>
      {running.length === 0 ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('challengesEmpty')}</Text> : null}
      {running.map((challenge) => (
        <ChallengeRow
          key={challenge.id}
          challenge={challenge}
          standings={challengeStandings(challenge, progress, [profile, ...following])}
          now={now}
          onPress={() => push({ screen: 'challenge', challengeId: challenge.id })}
        />
      ))}
    </Section>
  );
}

/** What a member is called: "You", their name, or "Member" for someone who can't be named. */
export const memberName = ({ userId, user }: ChallengeStanding, uid: string) => (userId === uid ? t('socialYou') : ((user && commonName(user)) ?? t('challengeMember')));

function ChallengeRow({ challenge, standings, now, onPress }: { challenge: Challenge; standings: readonly ChallengeStanding[]; now: Date; onPress: () => void }) {
  const { uid } = useUserData();
  const own = standings.find(({ userId }) => userId === uid)?.sessions ?? 0;
  const leaders = standings.filter(({ place }) => place !== undefined).slice(0, 3);
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityHint(t('challengeOpensStandings'))]}>
      <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
        <ChallengeRing sessions={own} target={challenge.targetSessions} size={ControlSize.face} />
        <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          <Text modifiers={[Type.rowTitle]}>{challenge.title}</Text>
          {leaders.length > 0 ? (
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>
              {leaders.map((entry) => t('challengeTopEntry', { rank: entry.place!, name: memberName(entry, uid), sessions: entry.sessions })).join(' · ')}
            </Text>
          ) : null}
        </VStack>
        <DaysLeft challenge={challenge} now={now} />
      </HStack>
    </Button>
  );
}

export function DaysLeft({ challenge, now }: { challenge: Challenge; now: Date }) {
  const days = daysLeft(challenge, now);
  return <Chip text={days === 0 ? t('challengeEnded') : t('challengeDaysLeft', { count: days })} />;
}

/** The user's workouts out of the target, with the count in the middle. */
export const ChallengeRing = ({ sessions, target, size }: { sessions: number; target: number; size: number }) => (
  <ZStack modifiers={[frame({ width: size, height: size }), accessibilityElement('ignore'), accessibilityLabel(t('challengeRingLabel', { sessions, target }))]}>
    <Ring to={Math.min(1, sessions / target)} color={sessions >= target ? Colors.success : Colors.accent} lineWidth={size / 10} modifiers={[frame({ width: size, height: size })]} />
    <Text modifiers={[Type.label, monospacedDigit()]}>{`${formatNumber(sessions)}/${formatNumber(target)}`}</Text>
  </ZStack>
);
