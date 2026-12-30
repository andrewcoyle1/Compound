import { BottomSheet, Button, Group, HStack, NavigationStack, Picker, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, padding, pickerStyle, presentationDetents, tag } from '@expo/ui/swift-ui/modifiers';
import { type ReactElement, useState } from 'react';

import { Symbol } from '@/design/symbols';
import { Spacing } from '@/design/tokens';
import { t } from '@/l10n';

import { including } from './rules';

export type Editing = { title: string; seconds: number; save: (seconds: number) => void };

/** The wheels that set a rest. Nothing is saved until the user confirms. In a list, a sheet with no `children` to hang from is an empty row. */
export function DurationSheet({ editing, onClose, children }: { editing?: Editing; onClose: () => void; children?: ReactElement }) {
  // Kept while the sheet leaves, so it doesn't empty on its way out.
  const [shown, setShown] = useState(editing);
  if (editing && editing !== shown) setShown(editing);
  return (
    <BottomSheet isPresented={editing !== undefined} anchor={children} onIsPresentedChange={(isPresented) => !isPresented && onClose()}>
      <Group modifiers={[presentationDetents([{ height: 320 }])]}>{shown ? <DurationWheels key={shown.title} {...shown} onClose={onClose} /> : null}</Group>
    </BottomSheet>
  );
}

function DurationWheels({ title, seconds: initial, save, onClose }: Editing & { onClose: () => void }) {
  const [minutes, setMinutes] = useState(Math.floor(initial / 60));
  const [seconds, setSeconds] = useState(initial % 60);
  const wheel = (label: string, values: number[], selected: number, name: (value: number) => string, onChange: (value: number) => void) => (
    <Picker label={label} selection={selected} onSelectionChange={onChange} modifiers={[pickerStyle('wheel')]}>
      {values.map((value) => (
        <Text key={value} modifiers={[tag(value)]}>
          {name(value)}
        </Text>
      ))}
    </Picker>
  );
  return (
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
        <HStack modifiers={[padding({ horizontal: Spacing.l })]}>
          {wheel(t('timerDurationMinutes'), including([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], Math.floor(initial / 60)), minutes, (value) => t('timerDurationMinutesValue', { minutes: value }), setMinutes)}
          {wheel(t('timerDurationSeconds'), including([0, 15, 30, 45], initial % 60), seconds, (value) => t('timerDurationSecondsValue', { seconds: value }), setSeconds)}
        </HStack>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
          <ToolbarItem placement="confirmationAction">
            <Button
              label={t('timerDurationSave')}
              systemImage={Symbol.selected}
              onPress={() => {
                onClose();
                save(minutes * 60 + seconds);
              }}
            />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}
