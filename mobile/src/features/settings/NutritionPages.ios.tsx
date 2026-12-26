import { Button, DatePicker, ProgressView, Section, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, foregroundStyle, monospacedDigit, padding } from '@expo/ui/swift-ui/modifiers';
import type { ComponentProps } from 'react';

import { EXPENDITURE, likelyRange } from '@maths';

import { useUserData } from '@/data/LiveProvider';
import { dayKeyOf, startOfDay } from '@/day';
import { ListRowButton } from '@/design/components';
import { CheckRow, PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing, Type } from '@/design/tokens';
import { useProgress } from '@/features/progress/useProgress';
import { hourName, kcal, weekdayName } from '@/format';
import { type MessageKey, t } from '@/l10n';
import type { FoodLogSettings, NutritionStrategySettings } from '@/models/nutrition';
import { useNavigation } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { DocumentPage } from './SettingsPage';
import { foodLog, strategy } from './documents';
import type { SettingsPageId } from './pages';
import { endHours, measurements, startHours, toggled } from './rules';

type Flags<T> = { [K in keyof T]: T[K] extends boolean ? K : never }[keyof T];
type FoodLogFlag = Flags<FoodLogSettings>;
type Toggle = { field: FoodLogFlag; title: MessageKey; detail?: MessageKey; systemImage?: ComponentProps<typeof ToggleRow>['systemImage'] };
type RowsProps = { rows: readonly Toggle[]; settings: FoodLogSettings; change: (change: Partial<FoodLogSettings>) => void };

const ToggleRows = ({ rows, settings, change }: RowsProps) =>
  rows.map(({ field, title, detail, systemImage }) => (
    <ToggleRow
      key={field}
      title={t(title)}
      subtitle={detail && t(detail)}
      systemImage={systemImage}
      isOn={settings[field]}
      onChange={(isOn) => change({ [field]: isOn })}
    />
  ));

const timelineToggles: readonly Toggle[] = [
  { field: 'showAddFoodsButton', title: 'foodLogSettingsAddFoods', detail: 'foodLogSettingsAddFoodsDetail', systemImage: Symbol.add },
  { field: 'showsFoodTimestamps', title: 'foodLogSettingsTimestamps', detail: 'foodLogSettingsTimestampsDetail', systemImage: Symbol.duration },
  { field: 'showHourlyMacroTotals', title: 'foodLogSettingsHourlyTotals', systemImage: Symbol.sum },
  { field: 'showCalendarWeekBanner', title: 'foodLogSettingsWeekBanner', systemImage: Symbol.calendar },
];
const searchToggles: readonly Toggle[] = [
  { field: 'showBrandedFoods', title: 'foodLogSettingsBranded' },
  { field: 'showOpenFoodFactsFoods', title: 'foodLogSettingsOpenFoodFacts' },
];
const autoTime: readonly Toggle[] = [{ field: 'autoSetCurrentTime', title: 'foodLogSettingsAutoTime', detail: 'foodLogSettingsAutoTimeDetail' }];
const quickAdd: readonly Toggle[] = [{ field: 'quickAddEnabled', title: 'foodLogSettingsQuickAdd', detail: 'foodLogSettingsQuickAddDetail' }];

