import { Circle, ContentUnavailableView, HStack, Picker, ProgressView, ScrollView, Spacer, Text, VStack, ZStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityLabel, accessibilityValue, containerRelativeFrame, fixedSize, foregroundStyle, frame, id, labelsHidden,
  lineLimit, listRowInsets, minimumScaleFactor, monospacedDigit, multilineTextAlignment, padding, pickerStyle, scrollIndicators, scrollPosition,
  scrollTargetBehavior, scrollTargetLayout, tag, tint,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { comparedAverages, macroProgress, planDayTarget } from '@maths';

import { startOfDay } from '@/day';
import { ChartThumbnail } from '@/design/charts';
import { Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { Ring, TargetGrid } from '@/design/views';
import { type Macro, macroOf } from '@/features/nutrition/mealDay';
import { macroName } from '@/features/nutrition/text';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { MethodInfoButton } from '@/science/MethodInfoButton';
import type { MethodId } from '@/science/methods';

import { type Progress, lastDays, workoutsThisWeek } from './progress';
import { type RecordKind, type Tally, plannedTally, recentRecords, workoutTally } from './records';
import { targetWeek } from './targetWeek';

const pages = { targets: TargetsPage, nutrition: NutritionPage, energy: EnergyPage, workouts: WorkoutsPage, records: RecordsPage };
type PageName = keyof typeof pages;
const pageNames = Object.keys(pages) as PageName[];

/** The week at a glance, a page for each part of it. */
export function ProgressCarousel({ progress }: { progress: Progress }) {
  const position = useNativeState<string | null>('targets');
  const [page, setPage] = useState<string>('targets');
  return (
    <VStack spacing={Spacing.m} modifiers={[listRowInsets({ top: Spacing.l, leading: 0, bottom: Spacing.l, trailing: 0 })]}>
      <ScrollView axes="horizontal" modifiers={[scrollTargetBehavior('paging'), scrollIndicators('hidden'), scrollPosition(position, { onChange: (at) => at && setPage(at) })]}>
        <HStack spacing={0} alignment="top" modifiers={[scrollTargetLayout()]}>
          {pageNames.map((name) => {
            const Page = pages[name];
            return (
              <VStack key={name} spacing={Spacing.l} modifiers={[padding({ horizontal: Spacing.l }), containerRelativeFrame({ axes: 'horizontal' }), id(name)]}>
                <Page progress={progress} />
              </VStack>
            );
          })}
        </HStack>
      </ScrollView>
      <HStack spacing={Spacing.s} modifiers={[accessibilityHidden(true)]}>
        {pageNames.map((name) => (
          <Circle key={name} modifiers={[foregroundStyle(name === page ? Ink.secondary : Ink.quaternary), frame({ width: IconSize.dot, height: IconSize.dot })]} />
        ))}
      </HStack>
    </VStack>
  );
}

type PageProps = { progress: Progress };

function PageTitle({ children, method }: { children: string; method?: MethodId }) {
  return (
    <HStack spacing={Spacing.xs}>
      <Text modifiers={[Type.pageTitle, foregroundStyle(Ink.secondary), multilineTextAlignment('center')]}>{children}</Text>
      {method ? <MethodInfoButton method={method} /> : null}
    </HStack>
  );
}

function Choice<T extends string>({ options, selected, onChange }: { options: Record<T, string>; selected: T; onChange: (option: T) => void }) {
  return (
    <Picker selection={selected} onSelectionChange={onChange} modifiers={[pickerStyle('segmented'), labelsHidden(), fixedSize()]}>
      {(Object.keys(options) as T[]).map((option) => (
        <Text key={option} modifiers={[tag(option)]}>
          {options[option]}
        </Text>
      ))}
    </Picker>
  );
}

// MARK: - Pages

function TargetsPage({ progress }: PageProps) {
  const [day, setDay] = useState<number>();
  if (!progress.dietPlan) {
    return (
      <>
        <PageTitle method="macro-split">{t('targetChartTitle')}</PageTitle>
        <ContentUnavailableView title={t('targetChartNoPlan')} systemImage={Symbol.goal} description={t('targetChartNoPlanMessage')} />
      </>
    );
  }
  const { rows, ...week } = targetWeek(progress, day);
  return (
    <>
      <PageTitle method="macro-split">{t('targetChartTitle')}</PageTitle>
      <TargetGrid
        {...week}
        rows={rows.map(({ macro, ...row }) => ({ ...row, symbol: Symbol[macro], color: Colors.metric[macro] }))}
        selectedDay={day}
        // The day's own press shows the week again.
        onDayPress={(pressed) => setDay(pressed === day ? undefined : pressed)}
      />
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), multilineTextAlignment('center')]}>{t('targetChartKey')}</Text>
    </>
  );
}

const barMacros = ['protein', 'fat', 'carbs'] as const satisfies readonly Macro[];

