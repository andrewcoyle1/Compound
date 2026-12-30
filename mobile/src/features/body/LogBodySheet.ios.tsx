import { Button, DatePicker, HStack, List, NavigationStack, Picker, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  datePickerStyle, frame, listSectionSpacing, navigationBarTitleDisplayMode, navigationTitle, pickerStyle, tag,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useRef, useState } from 'react';

import { valueOf, useLive, useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { LoadingView, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ControlSize } from '@/design/tokens';
import { useSaveWeight } from '@/features/health/useHealth';
import { type Site, siteName } from '@/features/progress/body';
import { t } from '@/l10n';
import type { BodyMeasurement } from '@/models/user';
import { tellFailure } from '@/tellFailure';

import { type Span, type Unit, type Write, latestOf, measurementWrite, metricOf, onDay, openingFigure, siteSpan, units, weighInWrites, weightSpan, wheelsAt, wholes } from './logBody';

const tenths = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

export const weightUnits = [
  { unit: 'kilograms', label: t('logWeightMetric') },
  { unit: 'pounds', label: t('logWeightImperial') },
] as const;

/** Logs a weigh-in, in the user's unit. */
export function LogWeightSheet({ onClose }: { onClose: () => void }) {
  const { profile } = useUserData();
  const saveWeight = useSaveWeight();
  return (
    <LogSheet
      title={t('logWeightTitle')}
      label={t('logWeightWeight')}
      latest={(entries) => latestOf(entries, 'weightKg') ?? profile.submittedWeightKilograms}
      span={weightSpan}
      options={weightUnits}
      opensIn={profile.submittedWeightUnitPreference ?? 'kilograms'}
      failure={t('logWeightSaveFailure')}
      writes={async (log, kilograms, unit) => weighInWrites({ ...log, healthKitUuid: await saveWeight(kilograms, log.date) }, kilograms, unit)}
      onClose={onClose}
    />
  );
}

/** Logs a reading of one site, in the user's unit of length. */
export function LogMeasurementSheet({ site, onClose }: { site: Site; onClose: () => void }) {
  const { profile } = useUserData();
  const name = t(siteName[site]);
  return (
    <LogSheet
      title={t('logMeasurementTitle', { name })}
      label={t('measurementCircumference', { name })}
      latest={(entries) => latestOf(entries, site)}
      span={siteSpan[site]}
      options={[
        { unit: 'centimeters', label: t('logMeasurementMetric') },
        { unit: 'inches', label: t('logMeasurementImperial') },
      ]}
      opensIn={profile.submittedLengthUnitPreference ?? 'centimeters'}
      failure={t('logMeasurementSaveFailure')}
      writes={(log, centimeters) => [measurementWrite(log, site, centimeters)]}
      onClose={onClose}
    />
  );
}

type LogSheetProps<U extends keyof typeof units> = {
  title: string;
  /** What is measured. */
  label: string;
  latest: (entries: readonly BodyMeasurement[]) => number | undefined;
  span: Span;
  options: readonly { unit: U; label: string }[];
  opensIn: U;
  failure: string;
  writes: (log: Parameters<typeof measurementWrite>[0], metric: number, unit: U) => Write[] | Promise<Write[]>;
  onClose: () => void;
};

function LogSheet<U extends keyof typeof units>({ latest, ...sheet }: LogSheetProps<U>) {
  const { uid } = useUserData();
  const live = useLive(sources.measurements(uid));
  // Without the entries the wheels would open on the wrong figure. A failed read only costs that.
  if (live.status === 'loading') return <LoadingView />;
  const entries = valueOf(live) ?? [];
  return <LogForm {...sheet} entries={entries} opensAt={openingFigure(latest(entries), sheet.span, units[sheet.opensIn])} />;
}

type LogFormProps<U extends keyof typeof units> = Omit<LogSheetProps<U>, 'latest'> & { entries: readonly BodyMeasurement[]; opensAt: number };

function LogForm<U extends keyof typeof units>({ title, label, span, options, opensIn, opensAt, failure, writes, entries, onClose }: LogFormProps<U>) {
  const { uid, store } = useUserData();
  const [opened] = useState(() => new Date());
  const [date, setDate] = useState(opened);
  const [unitName, setUnitName] = useState<U>(opensIn);
  /** In kilograms or centimeters, so looking at it in the other unit doesn't round it. */
  const [metric, setMetric] = useState(opensAt);

  const isSaving = useRef(false);
  const save = async () => {
    if (isSaving.current) return;
    isSaving.current = true;
    try {
      const log = { id: newId(), uid, date, now: new Date(), entries };
      await Promise.all((await writes(log, metric, unitName)).map(({ path, stored }) => store.merge(path, stored)));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track(`${span === weightSpan ? 'LogWeightView' : 'LogMeasurementView'}_Save_Success`);
      onClose();
    } catch (error) {
      reportError('Could not save a body measurement', error);
      tellFailure(failure);
    } finally {
      isSaving.current = false;
    }
  };

  return (
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
        <List modifiers={[listSectionSpacing('compact')]}>
          <Section>
            <DatePicker
              title={t('logWeightDate')}
              selection={date}
              range={{ end: opened }}
              displayedComponents={['date']}
              onDateChange={(picked) => setDate(onDay(picked, opened))}
              modifiers={[datePickerStyle('compact'), ...bareRow]}
            />
          </Section>
          <FigureWheels label={label} span={span} options={options} unitName={unitName} metric={metric} onUnitChange={setUnitName} onMetricChange={setMetric} />
        </List>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
          <ToolbarItem placement="confirmationAction">
            <Button label={t('logWeightSave')} systemImage={Symbol.selected} onPress={() => void save()} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}

type FigureWheelsProps<U extends keyof typeof units> = Pick<LogSheetProps<U>, 'label' | 'span' | 'options'> & {
  unitName: U;
  /** In kilograms or centimeters. */
  metric: number;
  onUnitChange: (unit: U) => void;
  onMetricChange: (metric: number) => void;
};

/** A list's sections for one figure: its unit, and a wheel each for whole units and tenths. */
export function FigureWheels<U extends keyof typeof units>({ label, span, options, unitName, metric, onUnitChange, onMetricChange }: FigureWheelsProps<U>) {
  const unit: Unit = units[unitName];
  const wheels = wheelsAt(metric, span, unit);
  return (
    <>
      <Section>
        <Picker label={t('logWeightUnits')} selection={unitName} onSelectionChange={onUnitChange} modifiers={[pickerStyle('segmented'), ...bareRow]}>
          {options.map((option) => (
            <Text key={option.unit} modifiers={[tag(option.unit)]}>
              {option.label}
            </Text>
          ))}
        </Picker>
      </Section>
      <Section title={label}>
        {/* By unit, so the wheels are built again rather than turned from one unit's figure to the other's. */}
        <HStack key={unitName} spacing={0} modifiers={[frame({ height: ControlSize.wheel }), ...bareRow]}>
          <Picker
            label={label}
            selection={wheels.whole}
            onSelectionChange={(whole: number) => onMetricChange(metricOf({ ...wheels, whole }, unit))}
            modifiers={[pickerStyle('wheel')]}>
            {wholes(span, unit).map((whole) => (
              <Text key={whole} modifiers={[tag(whole)]}>{`${whole} ${unit.symbol}`}</Text>
            ))}
          </Picker>
          <Picker
            label={t('logWeightTenths')}
            selection={wheels.tenths}
            onSelectionChange={(tenth: number) => onMetricChange(metricOf({ ...wheels, tenths: tenth }, unit))}
            modifiers={[pickerStyle('wheel')]}>
            {tenths.map((tenth) => (
              <Text key={tenth} modifiers={[tag(tenth)]}>
                {t('logWeightTenthsValue', { value: tenth })}
              </Text>
            ))}
          </Picker>
        </HStack>
      </Section>
    </>
  );
}