export function FoodLogPage() {
  const { push } = useNavigation();
  const link = (page: SettingsPageId, title: MessageKey, detail: MessageKey) => (
    <ListRowButton title={t(title)} subtitle={t(detail)} onPress={() => push({ screen: 'settings', page })} />
  );
  const hours = (options: number[]) => options.map((hour) => ({ value: hour, label: hourName(hour) }));
  return (
    <DocumentPage title={t('foodLogSettingsTitle')} document={foodLog}>
      {(settings, change) => (
        <>
          <Section title={t('foodLogSettingsReportingHeader')}>
            <ToggleRow
              title={t('foodLogSettingsShowOverages')}
              subtitle={t(settings.showOverages ? 'foodLogSettingsOveragesOn' : 'foodLogSettingsOveragesOff')}
              isOn={settings.showOverages}
              onChange={(showOverages) => change({ showOverages })}
            />
          </Section>
          <Section title={t('foodLogSettingsTimelineHeader')}>
            <PickerRow
              title={t('foodLogSettingsStartHour')}
              options={hours(startHours(settings.endHour))}
              selected={settings.startHour}
              onChange={(startHour) => change({ startHour })}
            />
            <PickerRow
              title={t('foodLogSettingsEndHour')}
              options={hours(endHours(settings.startHour))}
              selected={settings.endHour}
              onChange={(endHour) => change({ endHour })}
            />
            <PickerRow
              title={t('foodLogSettingsTimestampSide')}
              options={[{ value: 'left', label: t('foodLogSettingsLeft') }, { value: 'right', label: t('foodLogSettingsRight') }]}
              selected={settings.timestampSide}
              onChange={(timestampSide) => change({ timestampSide })}
            />
            <ToggleRows rows={timelineToggles} settings={settings} change={change} />
          </Section>
          <Section title={t('foodLogSettingsSearchHeader')}>
            <ToggleRows rows={searchToggles} settings={settings} change={change} />
          </Section>
          <Section title={t('foodLogSettingsTilesHeader')}>
            {link('timelineTiles', 'foodLogSettingsTimelineTiles', 'foodLogSettingsTimelineTilesDetail')}
            {link('loggerTiles', 'foodLogSettingsLoggerTiles', 'foodLogSettingsLoggerTilesDetail')}
          </Section>
          <Section title={t('foodLogSettingsLoggerHeader')}>
            {link('loggerBanner', 'foodLogSettingsLoggerBanner', 'foodLogSettingsLoggerBannerDetail')}
            <ToggleRows rows={autoTime} settings={settings} change={change} />
            {link('measurements', 'foodLogSettingsFavourites', 'foodLogSettingsFavouritesDetail')}
            <ToggleRows rows={quickAdd} settings={settings} change={change} />
          </Section>
        </>
      )}
    </DocumentPage>
  );
}

const togglePages = {
  timelineTiles: {
    title: 'foodLogSettingsTimelineTiles',
    rows: [
      { field: 'showFoodImageInTimeline', title: 'timelineTilesImage', detail: 'timelineTilesImageDetail' },
      { field: 'showCaloriesInTimeline', title: 'timelineTilesCalories', detail: 'timelineTilesCaloriesDetail' },
      { field: 'showMacrosInTimeline', title: 'timelineTilesMacros', detail: 'timelineTilesMacrosDetail' },
    ],
  },
  loggerTiles: {
    title: 'foodLogSettingsLoggerTiles',
    rows: [
      { field: 'showFoodImageInLogger', title: 'loggerTilesImage', detail: 'loggerTilesImageDetail' },
      { field: 'showCaloriesInLogger', title: 'loggerTilesCalories', detail: 'loggerTilesCaloriesDetail' },
      { field: 'showMacrosInLogger', title: 'loggerTilesMacros', detail: 'loggerTilesMacrosDetail' },
      { field: 'showPortionInLogger', title: 'loggerTilesPortion', detail: 'loggerTilesPortionDetail' },
    ],
  },
  loggerBanner: {
    title: 'foodLogSettingsLoggerBanner',
    rows: [
      { field: 'showCaloriesRing', title: 'loggerBannerCalories', detail: 'loggerBannerCaloriesDetail' },
      { field: 'showProteinRing', title: 'loggerBannerProtein', detail: 'loggerBannerProteinDetail' },
      { field: 'showFatRing', title: 'loggerBannerFat', detail: 'loggerBannerFatDetail' },
      { field: 'showCarbsRing', title: 'loggerBannerCarbs', detail: 'loggerBannerCarbsDetail' },
    ],
  },
} as const satisfies Record<string, { title: MessageKey; rows: readonly Toggle[] }>;

export function FoodLogTogglesPage({ page }: { page: keyof typeof togglePages }) {
  const { title, rows } = togglePages[page];
  return (
    <DocumentPage title={t(title)} document={foodLog}>
      {(settings, change) => (
        <Section>
          <ToggleRows rows={rows} settings={settings} change={change} />
        </Section>
      )}
    </DocumentPage>
  );
}