function NutritionPage({ progress }: PageProps) {
  const [shows, setShows] = useState<'consumed' | 'remaining'>('consumed');
  const eaten = progress.eatenOn(progress.today);
  const target = progress.dietPlan && planDayTarget(progress.dietPlan.days, progress.today);
  const aim = target?.calories || undefined;
  const isLeft = shows === 'remaining';
  const fraction = aim ? macroProgress(eaten.calories, aim) : 0;
  const names = { consumed: t('carouselConsumed'), remaining: t('carouselRemaining') };
  const figures = { consumed: formatNumber(eaten.calories), remaining: aim ? formatNumber(Math.max(aim - eaten.calories, 0)) : format.placeholder };
  const other = isLeft ? 'consumed' : 'remaining';
  return (
    <>
      <PageTitle>{t('carouselDailyNutrition')}</PageTitle>
      <Choice options={names} selected={shows} onChange={setShows} />
      <HStack>
        <Figure value={figures[other]} label={names[other]} />
        <ZStack modifiers={[frame({ width: ChartSize.gauge, height: ChartSize.gauge }), accessibilityElement('ignore'), accessibilityLabel(names[shows]), accessibilityValue(`${figures[shows]} kcal`)]}>
          <Ring from={isLeft ? fraction : 0} to={isLeft ? 1 : fraction} sweep={0.75} color={Colors.metric.calories} lineWidth={ChartSize.stroke} />
          <VStack modifiers={[padding({ all: Spacing.xl })]}>
            <Text modifiers={[Type.display, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5)]}>{figures[shows]}</Text>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{names[shows]}</Text>
          </VStack>
        </ZStack>
        <Figure value={aim ? formatNumber(aim) : format.placeholder} label={t('carouselTarget')} />
      </HStack>
      <HStack spacing={Spacing.l}>
        {barMacros.map((macro) => {
          const grams = macroOf(macro, eaten);
          const goal = target && macroOf(macro, target);
          const amount = isLeft ? Math.max((goal ?? 0) - grams, 0) : grams;
          const figure = goal === undefined ? format.grams(amount) : `${formatNumber(amount)} / ${format.grams(Math.round(goal))}`;
          return (
            <VStack key={macro} spacing={Spacing.xs} modifiers={[accessibilityElement('ignore'), accessibilityLabel(t(macroName[macro])), accessibilityValue(figure)]}>
              <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t(macroName[macro])}</Text>
              <ProgressView value={goal ? macroProgress(amount, goal) : 0} modifiers={[tint(Colors.metric[macro])]} />
              <Text modifiers={[Type.metricSmall, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.75)]}>{figure}</Text>
            </VStack>
          );
        })}
      </HStack>
    </>
  );
}

/** A figure given an equal share of its row. */
const Figure = ({ value, label }: { value: string; label: string }) => (
  <VStack modifiers={[frame({ maxWidth: Infinity })]}>
    <Stat value={value} label={label} alignment="center" />
  </VStack>
);

const energyDays = 30;

function EnergyPage({ progress }: PageProps) {
  const [against, setAgainst] = useState<'expenditure' | 'targets'>('expenditure');
  const names = { expenditure: t('expenditureTitle'), targets: t('carouselTargets') };
  const { on } = progress.expenditure();
  const plan = progress.dietPlan;
  const days = lastDays(progress.today, energyDays).map((day) => ({
    at: startOfDay(day),
    intake: progress.eatenOn(day).calories,
    comparison: against === 'expenditure' ? on(day) : plan && planDayTarget(plan.days, day)?.calories,
  }));
  const averages = comparedAverages(days);
  const figures = averages && {
    intake: format.kcal(averages.intake),
    comparison: format.kcal(averages.comparison),
    difference: format.kcal(averages.intake - averages.comparison),
  };
  return (
    <>
      <PageTitle method="energy-balance">{t('energyBalanceTitle')}</PageTitle>
      <Choice options={names} selected={against} onChange={setAgainst} />
      <VStack alignment="trailing" spacing={Spacing.xs}>
        <ChartThumbnail
          kind="combo"
          height={ChartSize.wide}
          label={`${t('energyBalanceTitle')}, ${t('carouselLastDays', { count: energyDays })}`}
          value={figures ? t('energyBalanceChartValue', { intake: figures.intake, expenditure: figures.comparison }) : t('progressNoData')}
          series={[
            { name: t('expenditureIntake'), color: Colors.metric.calories, readings: days.map(({ at, intake }) => ({ at, value: intake })) },
            {
              name: names[against],
              color: against === 'expenditure' ? Colors.metric.expenditure : Colors.accent,
              isLine: true,
              readings: days.flatMap(({ at, comparison }) => (comparison === undefined ? [] : { at, value: comparison })),
            },
          ]}
        />
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('carouselLastDays', { count: energyDays })}</Text>
      </VStack>
      <HStack alignment="top">
        <Figure value={figures?.intake ?? format.placeholder} label={t('progressNutritionHeader')} />
        <Sign>−</Sign>
        <Figure value={figures?.comparison ?? format.placeholder} label={names[against]} />
        <Sign>=</Sign>
        <Figure value={figures?.difference ?? format.placeholder} label={t('carouselDifference')} />
      </HStack>
    </>
  );
}

