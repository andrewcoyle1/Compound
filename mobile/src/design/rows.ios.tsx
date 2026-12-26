import { Button, HStack, Image, Label, Picker, Text, Toggle } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityHidden, buttonStyle, contentShape, disabled, foregroundStyle, pickerStyle, shapes, tag,
} from '@expo/ui/swift-ui/modifiers';

import { ListRow, type SymbolName } from './components';
import { Symbol } from './symbols';
import { Colors, Ink, Type } from './tokens';

type ToggleRowProps = {
  title: string;
  subtitle?: string;
  systemImage?: SymbolName;
  isOn: boolean;
  isDisabled?: boolean;
  onChange: (isOn: boolean) => void;
};

/** A row that is on or off. */
export function ToggleRow({ isOn, onChange, isDisabled = false, ...row }: ToggleRowProps) {
  return (
    <Toggle isOn={isOn} onIsOnChange={onChange} modifiers={[disabled(isDisabled)]}>
      <ListRow {...row} />
    </Toggle>
  );
}

type CheckRowProps = { title: string; subtitle?: string; isSelected: boolean; onPress: () => void };

/** One option in a list of choices: the whole row picks it. */
export function CheckRow({ isSelected, onPress, ...row }: CheckRowProps) {
  const check = (
    <Image
      systemName={isSelected ? Symbol.success : Symbol.notDone}
      modifiers={[Type.rowTitle, foregroundStyle(isSelected ? Colors.accent : Ink.tertiary), accessibilityHidden(true)]}
    />
  );
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <ListRow {...row} accessory={check} />
      </HStack>
    </Button>
  );
}

type PickerRowProps<T extends string | number> = {
  title: string;
  systemImage?: SymbolName;
  options: readonly { value: T; label: string }[];
  selected: T;
  /** `inline` lists the options under the title in a section of their own. */
  style?: 'menu' | 'inline';
  onChange: (value: T) => void;
};

/** A row that picks one of a few options. */
export function PickerRow<T extends string | number>({ title, systemImage, options, selected, style = 'menu', onChange }: PickerRowProps<T>) {
  return (
    <Picker
      label={systemImage ? <Label title={title} systemImage={systemImage} /> : title}
      selection={selected}
      onSelectionChange={(value: T) => value !== selected && onChange(value)}
      modifiers={[pickerStyle(style)]}>
      {options.map(({ value, label }) => (
        <Text key={value} modifiers={[tag(value)]}>
          {label}
        </Text>
      ))}
    </Picker>
  );
}
