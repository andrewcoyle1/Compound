import { accessibilityElement, accessibilityLabel, accessibilityValue, type ViewModifier } from '@expo/ui/swift-ui/modifiers';
import { requireNativeView } from 'expo';
import type { ComponentType, ReactNode } from 'react';
import type { ColorValue } from 'react-native';

/**
 * The SwiftUI app's charts: the same Swift package (QuickCharts), through the local module in `modules/charts/`.
 */

export type Reading = { at: Date; value: number; /** The band around it. */ lower?: number; upper?: number };
export type Series = {
  /** Shown in the header and the callout; unique within a chart. */
  name: string;
  readings: readonly Reading[];
  color: ColorValue;
  /** In a combo chart, a line over the other series' bars. */
  isLine?: boolean;
};
type ChartProps = {
  title: string;
  kind?: 'line' | 'bar' | 'stackedBar' | 'combo';
  series: readonly Series[];
  /** Readings are a day's total, added up and summed up as a daily average, not averaged. */
  isTotal?: boolean;
  unit?: string;
  decimals?: number;
  goal?: number;
  height?: number;
};
/** A row under a chart; tapping one with a `day` marks that day on the chart. */
export type ChartRow = { title: string; value: string; unit?: string; day?: Date };

const NativeChart: ComponentType<{ chart: object }> = requireNativeView('CompoundCharts', 'SeriesChartView');
const NativeScreen: ComponentType<{ chart: object; rows: object[]; moreRows: object[]; children?: ReactNode }> = requireNativeView('CompoundCharts', 'ChartScreenView');
const NativeThumbnail: ComponentType<{ kind: string; series: object[]; goal?: number; height?: number; modifiers?: ViewModifier[] }> = requireNativeView('CompoundCharts', 'ThumbnailView');

const nativeSeries = (series: readonly Series[]) => series.map((one) => ({ ...one, readings: one.readings.map((reading) => ({ ...reading, at: reading.at.getTime() })) }));
const nativeChart = ({ series, ...chart }: ChartProps) => ({ ...chart, series: nativeSeries(series) });
const nativeRows = (rows: readonly ChartRow[]) => rows.map(({ day, ...row }) => ({ ...row, ...(day ? { day: day.getTime() } : {}) }));

/** A chart to scroll and inspect, with its range picker, in a list row. */
export const SeriesChart = (props: ChartProps) => <NativeChart chart={nativeChart(props)} />;

type ChartScreenProps = ChartProps & { rows?: readonly ChartRow[]; moreRows?: readonly ChartRow[]; children?: ReactNode };

/** A whole screen about one chart, as in Health: the chart, its rows, then `children`, which are list sections. */
export const ChartScreen = ({ rows = [], moreRows = [], children, ...chart }: ChartScreenProps) => (
  <NativeScreen chart={nativeChart(chart)} rows={nativeRows(rows)} moreRows={nativeRows(moreRows)}>
    {children}
  </NativeScreen>
);

type ThumbnailProps = { kind?: 'line' | 'bars' | 'combo'; series: readonly Series[]; goal?: number; height?: number; /** What VoiceOver says it shows. */ label: string; value: string };

/** A small chart that takes no touches, for a card that opens the full one. */
export const ChartThumbnail = ({ kind = 'line', series, label, value, ...rest }: ThumbnailProps) => (
  <NativeThumbnail
    {...rest}
    kind={kind}
    series={nativeSeries(series)}
    modifiers={[accessibilityElement('ignore'), accessibilityLabel(label), accessibilityValue(value)]}
  />
);