const Sign = ({ children }: { children: string }) => <Text modifiers={[Type.metricSmall, foregroundStyle(Ink.secondary), accessibilityHidden(true)]}>{children}</Text>;

function WorkoutsPage({ progress }: PageProps) {
  const [shows, setShows] = useState<'program' | 'all'>('program');
  const { mesocycle } = progress;
  const done = workoutTally(workoutsThisWeek(progress, shows === 'program' ? mesocycle?.id : undefined), progress.muscles());
  const planned = mesocycle && plannedTally(mesocycle);
  const ring = (figure: keyof Tally, title: string, color: (typeof Colors.metric)[keyof typeof Colors.metric], size: number) => (
    <TallyRing title={title} value={done[figure]} target={planned?.[figure]} color={color} size={size} />
  );
  return (
    <>
      <PageTitle>{t('carouselWeeklyWorkouts')}</PageTitle>
      {mesocycle ? <Choice options={{ program: t('carouselActiveProgram'), all: t('carouselAllWorkouts') }} selected={shows} onChange={setShows} /> : null}
      <HStack alignment="top" spacing={Spacing.s}>
        {ring('muscles', t('carouselMuscles'), Colors.metric.muscleGroups, ChartSize.ring)}
        {ring('sets', t('statSets'), Colors.metric.workouts, ChartSize.largeRing)}
        {ring('exercises', t('progressExercises'), Colors.metric.exercises, ChartSize.ring)}
      </HStack>
    </>
  );
}

type TallyRingProps = { title: string; value: number; target?: number; color: (typeof Colors.metric)[keyof typeof Colors.metric]; size: number };

function TallyRing({ title, value, target, color, size }: TallyRingProps) {
  const figure = formatNumber(value, 1);
  return (
    <VStack
      spacing={Spacing.m}
      modifiers={[
        frame({ maxWidth: Infinity }),
        accessibilityElement('ignore'),
        accessibilityLabel(title),
        accessibilityValue(target ? t('progressOfTarget', { current: figure, target: formatNumber(target) }) : figure),
      ]}>
      <ZStack modifiers={[frame({ width: size, height: size })]}>
        <Ring to={target ? value / target : 0} color={color} lineWidth={ChartSize.stroke} />
        <VStack modifiers={[padding({ all: Spacing.l })]}>
          <Text modifiers={[Type.metricLarge, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5)]}>{figure}</Text>
          {target ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1), minimumScaleFactor(0.5)]}>{t('carouselLeft', { count: Math.max(target - value, 0) })}</Text> : null}
        </VStack>
      </ZStack>
      <VStack spacing={Spacing.xxs}>
        <Text modifiers={[lineLimit(1), minimumScaleFactor(0.75)]}>{title}</Text>
        {target ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('carouselRingTarget', { count: target })}</Text> : null}
      </VStack>
    </VStack>
  );
}

const recordMethod: Partial<Record<RecordKind, MethodId>> = { volume: 'training.tonnage', oneRepMax: 'training.e1rm' };

function RecordsPage({ progress }: PageProps) {
  const [kind, setKind] = useState<RecordKind>('volume');
  const records = recentRecords(kind, progress.finished());
  const most = Math.max(1, ...records.map(({ value }) => value));
  return (
    <>
      <PageTitle method={recordMethod[kind]}>{t('carouselRecentRecords')}</PageTitle>
      <Choice options={{ volume: t('carouselVolume'), reps: t('carouselReps'), oneRepMax: t('carouselOneRepMax') }} selected={kind} onChange={setKind} />
      {records.length === 0 ? (
        <ContentUnavailableView title={t('carouselNoRecords')} systemImage={Symbol.personalRecord} description={t('carouselNoRecordsMessage')} />
      ) : (
        <VStack spacing={Spacing.s}>
          {records.map(({ templateId, name, value }) => {
            const figure = kind === 'reps' ? t('repCount', { count: value }) : format.weight(value, progress.weightUnit);
            return (
              <VStack key={templateId} spacing={Spacing.xxs} modifiers={[accessibilityElement('ignore'), accessibilityLabel(name), accessibilityValue(figure)]}>
                <HStack modifiers={[Type.rowDetail, lineLimit(1)]}>
                  <Text>{name}</Text>
                  <Spacer />
                  <Text modifiers={[monospacedDigit(), foregroundStyle(Ink.secondary)]}>{figure}</Text>
                </HStack>
                <ProgressView value={value / most} modifiers={[tint(Colors.personalRecord)]} />
              </VStack>
            );
          })}
        </VStack>
      )}
    </>
  );
}
