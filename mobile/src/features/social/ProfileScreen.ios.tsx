import { Button, ContentUnavailableView, Divider, HStack, Link, List, Picker, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityHint, buttonStyle, contentShape, foregroundStyle, frame, labelStyle, labelsHidden, listRowBackground, listRowInsets, navigationBarTitleDisplayMode,
  navigationTitle, onAppear, pickerStyle, scrollIndicators, shapes, tag,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { weeklySessionGoal } from '@maths';

import { LoadFailure } from '@/data/LoadFailure';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { firstWeekday } from '@/day';
import { SeriesChart } from '@/design/charts';
import { IconLine, LoadingView, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { WorkoutSummary } from '@/features/history/WorkoutSummary';
import { finishedWorkouts } from '@/features/history/describe';
import { streakOf } from '@/features/today/day';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { notBuilt } from '@/notBuilt';
import { useNow } from '@/useNow';

import { Avatar } from './Avatar';
import { type StravaYear, fullName, profilePicture, stravaUrl, stravaYear, trainingSummary } from './profile';

/** Drawn at a time: each workout is a lot of views. */
const pageSize = 15;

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
  const { uid } = useUserData();
  const { push } = useNavigation();
  const now = useNow();
  const live = useLive(sources.sessions(uid));
  const sessions = valueOf(live);
  const finished = useMemo(() => finishedWorkouts(sessions ?? []), [sessions]);
  const [tab, setTab] = useState<'progress' | 'activities'>('progress');
  const [shown, setShown] = useState(pageSize);

  if (live.status === 'failed') return <LoadFailure title={t('profileUnavailable')} />;
  if (!sessions) return <LoadingView />;
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <Header finished={finished.length} now={now} />
      </Section>
      <Section>
        <Picker
          label={t('profileTitle')}
          selection={tab}
          onSelectionChange={setTab}
          modifiers={[pickerStyle('segmented'), labelsHidden(), listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 }), listRowBackground(Colors.clear)]}>
          <Text modifiers={[tag('progress')]}>{t('tabProgress')}</Text>
          <Text modifiers={[tag('activities')]}>{t('socialActivities')}</Text>
        </Picker>
      </Section>
      {tab === 'progress' ? (
        <Training finished={finished} now={now} />
      ) : finished.length === 0 ? (
        <ContentUnavailableView title={t('socialNoWorkoutsTitle')} systemImage={Symbol.workout} description={t('socialNoWorkoutsMessage')} />
      ) : (
        finished.slice(0, shown).map((session, index) => (
          <Section key={session.id} title={index === 0 ? t('socialRecentWorkouts') : undefined}>
            <Button
              onPress={() => push({ screen: 'workoutDetail', sessionId: session.id })}
              modifiers={[
                buttonStyle('plain'),
                accessibilityHint(t('workoutOpensHint')),
                ...(index === shown - 1 ? [onAppear(() => setShown((count) => count + pageSize))] : []),
              ]}>
              <WorkoutSummary session={session} history={finished} firstWeekday={firstWeekday()} />
            </Button>
          </Section>
        ))
      )}
    </List>
  );
}

function Header({ finished, now }: { finished: number; now: Date }) {
  const { present } = useNavigation();
  const { uid, profile } = useUserData();
  const sessions = valueOf(useLive(sources.sessions(uid)));
  const followers = valueOf(useLive(sources.followers(profile)));
  const mesocycle = valueOf(useLive(sources.mesocycles(uid)))?.find(({ id }) => id === profile.submittedActiveMesocycleId);
  // Worked out now, not read from the last workout: a streak that has since ended isn't shown.
  const streak = useMemo(() => streakOf({ uid, sessions: sessions ?? [], profile }, now, firstWeekday()).weeks, [uid, sessions, profile, now]);
  const name = fullName(profile);
  const detail = [Type.label, foregroundStyle(Ink.secondary)];
  return (
    <VStack alignment="leading" spacing={Spacing.l}>
      <HStack spacing={Spacing.l}>
        <Avatar url={profilePicture(profile)} size={ControlSize.portrait} />
        <VStack alignment="leading" spacing={Spacing.xs}>
          {name ? <Text modifiers={[Type.pageTitle]}>{name}</Text> : null}
          <Text modifiers={detail}>{t('socialWorkoutCount', { count: finished })}</Text>
          {streak > 1 ? (
            <IconLine title={t('highlightStreak', { weeks: streak })} systemImage={Symbol.streak} modifiers={[Type.labelStrong, foregroundStyle(Colors.metric.workouts)]} />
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
      <HStack spacing={Spacing.xxl}>
        <People count={followers?.length} label={t('socialFollowers')} />
        <People count={profile.followingIds?.length ?? 0} label={t('socialFollowing')} />
        <Spacer />
      </HStack>
      <HStack spacing={Spacing.s}>
        {([['profileEditProfile', () => present({ sheet: 'editProfile' })], ['profileShareProfile', notBuilt]] as const).map(([title, open]) => (
          <Button key={title} onPress={open} modifiers={[buttonStyle('bordered')]}>
            <Text modifiers={[Type.rowDetailStrong, frame({ maxWidth: Infinity })]}>{t(title)}</Text>
          </Button>
        ))}
      </HStack>
    </VStack>
  );
}

const People = ({ count, label }: { count?: number; label: string }) => (
  <Button onPress={notBuilt} modifiers={[buttonStyle('plain')]}>
    <HStack modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
      <Stat value={count === undefined ? format.placeholder : formatNumber(count)} label={label} />
    </HStack>
  </Button>
);

function Training({ finished, now }: { finished: ReturnType<typeof finishedWorkouts>; now: Date }) {
  const { uid, profile } = useUserData();
  const strava = stravaYear(valueOf(useLive(sources.stravaActivities(uid))) ?? [], now);
  const { workouts, seconds, volumeKg, trainingDays } = useMemo(() => trainingSummary(finished, now, firstWeekday()), [finished, now]);
  return (
    <>
      <Section title={t('socialThisWeek')}>
        <Stats
          of={[
            [formatNumber(workouts), t('socialWorkouts')],
            [format.duration(seconds), t('socialTime')],
            [format.weight(volumeKg, profile.submittedWeightUnitPreference ?? 'kilograms', 0), t('statVolume')],
          ]}
        />
      </Section>
      <Section title={t('socialConsistency')} footer={<Text>{t('socialTrainingDays', { count: trainingDays.length })}</Text>}>
        <SeriesChart
          title={t('socialConsistency')}
          kind="contribution"
          series={[{ name: t('socialWorkouts'), readings: trainingDays, color: Colors.metric.workouts }]}
          isTotal
          goal={1}
        />
      </Section>
      {strava ? <StravaSection year={strava} /> : null}
    </>
  );
}

const Stats = ({ of }: { of: [value: string, label: string][] }) => (
  <HStack spacing={Spacing.xxl}>
    {of.map(([value, label]) => (
      <Stat key={label} value={value} label={label} />
    ))}
    <Spacer minLength={0} />
  </HStack>
);

/** Strava's terms keep an athlete's activities to the athlete, so this is only ever on the user's own profile. */
function StravaSection({ year }: { year: StravaYear }) {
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
        <Link key={activity.id} destination={stravaUrl(activity)}>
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
