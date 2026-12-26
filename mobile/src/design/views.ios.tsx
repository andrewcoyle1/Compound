import type { ViewModifier } from '@expo/ui/swift-ui/modifiers';
import { requireNativeView } from 'expo';
import { Children, type ComponentType, type ReactNode, isValidElement } from 'react';
import type { ColorValue } from 'react-native';

import { t } from '@/l10n';

import { Colors } from './tokens';

/** SwiftUI views Expo UI has none of its own for, from the local module in `modules/views/`. */

/** What a day on the calendar is marked with. */
export type DayMarker = {
  /** `yyyy-MM-dd` */
  day: string;
  /** Said by VoiceOver. */
  spoken: string;
} & (
  | { /** Of a goal, 0 to 1. */ fraction: number; state: 'logged' | 'progress' | 'met' | 'over' }
  /** One stroke around the day for each. */
  | { strokes: ColorValue[] }
);

type CalendarStripProps = {
  day: string;
  markers: readonly DayMarker[];
  onDayChange: (day: string) => void;
  /** The month calendar. */
  isExpanded: boolean;
  onExpandedChange: (isExpanded: boolean) => void;
  showsStrip?: boolean;
};

const NativeCalendarStrip: ComponentType<{
  selectedDay: string;
  showsStrip: boolean;
  markers: readonly DayMarker[];
  isExpanded: boolean;
  progressColor: ColorValue;
  title: string;
  todayLabel: string;
  closeLabel: string;
  onDaySelected: (event: { nativeEvent: { day: string } }) => void;
  onExpandedChange: (event: { nativeEvent: { isExpanded: boolean } }) => void;
}> = requireNativeView('CompoundViews', 'CalendarStripView');

/** A week of days to pick from, and the month calendar it opens into. */
export const CalendarStrip = ({ day, markers, onDayChange, isExpanded, onExpandedChange, showsStrip = true }: CalendarStripProps) => (
  <NativeCalendarStrip
    selectedDay={day}
    showsStrip={showsStrip}
    markers={markers}
    isExpanded={isExpanded}
    progressColor={Colors.metric.calories}
    title={t('calendarTitle')}
    todayLabel={t('calendarToday')}
    closeLabel={t('socialClose')}
    onDaySelected={({ nativeEvent }) => onDayChange(nativeEvent.day)}
    onExpandedChange={({ nativeEvent }) => onExpandedChange(nativeEvent.isExpanded)}
  />
);

const NativeTopBar: ComponentType<{ children: ReactNode }> = requireNativeView('CompoundViews', 'TopBarView');

/** `bar` pinned under the navigation bar, with the one view given as `children` scrolling beneath it. */
export function TopBar({ bar, children }: { bar: ReactNode; children: ReactNode }) {
  // The native view takes its first child as the bar, so there must be exactly one.
  if (__DEV__ && (!isValidElement(bar) || Children.count(bar) !== 1)) throw new Error('TopBar needs one view as its bar');
  return (
    <NativeTopBar>
      {bar}
      {children}
    </NativeTopBar>
  );
}

const NativeFlow: ComponentType<{ spacing: number; children: ReactNode; modifiers?: ViewModifier[] }> = requireNativeView('CompoundViews', 'FlowView');

/** Its children in rows, wrapping like words. */
export const Flow = NativeFlow;
