import { Button, DatePicker, HStack, List, NavigationStack, Picker, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  datePickerStyle, frame, listRowBackground, listRowInsets, listSectionSpacing, navigationBarTitleDisplayMode, navigationTitle, pickerStyle, tag,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';
import { Alert } from 'react-native';

import { valueOf, useLive, useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize } from '@/design/tokens';
import { type Site, siteName } from '@/features/progress/body';
import { t } from '@/l10n';
import type { BodyMeasurement } from '@/models/user';

import { type Span, type Unit, type Write, latestOf, measurementWrite, metricOf, onDay, openingFigure, siteSpan, units, weighInWrites, weightSpan, wheelsAt, wholes } from './logBody';

const tenths = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
/** A row drawn on the sheet itself, as the SwiftUI app's are. */
const bareRow = [listRowBackground(Colors.clear), listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 })];

/** Logs a weigh-in, in the user's unit. */
export function LogWeightSheet({ onClose }: { onClose: () => void }) {
  const { profile } = useUserData();
  return (
    <LogSheet
      title={t('logWeightTitle')}
      label={t('logWeightWeight')}
      latest={(entries) => latestOf(entries, 'weightKg') ?? profile.submittedWeightKilograms}
      span={weightSpan}
      options={[
        { unit: 'kilograms', label: t('logWeightMetric') },
        { unit: 'pounds', label: t('logWeightImperial') },
      ]}
      opensIn={profile.submittedWeightUnitPreference ?? 'kilograms'}
      failure={t('logWeightSaveFailure')}
      writes={weighInWrites}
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
  writes: (log: Parameters<typeof measurementWrite>[0], metric: number, unit: U) => Write[];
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
  const unit: Unit = units[unitName];
  const wheels = wheelsAt(metric, span, unit);

  const save = async () => {
    try {
      const log = { id: newId(), uid, date, now: new Date(), entries };
      await Promise.all(writes(log, metric, unitName).map(({ path, stored }) => store.merge(path, stored)));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      onClose();
    } catch (error) {
      reportError('Could not save a body measurement', error);
      Alert.alert(failure);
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
          <Section>
            <Picker label={t('logWeightUnits')} selection={unitName} onSelectionChange={setUnitName} modifiers={[pickerStyle('segmented'), ...bareRow]}>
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
                onSelectionChange={(whole: number) => setMetric(metricOf({ ...wheels, whole }, unit))}
                modifiers={[pickerStyle('wheel')]}>
                {wholes(span, unit).map((whole) => (
                  <Text key={whole} modifiers={[tag(whole)]}>{`${whole} ${unit.symbol}`}</Text>
                ))}
              </Picker>
              <Picker
                label={t('logWeightTenths')}
                selection={wheels.tenths}
                onSelectionChange={(tenth: number) => setMetric(metricOf({ ...wheels, tenths: tenth }, unit))}
                modifiers={[pickerStyle('wheel')]}>
                {tenths.map((tenth) => (
                  <Text key={tenth} modifiers={[tag(tenth)]}>
                    {t('logWeightTenthsValue', { value: tenth })}
                  </Text>
                ))}
              </Picker>
            </HStack>
          </Section>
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
