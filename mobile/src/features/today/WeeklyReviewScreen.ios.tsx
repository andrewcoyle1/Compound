import { Button, HStack, LabeledContent, List, ProgressView, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, accessibilityValue, disabled, foregroundStyle, frame, labelStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle,
  padding, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { weekStartOf } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { addDays, dayKeyOf, firstWeekday, startOfDay } from '@/day';
import { ListRow, LoadingView, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { muscleName } from '@/features/library/exercises';
import { weekCard } from '@/features/sharing/shareCard';
import { useShareCard } from '@/features/sharing/useShareCard';
import { stravaTotals } from '@/features/strava/rules';
import { recordText } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { MethodInfoButton, MethodInfoHeader } from '@/science/MethodInfoButton';
import { useNow } from '@/useNow';

import { type WeeklyReview, takeaway, weeklyReview } from './weeklyReview';

/** The user's own week: sessions against the goal, volume, sets per muscle, records, weight and eating. */
export function WeeklyReviewScreen({ week }: { week: string }) {
  const { profile } = useUserData();
  const [weekStart, setWeekStart] = useState(week);
  const { status, review } = useReview(weekStart);
  const isThisWeek = weekStart >= weekStartOf(dayKeyOf(useNow()), firstWeekday());
  const share = useShareCard(t('weeklyReviewShareFailed'));
  return (
    <Toolbar modifiers={[navigationTitle(t('weeklyReviewTitle')), navigationBarTitleDisplayMode('inline')]}>
      {status === 'failed' ? (
        <LoadFailure title={t('trainingAnalyticsLoadFailure')} />
      ) : !review ? (
        <LoadingView />
      ) : (
        <List>
          <Section header={<WeekHeader review={review} isThisWeek={isThisWeek} onChange={(days) => setWeekStart(addDays(weekStart, days))} />}>
            <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
              <Text modifiers={[Type.sectionTitle]}>{takeaway(review, !isThisWeek)}</Text>
              <Spacer />
              <MethodInfoButton method="habits.weeklyGoal" />
            </HStack>
          </Section>
          <Training review={review} />
          <FromStrava weekStart={review.weekStart} />
          <Body review={review} />
        </List>
      )}
      <Toolbar.Content>
        {review ? (
          <ToolbarItem placement="topBarTrailing">
            <Button
              label={t('weeklyReviewShare')}
              systemImage={Symbol.share}
              onPress={() => void share(weekCard(review, !isThisWeek, profile.submittedDistanceUnitPreference ?? 'kilometers'))}
              modifiers={[labelStyle('iconOnly')]}
            />
          </ToolbarItem>
        ) : null}
        <AskCoachItem about={{ kind: 'weekly_review', date: weekStart, title: t('weeklyReviewTitle') }} />
      </Toolbar.Content>
    </Toolbar>
  );
}

function useReview(weekStart: string) {
  const { uid, profile } = useUserData();
  const now = useNow();
  const sessions = useLive(sources.sessions(uid));
  const meals = useLive(sources.meals(uid));
  const measurements = useLive(sources.measurements(uid));
  // Without these there is no adherence to show, and only the app's own exercises have muscles.
  const dietPlan = useLive(sources.dietPlan(uid));
  const exercises = useLive(sources.exercises(uid));

  const status = statusOf(sessions, meals, measurements);
  const today = dayKeyOf(now);
  const review = useMemo(
    () =>
      status === 'ready'
        ? weeklyReview(
            {
              uid, profile, sessions: valueOf(sessions) ?? [], meals: valueOf(meals) ?? [], measurements: valueOf(measurements) ?? [], dietPlan: valueOf(dietPlan),
              exercises: valueOf(exercises) ?? [],
            },
            weekStart,
            now,
          )
        : undefined,
    // The day stands for `now`: nothing here changes within it that isn't in the logs.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [status, uid, profile, sessions, meals, measurements, dietPlan, exercises, weekStart, today],
  );

  return { status, review };
}

function WeekHeader({ review, isThisWeek, onChange }: { review: WeeklyReview; isThisWeek: boolean; onChange: (days: number) => void }) {
  const tapTarget = frame({ minWidth: ControlSize.row, minHeight: ControlSize.row });
  return (
    <HStack>
      <Button label={t('weeklyReviewPreviousWeek')} systemImage={Symbol.previous} onPress={() => onChange(-7)} modifiers={[labelStyle('iconOnly'), tapTarget]} />
      <Spacer />
      <Text modifiers={[Type.rowDetailStrong]}>{`${format.dayMonth(startOfDay(review.weekStart))} – ${format.dayMonth(startOfDay(review.lastDay))}`}</Text>
      <Spacer />
      <Button
        label={t('weeklyReviewNextWeek')}
        systemImage={Symbol.next}
        onPress={() => onChange(7)}
        modifiers={[labelStyle('iconOnly'), tapTarget, disabled(isThisWeek)]}
      />
    </HStack>
  );
}

function Training({ review }: { review: WeeklyReview }) {
  const { profile } = useUserData();
  const { volumeChange, averageRpe } = review;
  const mostSets = Math.max(1, ...review.setsPerMuscle.map(({ sets }) => sets));
  return (
    <>
      <Section title={t('tabTraining')}>
        <LabeledContent label={t('weeklyReviewSessions')}>
          <Text>{t('weeklyReviewOfGoal', { sessions: review.sessionCount, goal: review.goal })}</Text>
        </LabeledContent>
        <LabeledContent label={t('statVolume')}>
          <VStack alignment="trailing">
            <Text>{format.weight(review.volumeKg, review.volumeUnit, 0)}</Text>
            {volumeChange === undefined ? null : (
              <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>
                {t('weeklyReviewVolumeChange', { change: `${volumeChange > 0 ? '+' : volumeChange < 0 ? '−' : ''}${format.percent(Math.abs(volumeChange))}` })}
              </Text>
            )}
          </VStack>
        </LabeledContent>
        {averageRpe === undefined ? null : (
          <LabeledContent label={t('weeklyReviewAverageRpe')}>
            <Text>{formatNumber(averageRpe, 1)}</Text>
          </LabeledContent>
        )}
      </Section>
      {review.setsPerMuscle.length > 0 ? (
        <Section header={<MethodInfoHeader title={t('weeklyReviewSetsPerMuscle')} method="volume.hardSets" />}>
          {review.setsPerMuscle.map(({ muscle, sets }) => (
            <VStack key={muscle} spacing={Spacing.s} modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('ignore'), accessibilityLabel(muscleName(muscle)), accessibilityValue(formatNumber(sets, 1))]}>
              <HStack>
                <Text modifiers={[Type.rowDetail]}>{muscleName(muscle)}</Text>
                <Spacer />
                <Text modifiers={[Type.metricSmall, monospacedDigit()]}>{formatNumber(sets, 1)}</Text>
              </HStack>
              {/* Against the week's most trained, not a target. */}
              <ProgressView value={sets / mostSets} modifiers={[tint(Colors.metric.workouts)]} />
            </VStack>
          ))}
        </Section>
      ) : null}
      {review.personalRecords.length > 0 ? (
        <Section title={t('weeklyReviewPersonalRecords')}>
          {review.personalRecords.map((record) => (
            <ListRow
              key={record.exerciseName}
              title={record.exerciseName}
              systemImage={Symbol.personalRecord}
              tint={Colors.personalRecord}
              accessory={<RowValue>{recordText(record, profile.submittedDistanceUnitPreference ?? 'kilometers')}</RowValue>}
            />
          ))}
        </Section>
      ) : null}
    </>
  );
}

