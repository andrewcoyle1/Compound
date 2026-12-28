import { Button, ContentUnavailableView, HStack, Image, List, ProgressView, Section, Spacer, SwipeActions, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, foregroundStyle, labelStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, onAppear, padding, tint,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { type BodyRatioKind, EXPENDITURE, type Gender, type Muscle, bodyRatioBand, expenditureConfidence, isConcern, likelyRange } from '@maths';

import { track } from '@/data/analytics';
import type { CoachContext } from '@/data/coach';
import { useUserData } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { ChartScreen } from '@/design/charts';
import { Chip, ListRow, ListRowButton, LoadingView, RowValue, Stat, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { readingRemoved } from '@/features/body/logBody';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { openWeightGoal } from '@/features/goal/openWeightGoal';
import type { Imported } from '@/features/health/sync';
import { useConnectSteps, useHealthImport, useHealthSync } from '@/features/health/useHealth';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import type { Sheet } from '@/routes';
import { MethodInfoButton, MethodInfoHeader } from '@/science/MethodInfoButton';
import type { MethodId } from '@/science/methods';
import { tellFailure } from '@/tellFailure';

import { seriesOf } from './MetricCard';
import { objectiveName } from './goal';
import { type Entry, type Metric, type PlottedMetric, dayName, detailOf, entriesOf, loggedField, readingsSummary, setsText, volumeSuggestion } from './metrics';
import { type Progress, goalProgress } from './progress';
import { useProgress } from './useProgress';

type Logger = { title: string; symbol?: SymbolName; opens: Sheet | (() => void) };

const weightLogger = (): Logger => ({ title: t('logWeightTitle'), opens: { sheet: 'logWeight' } });

/** What the user adds to a metric by hand, if anything. */
function loggerOf(metric: Metric): Logger | undefined {
  switch (metric.of) {
    case 'weightTrend':
    case 'scaleWeight':
    case 'weighInHabit':
    case 'goalProgress':
      return weightLogger();
    case 'measurement':
      return { title: t('progressLogMeasurement'), opens: { sheet: 'logMeasurement', site: metric.site } };
    case 'ratio':
      return { title: t('bodyRatioLogWaist'), opens: { sheet: 'logMeasurement', site: 'waistCircumference' } };
    default:
      return undefined;
  }
}

/** Steps and visual body fat aren't typed in: they come from Apple Health, as do weigh-ins from a scale. */
const fromHealth: Partial<Record<Metric['of'], Imported>> = { steps: 'steps', bodyFat: 'body', scaleWeight: 'body' };

function useHealthLogger(metric: Metric): Logger | undefined {
  const scope = fromHealth[metric.of];
  useHealthImport(scope);
  const connectSteps = useConnectSteps();
  const { connect } = useHealthSync();
  if (!scope || metric.of === 'scaleWeight') return undefined;
  return { title: t('healthSyncApple'), symbol: Symbol.sync, opens: () => void (scope === 'steps' ? connectSteps() : connect(scope)) };
}

/** What the coach is asked about a metric, if it knows it. */
function coachContextOf(metric: Metric, title: string): CoachContext | undefined {
  switch (metric.of) {
    case 'weightTrend':
      return { kind: 'weight_trend', title };
    case 'expenditure':
      return { kind: 'expenditure', title };
    case 'muscle':
      return { kind: 'muscle_group', id: metric.muscle, title };
    default:
      return undefined;
  }
}

/** One metric over time: its chart, its figures, and what to make of them. */
export function MetricScreen({ metric }: { metric: Metric }) {
  const { hasFailed, progress } = useProgress();
  if (hasFailed) return <LoadFailure title={t('progressLoadFailure')} />;
  if (!progress) return <LoadingView />;
  return metric.of === 'goalProgress' ? <GoalScreen progress={progress} /> : <Plotted metric={metric} progress={progress} />;
}

/** The screen's title, with how its figure is worked out and the way to add to it. */
function MetricToolbar({ title, method, log, about, children }: { title: string; method?: MethodId; log?: Logger; about?: CoachContext; children: ReactNode }) {
  const { present } = useNavigation();
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      {children}
      <Toolbar.Content>
        {log ? (
          <ToolbarItem placement="topBarTrailing">
            <Button label={log.title} systemImage={log.symbol ?? Symbol.add} onPress={() => (typeof log.opens === 'function' ? log.opens() : present(log.opens))} modifiers={[labelStyle('iconOnly')]} />
          </ToolbarItem>
        ) : null}
        {method ? (
          <ToolbarItem placement="topBarTrailing">
            <MethodInfoButton method={method} />
          </ToolbarItem>
        ) : null}
        {about ? <AskCoachItem about={about} /> : null}
      </Toolbar.Content>
    </Toolbar>
  );
}

function Plotted({ metric, progress }: { metric: PlottedMetric; progress: Progress }) {
  const { push } = useNavigation();
  const detail = detailOf(metric, progress);
  const sync = useHealthLogger(metric);
  const log = sync ?? loggerOf(metric);
  const about = coachContextOf(metric, detail.title);
  if (detail.entries.length === 0) {
    return (
      <MetricToolbar title={detail.title} method={detail.method} log={log} about={about}>
        <ContentUnavailableView title={t('progressNoData')} systemImage={Symbol.analytics} description={detail.empty} />
      </MetricToolbar>
    );
  }
  const isHabit = detail.kind === 'contribution';
  const [latest, ...more] = isHabit ? [] : readingsSummary(detail, progress.now);
  return (
    <MetricToolbar title={detail.title} method={detail.method} log={log} about={about}>
      <ChartScreen
        title={detail.title}
        kind={detail.kind}
        series={seriesOf(detail.series)}
        isTotal={detail.kind !== 'line'}
        goal={isHabit ? 1 : undefined}
        unit={detail.unit}
        decimals={detail.decimals}
        rows={latest ? [latest] : []}
        moreRows={more}>
        {metric.of === 'expenditure' ? <ExpenditureSummary progress={progress} /> : null}
        {metric.of === 'ratio' ? <Screening ratio={metric.ratio} latest={detail.series[0]!.points.at(-1)!.value} sex={progress.profile.submittedGender} /> : null}
        {metric.of === 'muscle' ? <VolumeAdvice muscle={metric.muscle} progress={progress} /> : null}
        <Section>
          <ListRowButton title={t('metricShowAllData')} onPress={() => push({ screen: 'metricData', metric })} />
        </Section>
      </ChartScreen>
    </MetricToolbar>
  );
}

function ExpenditureSummary({ progress }: { progress: Progress }) {
  const { latest } = progress.expenditure();
  if (!latest) return null;
  const range = likelyRange(latest);
  const confidence = expenditureConfidence(latest);
  const chip = {
    calibrating: { text: t('expenditureCalibrating'), ink: Ink.secondary },
    low: { text: t('expenditureLowConfidence'), ink: Ink.secondary },
    medium: { text: t('expenditureMediumConfidence'), ink: Colors.warning },
    high: { text: t('expenditureHighConfidence'), ink: Colors.success },
  }[confidence];
  return (
    <Section title={t('expenditureToday')}>
      <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('combine')]}>
        <HStack>
          <Text modifiers={[Type.metricLarge, monospacedDigit()]}>{format.kcal(latest.kcal)}</Text>
          <Spacer />
          <Chip {...chip} />
        </HStack>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>
          {range
            ? t('expenditureLikely', { low: format.kcal(range.low), high: format.kcal(range.high) })
            : latest.source === 'fixed'
              ? t('expenditureFixed')
              : t('expenditureUntilCalibrated', { days: EXPENDITURE.minDays, weighIns: EXPENDITURE.minWeighIns })}
        </Text>
      </VStack>
    </Section>
  );
}

