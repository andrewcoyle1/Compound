import { Button, ContentUnavailableView, HStack, Label, Picker, Section, Spacer, Text } from '@expo/ui/swift-ui';
import { buttonStyle, contentShape, disabled, foregroundStyle, frame, labelsHidden, onAppear, pickerStyle, shapes, tag } from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { useUserData } from '@/data/LiveProvider';
import { mostFollowers } from '@/data/sources';
import { firstWeekday } from '@/day';
import { SeriesChart } from '@/design/charts';
import { Stat, type SymbolName, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';

import { FeedCard } from './FeedCard';
import { trainingSummary } from './profile';

/** What the user's own profile and other people's have in common. */

export type ProfileTab = 'progress' | 'activities';

export const ProfileTabs = ({ tab, onChange }: { tab: ProfileTab; onChange: (tab: ProfileTab) => void }) => (
  <Section>
    <Picker label={t('profileTitle')} selection={tab} onSelectionChange={onChange} modifiers={[pickerStyle('segmented'), labelsHidden(), ...bareRow]}>
      <Text modifiers={[tag('progress')]}>{t('tabProgress')}</Text>
      <Text modifiers={[tag('activities')]}>{t('socialActivities')}</Text>
    </Picker>
  </Section>
);

/** How many follow a person and how many they follow, each opening the list. `isLocked` leaves only the numbers. */
export function FollowCounts({ person, followers, isLocked = false }: { person: User; followers?: number; isLocked?: boolean }) {
  const { push } = useNavigation();
  const { userId } = person;
  const counts = [
    ['followers', t('socialFollowers'), followers === undefined ? format.placeholder : `${formatNumber(followers)}${followers >= mostFollowers ? '+' : ''}`],
    ['following', t('socialFollowing'), formatNumber(person.followingIds?.length ?? 0)],
  ] as const;
  return (
    <HStack spacing={Spacing.xxl}>
      {counts.map(([list, label, value]) => (
        <Button key={list} onPress={() => push({ screen: 'people', list, userId })} modifiers={[buttonStyle('plain'), disabled(isLocked)]}>
          <HStack modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
            <Stat value={value} label={label} />
          </HStack>
        </Button>
      ))}
      <Spacer />
    </HStack>
  );
}

/** Drawn at a time: each workout is a lot of views. */
const pageSize = 15;

/** A person's workouts, newest first. */
export function Activities({ person, finished }: { person: User; finished: readonly WorkoutSession[] }) {
  const [shown, setShown] = useState(pageSize);
  if (finished.length === 0) return <ContentUnavailableView title={t('socialNoWorkoutsTitle')} systemImage={Symbol.workout} description={t('socialNoWorkoutsMessage')} />;
  return (
    <>
      {finished.slice(0, shown).map((session, index) => (
        <FeedCard key={session.id} session={session} author={person} history={finished} title={index === 0 ? t('socialRecentWorkouts') : undefined} />
      ))}
      {finished.length > shown ? <NextPage key={shown} onReached={() => setShown((count) => count + pageSize)} /> : null}
    </>
  );
}

/** The foot of a list that has more to draw. */
export const NextPage = ({ onReached }: { onReached: () => void }) => (
  <Section>
    <HStack modifiers={[...bareRow, onAppear(onReached)]}>
      <Spacer />
    </HStack>
  </Section>
);

/** Says why there is nothing more to see. */
export const Notice = ({ title, systemImage }: { title: string; systemImage: SymbolName }) => <Label title={title} systemImage={systemImage} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} />;

/** This week's figures and the days trained over the last twelve weeks. The figures are in the reader's own units. */
export function Training({ finished, now }: { finished: readonly WorkoutSession[]; now: Date }) {
  const { profile } = useUserData();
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
    </>
  );
}

export const Stats = ({ of }: { of: [value: string, label: string][] }) => (
  <HStack spacing={Spacing.xxl}>
    {of.map(([value, label]) => (
      <Stat key={label} value={value} label={label} />
    ))}
    <Spacer minLength={0} />
  </HStack>
);