/** The week's runs and rides. Strava's terms keep them to the user's own screens, as this one is. */
function FromStrava({ weekStart }: { weekStart: string }) {
  const { uid, profile } = useUserData();
  const week = stravaTotals(valueOf(useLive(sources.stravaActivities(uid))) ?? [], startOfDay(weekStart), startOfDay(addDays(weekStart, 7)));
  if (!week) return null;
  return (
    <Section title={t('stravaFromStrava')}>
      <LabeledContent label={t('stravaActivities')}>
        <Text>{formatNumber(week.count)}</Text>
      </LabeledContent>
      {week.meters > 0 ? (
        <LabeledContent label={t('stravaDistance')}>
          <Text>{format.distance(week.meters, profile.submittedDistanceUnitPreference ?? 'kilometers')}</Text>
        </LabeledContent>
      ) : null}
      <LabeledContent label={t('stravaMovingTime')}>
        <Text>{format.duration(week.seconds)}</Text>
      </LabeledContent>
    </Section>
  );
}

function Body({ review: { trendKg, trendChangeKg, nutrition } }: { review: WeeklyReview }) {
  const unit = useUserData().profile.submittedWeightUnitPreference ?? 'kilograms';
  if (trendKg === undefined && !nutrition) return null;
  const title = t('weeklyReviewBodyAndNutrition');
  const change = trendChangeKg === undefined ? '' : ` (${format.signedWeight(trendChangeKg, unit)})`;
  return (
    <Section header={nutrition ? <MethodInfoHeader title={title} method="habits.adherenceBand" /> : <Text>{title}</Text>}>
      {trendKg === undefined ? null : (
        <LabeledContent label={t('weightTrendSeries')}>
          <HStack spacing={Spacing.xs}>
            <Text>{`${format.weight(trendKg, unit)}${change}`}</Text>
            <MethodInfoButton method="weight-trend" />
          </HStack>
        </LabeledContent>
      )}
      {nutrition ? (
        <LabeledContent label={t('weeklyReviewCalories')}>
          <Text modifiers={[accessibilityLabel(t('weeklyReviewDaysOnTarget', { onTarget: nutrition.daysOnTarget, logged: nutrition.daysLogged }))]}>
            {t('weeklyReviewDaysOnTarget', { onTarget: nutrition.daysOnTarget, logged: nutrition.daysLogged })}
          </Text>
        </LabeledContent>
      ) : null}
    </Section>
  );
}
