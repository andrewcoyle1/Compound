import { Button, HStack, Image, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  accessibilityHidden, background, buttonStyle, clipShape, contentShape, foregroundStyle, frame, layoutPriority, lineLimit, listRowBackground, listRowInsets,
  listRowSeparator, minimumScaleFactor, monospacedDigit, multilineTextAlignment, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { ChartThumbnail, HabitThumbnail, ProgressThumbnail } from '@/design/charts';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, Ink, Radius, Spacing, Type, cardHeight } from '@/design/tokens';
import { CardGrid } from '@/design/views';
import { useNavigation } from '@/navigation';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { type Card, type Line, type Metric, cardOf } from './metrics';
import type { Progress } from './progress';

/** A row of a list that draws its own cards. */
export const cardRow = [listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 }), listRowBackground(Colors.clear), listRowSeparator('hidden')];
export const tile = [padding({ all: Spacing.l }), background(Colors.surface), clipShape('roundedRectangle', Radius.xl)];

export const seriesOf = (series: readonly Line[]) =>
  series.map(({ name, tint, points, isLine }) => ({ name, color: Colors.metric[tint], readings: points, isLine }));

/** The metrics as cards, each opening its own screen; `empty` in their place when there are none. */
export function MetricCards({ metrics, progress, empty }: { metrics: readonly Metric[]; progress: Progress; empty: string }) {
  return (
    <CardGrid modifiers={cardRow}>
      {metrics.length > 0 ? (
        metrics.map((metric) => <MetricCard key={JSON.stringify(metric)} metric={metric} card={cardOf(metric, progress)} />)
      ) : (
        <VStack modifiers={[frame({ maxWidth: Infinity, minHeight: cardHeight }), ...tile]}>
          <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), multilineTextAlignment('center')]}>{empty}</Text>
        </VStack>
      )}
    </CardGrid>
  );
}

/** A card's title, chart and figure. `trailing` is beside the figure, and `room` is kept clear beside the title. */
export function CardFace({ card, trailing, room = 0 }: { card: Card; trailing?: ReactNode; room?: number }) {
  return (
    <VStack alignment="leading" spacing={Spacing.s} modifiers={[frame({ maxWidth: Infinity, minHeight: cardHeight, alignment: 'topLeading' }), ...tile, contentShape(shapes.rectangle())]}>
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[padding({ trailing: room })]}>
        <Text modifiers={[Type.sectionTitle, lineLimit(1), minimumScaleFactor(0.75)]}>{card.title}</Text>
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{card.subtitle}</Text>
      </VStack>
      <CardChart card={card} />
      <Spacer minLength={0} />
      <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
        <Text modifiers={[Type.metric, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.75), layoutPriority(1)]}>{card.value}</Text>
        {card.unit ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{card.unit}</Text> : null}
        <Spacer minLength={0} />
        {trailing}
      </HStack>
    </VStack>
  );
}

function MetricCard({ metric, card }: { metric: Metric; card: Card }) {
  const { push } = useNavigation();
  return (
    // The ⓘ is beside the card's button, not in it: a button can't hold another.
    <ZStack alignment="topTrailing">
      <Button onPress={() => push({ screen: 'metric', metric })} modifiers={[buttonStyle('plain')]}>
        <CardFace
          card={card}
          room={card.method ? Spacing.xl : 0}
          trailing={<Image systemName={Symbol.chevron} modifiers={[Type.labelStrong, foregroundStyle(Ink.tertiary), accessibilityHidden(true)]} />}
        />
      </Button>
      {card.method ? (
        <VStack modifiers={[padding({ all: Spacing.l })]}>
          <MethodInfoButton method={card.method} />
        </VStack>
      ) : null}
    </ZStack>
  );
}

function CardChart({ card: { chart, tint, title, value, unit = '', spoken = `${value} ${unit}`.trim() } }: { card: Card }) {
  const shared = { height: ChartSize.card, label: title, value: spoken, color: Colors.metric[tint] };
  switch (chart.kind) {
    case 'progress':
      return <ProgressThumbnail {...shared} amount={chart.value} target={chart.target} maximum={chart.maximum} />;
    case 'habit':
      return <HabitThumbnail {...shared} days={chart.days} />;
    default:
      return <ChartThumbnail height={shared.height} label={title} value={spoken} kind={chart.kind} series={seriesOf(chart.series)} />;
  }
}
