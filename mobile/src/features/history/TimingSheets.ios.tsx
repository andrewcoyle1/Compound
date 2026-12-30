import { Button, DatePicker, HStack, List, NavigationStack, Picker, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { datePickerStyle, disabled, frame, navigationBarTitleDisplayMode, navigationTitle, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ControlSize } from '@/design/tokens';
import { t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';

import { hourChoices, lasting, latestStart, lengthOf, startedAt } from './edit';

/** `onSave` is given the workout as changed. */
type TimingProps = { session: WorkoutSession; onSave: (session: WorkoutSession) => void; onClose: () => void };

/** When the workout began. It takes as long as it did. */
export function StartTimeSheet({ session, onSave, onClose }: TimingProps) {
  const [latest] = useState(() => latestStart(session, new Date()));
  const [start, setStart] = useState(session.dateCreated);
  return (
    <TimingSheet title={t('workoutStartTime')} onSave={() => onSave(startedAt(session, start))} onClose={onClose}>
      <Section footer={<Text>{t('sessionStartTimeFooter')}</Text>}>
        <DatePicker
          title={t('sessionStartedAt')}
          selection={start}
          range={{ end: latest }}
          displayedComponents={['date', 'hourAndMinute']}
          onDateChange={setStart}
          modifiers={[datePickerStyle('graphical')]}
        />
      </Section>
    </TimingSheet>
  );
}

/** How long the workout took, besides the time it was paused. */
export function DurationSheet({ session, onSave, onClose }: TimingProps) {
  const [opened] = useState(() => lengthOf(session));
  const [{ hours, minutes }, setLength] = useState(opened);
  const seconds = (hours * 60 + minutes) * 60;
  return (
    <TimingSheet title={t('statDuration')} isDisabled={seconds === 0} onSave={() => onSave(lasting(session, seconds))} onClose={onClose}>
      <Section>
        <HStack spacing={0} modifiers={[frame({ height: ControlSize.wheel }), ...bareRow]}>
          <Picker label={t('sessionHours')} selection={hours} onSelectionChange={(hours: number) => setLength((length) => ({ ...length, hours }))} modifiers={[pickerStyle('wheel')]}>
            {hourChoices(opened).map((hour) => (
              <Text key={hour} modifiers={[tag(hour)]}>
                {t('sessionHoursValue', { hours: hour })}
              </Text>
            ))}
          </Picker>
          <Picker
            label={t('timerDurationMinutes')}
            selection={minutes}
            onSelectionChange={(minutes: number) => setLength((length) => ({ ...length, minutes }))}
            modifiers={[pickerStyle('wheel')]}>
            {Array.from({ length: 60 }, (_, minute) => (
              <Text key={minute} modifiers={[tag(minute)]}>
                {t('timerDurationMinutesValue', { minutes: minute })}
              </Text>
            ))}
          </Picker>
        </HStack>
      </Section>
    </TimingSheet>
  );
}

type TimingSheetProps = { title: string; isDisabled?: boolean; onSave: () => void; onClose: () => void; children: ReactNode };

const TimingSheet = ({ title, isDisabled = false, onSave, onClose, children }: TimingSheetProps) => (
  <NavigationStack>
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      <List>{children}</List>
      <Toolbar.Content>
        <ToolbarItem placement="cancellationAction">
          <Button role="close" onPress={onClose} />
        </ToolbarItem>
        <ToolbarItem placement="confirmationAction">
          <Button label={t('trackerSave')} systemImage={Symbol.selected} onPress={onSave} modifiers={[disabled(isDisabled)]} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  </NavigationStack>
);