const bandName = {
  underHalfHeight: 'bodyRatioUnderHalfHeight',
  increasedRisk: 'bodyRatioIncreasedRisk',
  highRisk: 'bodyRatioHighRisk',
  belowCutOff: 'bodyRatioBelowCutOff',
  substantiallyIncreasedRisk: 'bodyRatioSubstantiallyIncreased',
} as const;

function Screening({ ratio, latest, sex }: { ratio: BodyRatioKind; latest: number; sex?: Gender }) {
  const band = bodyRatioBand(ratio, latest, sex);
  const concern = band !== null && isConcern(band);
  const footer =
    ratio === 'waistToHeight'
      ? 'bodyRatioWaistToHeightBands'
      : sex === 'male'
        ? 'bodyRatioWaistToHipBandsMen'
        : sex === 'female'
          ? 'bodyRatioWaistToHipBandsWomen'
          : 'bodyRatioWaistToHipBands';
  return (
    <Section title={t('bodyRatioScreening')} footer={<Text>{t(footer)}</Text>}>
      <ListRow title={t('bodyRatioLatest')} accessory={<RowValue>{formatNumber(latest, 2)}</RowValue>} />
      {band ? (
        <ListRow
          title={t(bandName[band])}
          subtitle={t('bodyRatioBand')}
          systemImage={concern ? Symbol.warning : Symbol.success}
          tint={concern ? Colors.warning : Colors.success}
        />
      ) : null}
    </Section>
  );
}

