import type { ViewModifier } from '@expo/ui/swift-ui/modifiers';
import { requireNativeModule, requireNativeView } from 'expo';
import { Children, type ComponentType, type ReactElement, type ReactNode, isValidElement } from 'react';
import type { ColorValue } from 'react-native';

import { t } from '@/l10n';

import { Colors, ContentWidth, PhotoSize, PlateSize, Radius, Spacing, StageSize } from './tokens';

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
  /** The day picked. Without one the strip opens on today, and highlights nothing. */
  day?: string;
  markers: readonly DayMarker[];
  onDayChange: (day: string) => void;
  /** The month calendar. */
  isExpanded: boolean;
  onExpandedChange: (isExpanded: boolean) => void;
  showsStrip?: boolean;
  /** Days as rings that fill toward a goal, the last seven at first. Otherwise capsules, by the week. */
  showsRings?: boolean;
};

const NativeCalendarStrip: ComponentType<{
  selectedDay?: string;
  showsSelection: boolean;
  showsStrip: boolean;
  showsRings: boolean;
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
export const CalendarStrip = ({ day, markers, onDayChange, isExpanded, onExpandedChange, showsStrip = true, showsRings = false }: CalendarStripProps) => (
  <NativeCalendarStrip
    selectedDay={day}
    showsSelection={day !== undefined}
    showsStrip={showsStrip}
    showsRings={showsRings}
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

const NativeFootButton: ComponentType<{ isBar: boolean; children: ReactNode }> = requireNativeView('CompoundViews', 'FootButtonView');

/** A screen's one `button`, over the foot of the one view given as `children`. Several buttons, or text, make a bar (`isBar`), under which the view blurs. */
export function FootButton({ button, isBar = false, children }: { button: ReactElement | undefined; isBar?: boolean; children: ReactElement }) {
  if (!button) return children;
  return (
    <NativeFootButton isBar={isBar}>
      {button}
      {children}
    </NativeFootButton>
  );
}

/** A sheet's content. While `isLocked` a swipe can't close it, for a form that would be lost. */
export const SheetLock: ComponentType<{ isLocked: boolean; children: ReactNode }> = requireNativeView('CompoundViews', 'SheetLockView');

/** A searchable view. Its search field opens each time `requests` goes up. */
export const SearchFocus: ComponentType<{ requests: number; children: ReactNode }> = requireNativeView('CompoundViews', 'SearchFocusView');

const NativeReadableWidth: ComponentType<{ maximum: number; children: ReactNode }> = requireNativeView('CompoundViews', 'ReadableWidthView');

/** A screen whose content stays a comfortable width in the middle of an iPad's. A dashboard has more across, so it takes more. */
export const ReadableWidth = ({ isDashboard = false, children }: { isDashboard?: boolean; children: ReactNode }) => (
  <NativeReadableWidth maximum={isDashboard ? ContentWidth.dashboard : ContentWidth.readable}>{children}</NativeReadableWidth>
);

const NativeStageScreen: ComponentType<{ radius: number; children: ReactNode }> = requireNativeView('CompoundViews', 'StageScreenView');

/** One big thing over a list's sections: `stage` fills the top of the screen, and `children` are cards under it, in two columns on an iPad. */
export const StageScreen = ({ stage, children }: { stage: ReactElement; children: ReactNode }) => (
  <NativeStageScreen radius={StageSize.radius}>
    {stage}
    {children}
  </NativeStageScreen>
);

export type RibbonMoment = {
  id: string;
  symbol: string;
  label: string;
  /** What VoiceOver says it is, and how it stands. */
  spoken: string;
  value: string;
  isDone: boolean;
  /** How far along it is, 0 to 1. */
  fraction?: number;
};
type RibbonProps = { moments: RibbonMoment[]; selected: string; /** How many are behind now. */ behind: number };

const NativeRibbon: ComponentType<RibbonProps & { onMomentPressed: (event: { nativeEvent: { id: string } }) => void }> = requireNativeView('CompoundViews', 'RibbonView');

/** A day's moments as circles on a line, one of them picked. */
export const Ribbon = ({ onPick, ...props }: RibbonProps & { onPick: (id: string) => void }) => (
  <NativeRibbon {...props} onMomentPressed={({ nativeEvent }) => onPick(nativeEvent.id)} />
);

type EntranceProps = {
  /** How far to the right of its place it starts, or to the left when less than 0. */
  from?: number;
  /** How far below it. */
  rise?: number;
  /** How long it waits, in seconds. */
  delay?: number;
  children: ReactNode;
};

/** Its children fading in as they settle into place, once, when they are first put up. With Reduce Motion they only fade. */
export const Entrance: ComponentType<EntranceProps> = requireNativeView('CompoundViews', 'EntranceView');

/** A bar like the system's, filling from empty when it is put up and moving when its value changes. What `value` has over `base` would only be added, and is fainter. */
export const FillBar: ComponentType<{ value: number; base?: number; color: ColorValue }> = requireNativeView('CompoundViews', 'FillBarView');

/** A part for each macro, in its color, drawn from the leading end when it is put up. */
export const MacroBar: ComponentType<{ parts: number[]; colors: ColorValue[]; delay?: number }> = requireNativeView('CompoundViews', 'MacroBarView');

/** Something small that pops into place when it is put up, a moment after what it is about has moved. */
export const PopIn: ComponentType<{ /** How long it waits, in seconds. */ delay?: number; children: ReactNode }> = requireNativeView('CompoundViews', 'PopInView');

const NativePlatesScreen: ComponentType<{ page: string; radius: number; children: ReactNode }> = requireNativeView('CompoundViews', 'PlatesScreenView');

/** A scrolling screen over a card at its foot, which the tab bar sits on. It goes back to the top when `page` changes. */
export const PlatesScreen = ({ page, foot, children }: { page: string; foot: ReactElement; children: ReactNode }) => (
  <NativePlatesScreen page={page} radius={PlateSize.footRadius}>
    {foot}
    {children}
  </NativePlatesScreen>
);

const NativePlateGrid: ComponentType<{ spacing: number; children: ReactNode }> = requireNativeView('CompoundViews', 'PlateGridView');

/** Cards two across, as tall as one another in a row, and more as the screen widens; one across at the largest text sizes. */
export const PlateGrid = ({ children }: { children: ReactNode }) => <NativePlateGrid spacing={Spacing.s}>{children}</NativePlateGrid>;

type PlateProps = {
  /** What a `PlatePage` opens out of it by. */
  plateId?: string;
  /** Only outlined: something to add. */
  isGhost?: boolean;
  /** Fills from the corner where a ghost has its +, when it is put up. */
  pours?: boolean;
  /** How long it waits to, in seconds. */
  delay?: number;
  children: ReactNode;
};
const NativePlate: ComponentType<PlateProps & { radius: number }> = requireNativeView('CompoundViews', 'PlateView');

/** A card in a `PlateGrid`. */
export const Plate = (props: PlateProps) => <NativePlate radius={Radius.xl} {...props} />;

/** A pushed page that opens out of its `Plate` and closes back into it. */
export const PlatePage: ComponentType<{ plateId: string; children: ReactNode }> = requireNativeView('CompoundViews', 'PlatePageView');

type TrayScreenProps = {
  /** It goes back to the top when this changes. */
  page: string;
  header: ReactElement;
  foot: ReactElement;
  /** What the foot holds: its card grows or shrinks when this changes. */
  footHolds: string;
  /** On its way out: the page sinks again. */
  isLeaving: boolean;
  children: ReactNode;
};
const NativeTrayScreen: ComponentType<{ page: string; foot: string; isLeaving: boolean; radius: number; children: ReactNode }> = requireNativeView('CompoundViews', 'TrayScreenView');

/** A page that rises behind the card at its foot, over a screen with a card there too, so the card seems to stay. */
export const TrayScreen = ({ page, header, foot, footHolds, isLeaving, children }: TrayScreenProps) => (
  <NativeTrayScreen page={page} foot={footHolds} isLeaving={isLeaving} radius={PlateSize.footRadius}>
    {header}
    {foot}
    {children}
  </NativeTrayScreen>
);

const NativeTile: ComponentType<{ isOn: boolean; delay?: number; radius: number; children: ReactNode }> = requireNativeView('CompoundViews', 'TileView');

/** A card to pick, outlined while it is on. */
export const Tile = (props: { isOn: boolean; /** How long the outline waits, in seconds. */ delay?: number; children: ReactNode }) => <NativeTile radius={Radius.xl} {...props} />;

type LiftProps = {
  /** What another can come from it by. */
  name?: string;
  /** Another's name, or "screen" for all of it. */
  from?: string;
  /** It comes from there each time this changes. Left out, it does when it is put up. */
  move?: number;
  children: ReactNode;
};
/** Something that moves into its place from where another was, in that one's size. */
export const Lift: ComponentType<LiftProps> = requireNativeView('CompoundViews', 'LiftView');

const NativeFlow: ComponentType<{ spacing: number; children: ReactNode; modifiers?: ViewModifier[] }> = requireNativeView('CompoundViews', 'FlowView');

/** Its children in rows, wrapping like words. */
export const Flow = NativeFlow;

const NativeCardGrid: ComponentType<{ children: ReactNode; narrowest?: number; spacing?: number; modifiers?: ViewModifier[] }> = requireNativeView('CompoundViews', 'CardGridView');

/** Cards two across, and more as the screen widens; one across at the largest text sizes. */
export const CardGrid = (props: { children: ReactNode; modifiers?: ViewModifier[] }) => <NativeCardGrid {...props} />;

/** Photos in as many columns as fit. */
export const PhotoGrid = ({ children }: { children: ReactNode }) => (
  <NativeCardGrid narrowest={PhotoSize.narrowest} spacing={Spacing.s}>
    {children}
  </NativeCardGrid>
);

type RingProps = {
  /** Where the filled part starts and ends, 0 to 1. */
  from?: number;
  to: number;
  /** How much of a circle it is. Less than 1 leaves a gap at the foot, as on a gauge. */
  sweep?: number;
  color: ColorValue;
  lineWidth?: number;
  modifiers?: ViewModifier[];
};

/** A ring over its track. */
export const Ring: ComponentType<RingProps> = requireNativeView('CompoundViews', 'RingView');

const NativeTimerBar: ComponentType<{ from: string; to: string }> = requireNativeView('CompoundViews', 'TimerBarView');

/** A line that fills between two times, in the tint. */
export const TimerBar = ({ from, to }: { from: Date; to: Date }) => <NativeTimerBar from={from.toISOString()} to={to.toISOString()} />;

export type TargetRow = {
  symbol: string;
  color: ColorValue;
  /** Seven of each, from the week's first day. */
  eaten: number[];
  targets: number[];
  /** Said by VoiceOver for each day. */
  dayLabels: string[];
  dayValues: string[];
  /** The figures at the row's end, and what VoiceOver says for them. */
  amount: string;
  target: string;
  summaryLabel: string;
  summaryValue: string;
};
type TargetGridProps = { rows: TargetRow[]; /** Their letters. */ days: string[]; today: number; selectedDay?: number; onDayPress: (day: number) => void };

const NativeTargetGrid: ComponentType<{
  rows: TargetRow[];
  days: string[];
  today: number;
  selectedDay?: number;
  weekLabel: string;
  showsDayHint: string;
  showsWeekHint: string;
  onDayPressed: (event: { nativeEvent: { day: number } }) => void;
}> = requireNativeView('CompoundViews', 'TargetGridView');

/** A week's eating against its targets, a column a day. */
export const TargetGrid = ({ onDayPress, ...props }: TargetGridProps) => (
  <NativeTargetGrid
    {...props}
    weekLabel={t('targetChartWeek')}
    showsDayHint={t('targetChartShowsDay')}
    showsWeekHint={t('targetChartShowsWeek')}
    onDayPressed={({ nativeEvent }) => onDayPress(nativeEvent.day)}
  />
);

export type ScannerStatus = 'ready' | 'denied' | 'unavailable';
type FoodScannerViewProps = {
  mode: 'barcode' | 'label';
  isScanning: boolean;
  isTorchOn: boolean;
  /** A barcode, once each time scanning starts; or a label's text, twice a second. */
  onRead: (text: string) => void;
  onStatusChange: (status: ScannerStatus, hasTorch: boolean) => void;
};

const NativeFoodScanner: ComponentType<{
  mode: 'barcode' | 'label';
  isScanning: boolean;
  isTorchOn: boolean;
  onRead: (event: { nativeEvent: { text: string } }) => void;
  onStatus: (event: { nativeEvent: { status: ScannerStatus; hasTorch: boolean } }) => void;
}> = requireNativeView('CompoundViews', 'FoodScannerView');

/** The live camera, reading a barcode or a nutrition label. It asks for access when first shown. */
export const FoodScannerView = ({ onRead, onStatusChange, ...props }: FoodScannerViewProps) => (
  <NativeFoodScanner {...props} onRead={({ nativeEvent }) => onRead(nativeEvent.text)} onStatus={({ nativeEvent }) => onStatusChange(nativeEvent.status, nativeEvent.hasTorch)} />
);

type StorePlansProps = { ids: string[]; title: string; subtitle: string; onStart: (id: string) => void; onEnd: (ending: { id: string; ending: 'bought' | 'pending' | 'cancelled' | 'failed'; reason?: string }) => void };

const NativeStorePlans: ComponentType<{
  ids: string[];
  title: string;
  subtitle: string;
  onStart: (event: { nativeEvent: { id: string } }) => void;
  onEnd: (event: { nativeEvent: Parameters<StorePlansProps['onEnd']>[0] }) => void;
}> = requireNativeView('CompoundViews', 'StorePlansView');

/** The App Store's own subscription screen, which sells the plans itself. */
export const StorePlans = ({ onStart, onEnd, ...props }: StorePlansProps) => (
  <NativeStorePlans {...props} onStart={({ nativeEvent }) => onStart(nativeEvent.id)} onEnd={({ nativeEvent }) => onEnd(nativeEvent)} />
);

/** The text in a photo on the device, from the top down. */
export const readText = (photo: string): Promise<string> => requireNativeModule<{ readText: (photo: string) => Promise<string> }>('CompoundViews').readText(photo);
