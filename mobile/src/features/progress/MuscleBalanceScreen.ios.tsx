import { Button, HStack, Image, List, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityHidden, accessibilityLabel, accessibilityValue, buttonStyle, contentShape, foregroundStyle, frame,
  lineLimit, listSectionSpacing, minimumScaleFactor, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, shapes, strokeBorder,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { type Muscle, VOLUME_BAND, type VolumeTier, volumeTier } from '@maths';

import { LoadFailure } from '@/data/LoadFailure';
import { addDays, startOfDay } from '@/day';
import { ChartThumbnail } from '@/design/charts';
import { LoadingView } from '@/design/components';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { CardGrid } from '@/design/views';
import { muscleName } from '@/features/library/exercises';
import { formatNumber, t } from '@/l10n';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { cardRow, tile } from './MetricCard';
import { setsText } from './metrics';
import { type Progress, muscleRegions, weeklySets } from './progress';
import { CardsHeader } from './ProgressScreen';
import { useProgress } from './useProgress';

/** A tier's word, what it means, and its mark. The color never says it alone. */
const tiers = {
  belowMaintenance: { name: 'tierBelowMaintenance', detail: 'tierBelowMaintenanceDetail', symbol: Symbol.reduce, tint: Colors.warning },
  maintaining: { name: 'tierMaintaining', detail: 'tierMaintainingDetail', symbol: Symbol.steady, tint: Colors.accent },
  productive: { name: 'tierProductive', detail: 'tierProductiveDetail', symbol: Symbol.success, tint: Colors.success },
  high: { name: 'tierHigh', detail: 'tierHighDetail', symbol: Symbol.increase, tint: Colors.warning },
} as const satisfies Record<VolumeTier, unknown>;

/** The last seven days' hard sets for every muscle, against the tiers of weekly volume. */
export function MuscleBalanceScreen() {
  const { hasFailed, progress } = useProgress();
  return (
    <Toolbar modifiers={[navigationTitle(t('muscleBalanceTitle')), navigationBarTitleDisplayMode('inline')]}>
      {hasFailed ? <LoadFailure title={t('progressLoadFailure')} /> : progress ? <Balance progress={progress} /> : <LoadingView />}
      <Toolbar.Content>
        <ToolbarItem placement="topBarTrailing">
          <MethodInfoButton method="volume.tiers" />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function Balance({ progress }: { progress: Progress }) {
  const [selected, setSelected] = useState<Muscle>();
  const weekly = weeklySets(progress);
  return (
    <List modifiers={[listSectionSpacing('compact')]}>
      {muscleRegions.map(({ title, muscles }) => (
        <Section
          key={title}
          header={<CardsHeader title={t(title)} />}
          footer={
            title === 'muscleRegionLower' ? (
              <HStack>
                <Text>{t('muscleBalanceFooter')}</Text>
                <MethodInfoButton method="volume.hardSets" />
              </HStack>
            ) : undefined
          }>
          <VStack spacing={Spacing.s} modifiers={cardRow}>
            <CardGrid>
              {muscles.map((muscle) => (
                <MuscleTile
                  key={muscle}
                  muscle={muscle}
                  sets={weekly[muscle].at(-1)!}
                  isSelected={muscle === selected}
                  onPress={picked(() => setSelected(muscle === selected ? undefined : muscle))}
                />
              ))}
            </CardGrid>
            {selected && muscles.includes(selected) ? <Trend muscle={selected} weeks={weekly[selected]} today={progress.today} /> : null}
          </VStack>
        </Section>
      ))}
    </List>
  );
}

function MuscleTile({ muscle, sets, isSelected, onPress }: { muscle: Muscle; sets: number; isSelected: boolean; onPress: () => void }) {
  const tier = tiers[volumeTier(sets)];
  const range = `${VOLUME_BAND.productiveLow}–${VOLUME_BAND.productiveHigh}`;
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityElement('ignore'),
        accessibilityLabel(`${muscleName(muscle)}, ${setsText(sets)}, ${t(tier.name)}`),
        accessibilityValue(t('muscleBalanceRange', { range })),
        accessibilityAddTraits(isSelected ? ['isButton', 'isSelected'] : ['isButton']),
      ]}>
      <HStack modifiers={[...tile, ...(isSelected ? [strokeBorder({ content: Colors.accent, style: { lineWidth: Spacing.xxs }, shape: 'roundedRectangle', cornerRadius: Radius.xl })] : []), contentShape(shapes.rectangle())]}>
        <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          <Text modifiers={[Type.rowDetailStrong, lineLimit(1), minimumScaleFactor(0.75)]}>{muscleName(muscle)}</Text>
          <Text modifiers={[Type.metric, monospacedDigit()]}>{setsText(sets)}</Text>
          <HStack spacing={Spacing.xs} modifiers={[Type.label, lineLimit(1), minimumScaleFactor(0.75)]}>
            <Image systemName={tier.symbol} modifiers={[Type.label, foregroundStyle(tier.tint), accessibilityHidden(true)]} />
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t(tier.name)}</Text>
          </HStack>
        </VStack>
      </HStack>
    </Button>
  );
}

function Trend({ muscle, weeks, today }: { muscle: Muscle; weeks: readonly number[]; today: string }) {
  const title = t('muscleBalanceTrendTitle', { muscle: muscleName(muscle) });
  const { detail } = tiers[volumeTier(weeks.at(-1)!)];
  return (
    <VStack alignment="leading" spacing={Spacing.s} modifiers={tile}>
      <Text modifiers={[Type.sectionTitle]}>{title}</Text>
      <ChartThumbnail
        height={ChartSize.trend}
        label={title}
        value={t('progressTrendChartValue', { first: formatNumber(weeks[0]!, 1), last: setsText(weeks.at(-1)!) })}
        series={[
          {
            name: t('statSets'),
            color: Colors.metric.muscleGroups,
            // Each week is plotted on the day it ends.
            readings: weeks.map((sets, index) => ({ at: startOfDay(addDays(today, -7 * (weeks.length - 1 - index))), value: sets })),
          },
        ]}
      />
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t(detail)}</Text>
    </VStack>
  );
}