const advice = {
  keep: { title: 'volumeKeepTitle', detail: 'volumeKeepDetail', symbol: Symbol.success, tint: Colors.success },
  add: { title: 'volumeAddTitle', detail: 'volumeAddDetail', symbol: Symbol.increase, tint: Colors.accent },
  reduce: { title: 'volumeReduceTitle', detail: 'volumeReduceDetail', symbol: Symbol.reduce, tint: Colors.warning },
  beConsistent: { title: 'volumeConsistencyTitle', detail: 'volumeConsistencyDetail', symbol: Symbol.calendar, tint: Colors.accent },
  needsMoreData: { title: 'volumeMoreDataTitle', detail: 'volumeMoreDataDetail', symbol: Symbol.info, tint: Colors.accent },
} as const satisfies Record<string, { symbol: SymbolName; [key: string]: unknown }>;

function VolumeAdvice({ muscle, progress }: { muscle: Muscle; progress: Progress }) {
  const { action, baselineSets, suggestedSets, trendPercentPerWeek: trend, adherence, isHighVolume } = volumeSuggestion(muscle, progress);
  const { title, detail, symbol, tint: color } = advice[action];
  return (
    <Section
      header={<MethodInfoHeader title={t('volumeRecommendationTitle')} method="volume.recommendation" />}
      footer={isHighVolume ? <Text>{t('volumeHighFooter')}</Text> : undefined}>
      <ListRow title={t(title)} subtitle={t(detail)} systemImage={symbol} tint={color} />
      <ListRow title={t('volumeRecentWeeks')} accessory={<RowValue>{setsText(baselineSets)}</RowValue>} />
      {suggestedSets ? (
        <ListRow
          title={t('volumeSuggested')}
          accessory={
            <RowValue>{suggestedSets.low === suggestedSets.high ? setsText(suggestedSets.low) : t('setCountDecimal', { count: `${suggestedSets.low}–${suggestedSets.high}` })}</RowValue>
          }
        />
      ) : null}
      {trend === null ? null : (
        <ListRow title={t('volumeStrengthTrend')} accessory={<RowValue>{t('perWeek', { value: `${trend < 0 ? '−' : '+'}${format.percent(Math.abs(trend) / 100, 1)}` })}</RowValue>} />
      )}
      {adherence === null ? null : <ListRow title={t('volumePlannedSetsDone')} accessory={<RowValue>{format.percent(adherence)}</RowValue>} />}
    </Section>
  );
}

// MARK: - Goal

