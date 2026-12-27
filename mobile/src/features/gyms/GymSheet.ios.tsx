import { Button, Group, List, NavigationStack, Section, TextField, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, disabled, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, presentationDetents, presentationDragIndicator, scrollDismissesKeyboard,
  textInputAutocapitalization, tint,
} from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { IconLine } from '@/design/components';
import { SegmentedChoice } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Type } from '@/design/tokens';
import { type WeightUnit, weightSymbol } from '@/format';
import { t } from '@/l10n';

type GymSheetProps = {
  title: string;
  onClose: () => void;
  /** Adds what the form holds. Without it, changes are kept as they are made. */
  add?: { isDisabled: boolean; onPress: () => void };
  children: ReactNode;
};

/** A short form over a gym's screen. */
export const GymSheet = ({ title, onClose, add, children }: GymSheetProps) => (
  <Group modifiers={[presentationDetents(['medium', 'large']), presentationDragIndicator('visible'), tint(Colors.accent)]}>
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
        <List modifiers={[scrollDismissesKeyboard('interactively')]}>{children}</List>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
          {add ? (
            <ToolbarItem placement="confirmationAction">
              <Button label={t('gymAdd')} systemImage={Symbol.selected} onPress={add.onPress} modifiers={[disabled(add.isDisabled)]} />
            </ToolbarItem>
          ) : null}
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  </Group>
);

export const UnitChoice = ({ unit, onChange }: { unit: WeightUnit; onChange: (unit: WeightUnit) => void }) => (
  <SegmentedChoice options={{ kilograms: weightSymbol('kilograms'), pounds: weightSymbol('pounds') }} selected={unit} onChange={onChange} />
);

/** A name in a section of its own. */
export function NameSection({ title = t('gymName'), name, placeholder = title, autoFocus = false, onChange }: { title?: string; name: string; placeholder?: string; autoFocus?: boolean; onChange: (name: string) => void }) {
  const text = useNativeState(name);
  return (
    <Section title={title}>
      <TextField text={text} placeholder={placeholder} autoFocus={autoFocus} onTextChange={onChange} modifiers={[textInputAutocapitalization('words'), accessibilityLabel(title)]} />
    </Section>
  );
}

/** What stops something being added. */
export const Problem = ({ children }: { children: string }) => <IconLine title={children} systemImage={Symbol.info} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} />;