export const MeasurementsPage = () => (
  <DocumentPage title={t('foodLogSettingsFavourites')} document={foodLog}>
    {({ favouriteMeasurements }, change) => (
      <Section title={t('favouriteMeasurementsHeader')}>
        {measurements.map((unit) => (
          <CheckRow
            key={unit}
            title={unit}
            isSelected={favouriteMeasurements.includes(unit)}
            onPress={() => change({ favouriteMeasurements: toggled(favouriteMeasurements, unit) })}
          />
        ))}
      </Section>
    )}
  </DocumentPage>
);

const modules = [
  ['partialLoggingEnabled', 'strategySettingsPartialLogging'],
  ['weighInEnabled', 'strategySettingsWeighIn'],
  ['fastingEnabled', 'strategySettingsFasting'],
  ['loggingBreakEnabled', 'strategySettingsLoggingBreak'],
] as const;

export const StrategyPage = () => (
  <DocumentPage title={t('strategySettingsTitle')} document={strategy}>
    {(settings, change) => (
      <>
        <Section title={t('strategySettingsGeneralHeader')}>
          <PickerRow
            title={t('strategySettingsCheckInDay')}
            systemImage={Symbol.calendar}
            options={[1, 2, 3, 4, 5, 6, 7].map((weekday) => ({ value: weekday, label: weekdayName(weekday) }))}
            selected={settings.checkInWeekday}
            onChange={(checkInWeekday) => change({ checkInWeekday })}
          />
          <ToggleRow title={t('strategySettingsFastCheckIn')} systemImage={Symbol.fast} isOn={settings.fastCheckIn} onChange={(fastCheckIn) => change({ fastCheckIn })} />
        </Section>
        <Section title={t('strategySettingsModulesHeader')} footer={<Text>{t('strategySettingsModulesFooter')}</Text>}>
          {modules.map(([field, title]) => (
            <ToggleRow key={field} title={t(title)} isOn={settings[field]} onChange={(isOn) => change({ [field]: isOn })} />
          ))}
        </Section>
      </>
    )}
  </DocumentPage>
);

const methodOptions = [
  { value: 'standard', title: 'expenditureSettingsStandard', detail: 'expenditureSettingsStandardDetail' },
  { value: 'bodyFatAware', title: 'expenditureSettingsBodyFatAware', detail: 'expenditureSettingsBodyFatAwareDetail' },
] as const;
const equationOptions = [
  { value: 'mifflinStJeor', title: 'expenditureSettingsMifflin', detail: 'expenditureSettingsMifflinDetail' },
  { value: 'harrisBenedict', title: 'expenditureSettingsHarris', detail: 'expenditureSettingsHarrisDetail' },
  { value: 'katchMcArdle', title: 'expenditureSettingsCunningham', detail: 'expenditureSettingsCunninghamDetail' },
] as const;
const modeOptions = [
  { value: 'dynamic', title: 'expenditureSettingsDynamic', detail: 'expenditureSettingsDynamicDetail' },
  { value: 'fixed', title: 'expenditureSettingsFixed', detail: 'expenditureSettingsFixedDetail' },
] as const;
const versionOptions = [{ value: 'v1', title: 'expenditureSettingsVersion1', detail: 'expenditureSettingsVersion1Detail' }] as const;

type Described = { value: string; title: MessageKey; detail: MessageKey };

/** A choice, with what the chosen one does under it. */
function DescribedPicker<const O extends readonly Described[]>({ title, options, selected, onChange }: {
  title: string;
  options: O;
  selected: O[number]['value'];
  onChange: (value: O[number]['value']) => void;
}) {
  return (
    <VStack alignment="leading" spacing={Spacing.xs}>
      <PickerRow title={title} options={options.map((option) => ({ value: option.value, label: t(option.title) }))} selected={selected} onChange={onChange} />
      <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t(options.find(({ value }) => value === selected)!.detail)}</Text>
    </VStack>
  );
}