function GoalScreen({ progress }: { progress: Progress }) {
  const { push, present } = useNavigation();
  const state = goalProgress(progress);
  const weight = (kilograms: number) => format.weight(kilograms, progress.weightUnit);
  if (!state) {
    return (
      <MetricToolbar title={t('progressGoalProgress')} method="goal-progress">
        <ContentUnavailableView
          title={t('goalProgressNoGoal')}
          systemImage={Symbol.goal}
          description={t('goalProgressNoGoalMessage')}
          actions={<Button label={t('goalProgressSetGoal')} onPress={() => openWeightGoal(present)} />}
        />
      </MetricToolbar>
    );
  }
  const { goal, trendKg, fraction = 0 } = state;
  return (
    <MetricToolbar title={t('progressGoalProgress')} method="goal-progress" log={weightLogger()}>
      <List>
        <Section>
          <VStack alignment="leading" spacing={Spacing.m} modifiers={[padding({ vertical: Spacing.s })]}>
            <VStack alignment="leading" modifiers={[accessibilityElement('combine')]}>
              <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t(objectiveName[goal.objective])}</Text>
              <Text modifiers={[Type.metricLarge, monospacedDigit()]}>{format.percent(fraction)}</Text>
            </VStack>
            <ProgressView value={fraction} modifiers={[tint(Colors.metric.goalProgress)]} />
            <HStack>
              <Stat value={weight(goal.startingWeightKg)} label={t('goalProgressStart')} />
              <Spacer />
              {trendKg === undefined ? null : (
                <>
                  <Stat value={weight(trendKg)} label={t('goalProgressTrend')} alignment="center" />
                  <Spacer />
                </>
              )}
              <Stat value={weight(goal.targetWeightKg)} label={t('goalProgressTarget')} alignment="trailing" />
            </HStack>
          </VStack>
        </Section>
        <Section>
          {trendKg === undefined ? (
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('goalProgressNoEntries')}</Text>
          ) : (
            <ListRowButton title={t('metricShowAllData')} onPress={() => push({ screen: 'metricData', metric: { of: 'goalProgress' } })} />
          )}
          <ListRowButton title={t('goalProgressChangeGoal')} systemImage={Symbol.edit} onPress={() => openWeightGoal(present, goal)} />
        </Section>
      </List>
    </MetricToolbar>
  );
}

// MARK: - All data

/** Every entry behind a metric, newest first. */
export function MetricDataScreen({ metric }: { metric: Metric }) {
  const { hasFailed, progress } = useProgress();
  return (
    <Toolbar modifiers={[navigationTitle(t('metricAllRecordedData')), navigationBarTitleDisplayMode('inline')]}>
      {hasFailed ? <LoadFailure title={t('progressLoadFailure')} /> : progress ? <Entries entries={entriesOf(metric, progress)} field={loggedField(metric)} now={progress.now} /> : <LoadingView />}
    </Toolbar>
  );
}

const pageSize = 50;

function Entries({ entries, field, now }: { entries: readonly Entry[]; field: ReturnType<typeof loggedField>; now: Date }) {
  const { store, uid } = useUserData();
  const [shown, setShown] = useState(pageSize);
  /** The row leaves when the data says it has gone. */
  const remove = async (id: string, of: NonNullable<typeof field>) => {
    const { path, stored } = readingRemoved(uid, id, of);
    try {
      await store.update(path, stored);
      track('AnalyticsView_DeleteEntry_Success');
    } catch (error) {
      reportError('Could not delete a reading', error);
      tellFailure(t('metricDeleteFailed'));
    }
  };
  return (
    <List>
      <Section>
        {entries.slice(0, shown).map(({ at, text, id }, index) => {
          const row = <ListRow key={id ?? `${at.getTime()} ${index}`} title={dayName(dayKeyOf(at), now)} accessory={<RowValue>{text}</RowValue>} />;
          if (!id || !field) return row;
          return (
            <SwipeActions key={id}>
              {row}
              <SwipeActions.Actions edge="trailing">
                <Button label={t('metricDeleteEntry')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove(id, field)} />
              </SwipeActions.Actions>
            </SwipeActions>
          );
        })}
        {/* The next page is fetched as the end comes into view. */}
        {shown < entries.length ? <Image key={shown} systemName={Symbol.more} modifiers={[Type.rowTitle, foregroundStyle(Ink.tertiary), onAppear(() => setShown((count) => count + pageSize))]} /> : null}
      </Section>
    </List>
  );
}
