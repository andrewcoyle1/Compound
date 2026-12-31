import { Button, Divider, HStack, Link, List, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { accessibilityHint, buttonStyle, foregroundStyle, frame, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { weeklySessionGoal } from '@maths';

import { LoadFailure } from '@/data/LoadFailure';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { firstWeekday } from '@/day';
import { bordered, IconLine, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { finishedWorkouts } from '@/features/history/describe';
import { streakOf } from '@/features/today/day';
import { type StravaTotals, activityUrl, stravaTotals } from '@/features/strava/rules';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { Avatar } from './Avatar';
import { hasBlocked } from './circle';
import { useShareInvite } from './useInvite';
import { fullName, profilePicture } from './profile';
import { Activities, FollowCounts, type ProfileTab, ProfileTabs, Stats, Training } from './ProfileParts';

/** The user's own profile, as the people who follow them see it, with the way to Settings. */
export function ProfileScreen() {
  const { profile } = useUserData();
  const { push } = useNavigation();
  return (
    <Toolbar
      modifiers={[
        navigationTitle(profile.username ? t('profileUsernameHandle', { username: profile.username }) : t('profileTitle')),
        navigationBarTitleDisplayMode('inline'),
      ]}>
      <Profile />
      <Toolbar.Content>
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('settingsTitle')} systemImage={Symbol.settings} onPress={() => push({ screen: 'settings' })} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function Profile() {
  const { uid, profile } = useUserData();
  const now = useNow();
  const live = useLive(sources.sessions(uid));
  const year = now.getFullYear();
  const strava = stravaTotals(valueOf(useLive(sources.stravaActivities(uid))) ?? [], new Date(year, 0, 1), new Date(year + 1, 0, 1));
  const sessions = valueOf(live);
  const finished = useMemo(() => finishedWorkouts(sessions ?? []), [sessions]);
  const [tab, setTab] = useState<ProfileTab>('progress');

  if (live.status === 'failed') return <LoadFailure title={t('profileUnavailable')} />;
  if (!sessions) return <LoadingView />;
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <Header finished={finished.length} now={now} />
      </Section>
      <ProfileTabs tab={tab} onChange={setTab} />
      {tab === 'progress' ? <Training finished={finished} now={now} /> : <Activities person={profile} finished={finished} />}
      {tab === 'progress' && strava ? <StravaSection year={strava} /> : null}
    </List>
  );
}

function Header({ finished, now }: { finished: number; now: Date }) {
  const { present } = useNavigation();
  const { uid, profile } = useUserData();
  // An invite is also the link to the profile it comes from.
  const shareInvite = useShareInvite();
  const sessions = valueOf(useLive(sources.sessions(uid)));
  const followers = valueOf(useLive(sources.followers(uid)))?.filter(({ userId }) => !hasBlocked(profile, userId));
  const mesocycle = valueOf(useLive(sources.mesocycles(uid)))?.find(({ id }) => id === profile.submittedActiveMesocycleId);
  // Worked out now, not read from the last workout: a streak that has since ended isn't shown.
  const streak = useMemo(() => streakOf({ uid, sessions: sessions ?? [], profile }, now, firstWeekday()).weeks, [uid, sessions, profile, now]);
  const name = fullName(profile);
  const detail = [Type.label, foregroundStyle(Ink.secondary)];
  return (
    <VStack alignment="leading" spacing={Spacing.l}>
      <HStack spacing={Spacing.l}>
        <Avatar url={profilePicture(profile)} name={fullName(profile) ?? profile.displayName} size={ControlSize.portrait} />
        <VStack alignment="leading" spacing={Spacing.xs}>
          {name ? <Text modifiers={[Type.pageTitle]}>{name}</Text> : null}
          <Text modifiers={detail}>{t('socialWorkoutCount', { count: finished })}</Text>
          {streak > 1 ? (
            <IconLine title={t('highlightStreak', { weeks: streak })} systemImage={Symbol.streak} iconInk={Colors.metric.workouts} modifiers={[Type.labelStrong, foregroundStyle(Ink.primary)]} />
          ) : null}
          {mesocycle ? <Text modifiers={detail}>{t('profileFollowingMesocycle', { name: mesocycle.name })}</Text> : null}
          <Button onPress={() => present({ sheet: 'weeklyGoal' })} modifiers={[Type.labelStrong, buttonStyle('borderless'), accessibilityHint(t('socialChangeGoalHint'))]}>
            <IconLine
              title={profile.weeklySessionGoal === undefined ? t('socialSetWeeklyGoal') : t('socialGoalText', { count: weeklySessionGoal(profile.weeklySessionGoal) })}
              systemImage={Symbol.goal}
            />
          </Button>
        </VStack>
      </HStack>
      <Divider />
      <FollowCounts person={profile} followers={followers?.length} />
      <HStack spacing={Spacing.s}>
        {([['profileEditProfile', () => present({ sheet: 'editProfile' })], ['profileShareProfile', () => void shareInvite()]] as const).map(([title, open]) => (
          <Button key={title} onPress={open} modifiers={bordered}>
            <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary), frame({ maxWidth: Infinity })]}>{t(title)}</Text>
          </Button>
        ))}
      </HStack>
    </VStack>
  );
}

/** Strava's terms keep an athlete's activities to the athlete, so this is only ever on the user's own profile. */
function StravaSection({ year }: { year: StravaTotals }) {
  const unit = useUserData().profile.submittedDistanceUnitPreference ?? 'kilometers';
  return (
    <Section title={t('stravaThisYear')}>
      <Stats
        of={[
          [formatNumber(year.count), t('stravaActivities')],
          [format.distance(year.meters, unit), t('stravaDistance')],
          [format.duration(year.seconds), t('socialTime')],
        ]}
      />
      {year.latest.map((activity) => (
        <Link key={activity.id} destination={activityUrl(activity.id)}>
          <VStack alignment="leading" spacing={Spacing.xxs}>
            <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]}>{activity.name}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>
              {[format.date(activity.startDate), activity.distance > 0 && format.distance(activity.distance, unit), format.duration(activity.movingTime)]
                .filter(Boolean)
                .join(' · ')}
            </Text>
            {/* Strava's brand rules ask for these words on a link to an activity. */}
            <Text modifiers={[Type.label, foregroundStyle(Colors.accent)]}>{t('stravaViewOn')}</Text>
          </VStack>
        </Link>
      ))}
    </Section>
  );
}