export const ExpenditurePage = () => (
  <DocumentPage title={t('expenditureSettingsTitle')} document={strategy}>
    {(settings, change) => (
      <>
        <Estimate />
        <Section header={<MethodInfoHeader title={t('expenditureSettingsInitialHeader')} method="resting-metabolic-rate" />}>
          <DescribedPicker
            title={t('expenditureSettingsEstimationMethod')}
            options={methodOptions}
            selected={settings.estimationMethod}
            onChange={(estimationMethod) => change({ estimationMethod })}
          />
          <StartDate settings={settings} change={change} />
          <DescribedPicker
            title={t('expenditureSettingsBmrEquation')}
            options={equationOptions}
            selected={settings.bmrEquation}
            onChange={(bmrEquation) => change({ bmrEquation })}
          />
        </Section>
        <Section title={t('expenditureSettingsCalculationHeader')} footer={<Text>{t('expenditureSettingsCalculationFooter')}</Text>}>
          <DescribedPicker
            title={t('expenditureSettingsCalculationMode')}
            options={modeOptions}
            selected={settings.calculationMode}
            onChange={(calculationMode) => change({ calculationMode })}
          />
          <DescribedPicker
            title={t('expenditureSettingsAlgorithm')}
            options={versionOptions}
            selected={settings.algorithmVersion}
            onChange={(algorithmVersion) => change({ algorithmVersion })}
          />
        </Section>
        <Section title={t('expenditureSettingsModifiersHeader')}>
          <ToggleRow
            title={t('expenditureSettingsStepInformed')}
            subtitle={t('expenditureSettingsStepInformedDetail')}
            systemImage={Symbol.steps}
            isOn={settings.stepInformedUpdates}
            onChange={(stepInformedUpdates) => change({ stepInformedUpdates })}
          />
        </Section>
      </>
    )}
  </DocumentPage>
);

type StartDateProps = { settings: NutritionStrategySettings; change: (change: Partial<NutritionStrategySettings>) => void };

/** The day the calculation starts from: the first log, until the user picks one. */
function StartDate({ settings: { calculationStartDate }, change }: StartDateProps) {
  const today = new Date();
  if (!calculationStartDate) {
    return (
      <ListRowButton
        title={t('expenditureSettingsStartDate')}
        detail={t('expenditureSettingsDefault')}
        onPress={() => change({ calculationStartDate: startOfDay(dayKeyOf(today)) })}
      />
    );
  }
  return (
    <>
      <DatePicker
        title={t('expenditureSettingsStartDate')}
        selection={calculationStartDate}
        range={{ end: today }}
        onDateChange={(date) => change({ calculationStartDate: startOfDay(dayKeyOf(date)) })}
      />
      <Button label={t('expenditureSettingsUseDefault')} onPress={() => change({ calculationStartDate: undefined })} />
    </>
  );
}

/** Today's figure, which everything below it changes. */
function Estimate() {
  const { progress } = useProgress();
  const latest = progress?.expenditure().latest;
  const range = latest && likelyRange(latest);
  const steps = latest ? Math.round(latest.stepAdjustmentKcal) : 0;
  const details = latest
    ? [
        range && t('expenditureSettingsLikely', { low: range.low, high: range.high }),
        latest.source === 'fixed'
          ? t('expenditureSettingsFixed')
          : latest.source === 'adaptive'
            ? t('expenditureSettingsAdaptive', { logged: latest.loggedDays, window: latest.windowDays })
            : t('expenditureSettingsCalibrating', { days: EXPENDITURE.minDays, weighIns: EXPENDITURE.minWeighIns }),
        steps !== 0 && t('expenditureSettingsSteps', { sign: steps > 0 ? '+' : '−', kcal: Math.abs(steps) }),
      ].filter((line) => typeof line === 'string')
    : [];
  return (
    <Section header={<MethodInfoHeader title={t('expenditureSettingsTodayHeader')} method="adaptive-expenditure" />}>
      {latest ? (
        <VStack alignment="leading" spacing={Spacing.xs} modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('combine')]}>
          <Text modifiers={[Type.metricLarge, monospacedDigit()]}>{kcal(latest.kcal)}</Text>
          {details.map((line) => (
            <Text key={line} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>
              {line}
            </Text>
          ))}
        </VStack>
      ) : (
        <ProgressView />
      )}
    </Section>
  );
}
