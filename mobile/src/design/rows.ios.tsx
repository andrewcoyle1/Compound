import { Button, HStack, Image, Picker, Text, Toggle, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityHidden, buttonStyle, contentShape, disabled, fixedSize, foregroundStyle, labelsHidden, pickerStyle, shapes, tag, tint,
} from '@expo/ui/swift-ui/modifiers';

import { ListRow, type SymbolName } from './components';
import { picked } from './picked';
import { Symbol } from './symbols';
import { Colors, Ink, Type } from './tokens';

type SwitchProps = { /** Read by VoiceOver, and shown unless `isBare`. */ label: string; isOn: boolean; onChange: (isOn: boolean) => void; isBare?: boolean };

/** A switch is green, as the system's: its knob can't be told from the accent, which is white in the dark. */
export const Switch = ({ label, isOn, onChange, isBare = false }: SwitchProps) => (
  <Toggle label={label} isOn={isOn} onIsOnChange={onChange} modifiers={[tint(Colors.success), ...(isBare ? [labelsHidden()] : [])]} />
);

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
    <Toggle isOn={isOn} onIsOnChange={onChange} modifiers={[disabled(isDisabled), tint(Colors.success)]}>
      <ListRow {...row} subtitleLines={5} />
    </Toggle>
  );
}

type CheckRowProps = { title: string; subtitle?: string; subtitleLines?: number; systemImage?: SymbolName; isSelected: boolean; onPress: () => void };

/** One option in a list of choices: the whole row picks it. */
export function CheckRow({ isSelected, onPress, ...row }: CheckRowProps) {
  const check = (
    <Image
      systemName={isSelected ? Symbol.success : Symbol.notDone}
      modifiers={[Type.rowTitle, foregroundStyle(isSelected ? Colors.accent : Ink.tertiary), accessibilityHidden(true)]}
    />
  );
  return (
    <Button onPress={picked(onPress)} modifiers={[buttonStyle('plain'), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <ListRow {...row} accessory={check} />
      </HStack>
    </Button>
  );
}

type PickerRowProps<T extends string | number> = {
  title: string;
  systemImage?: SymbolName;
  options: readonly { value: T; label: string; /** What it means, under it in the menu. */ about?: string }[];
  selected: T;
  /** `inline` lists the options in a section of their own, which gives the title. */
  style?: 'menu' | 'inline';
  onChange: (value: T) => void;
};

/** A row that picks one of a few options. */
export function PickerRow<T extends string | number>({ title, systemImage, options, selected, style = 'menu', onChange }: PickerRowProps<T>) {
  const picker = (
    <Picker
      label={title}
      selection={selected}
      onSelectionChange={(value: T) => value !== selected && onChange(value)}
      modifiers={[pickerStyle(style), ...(systemImage || style === 'inline' ? [labelsHidden()] : [])]}>
      {options.map(({ value, label, about }) =>
        about ? (
          <VStack key={value} alignment="leading" modifiers={[tag(value)]}>
            <Text>{label}</Text>
            <Text>{about}</Text>
          </VStack>
        ) : (
          <Text key={value} modifiers={[tag(value)]}>
            {label}
          </Text>
        ),
      )}
    </Picker>
  );
  return systemImage ? <ListRow title={title} systemImage={systemImage} accessory={picker} /> : picker;
}

/** A few options side by side, no wider than they need, such as at a header's trailing edge. */
export function SegmentedChoice<T extends string>({ options, selected, onChange }: { options: Record<T, string>; selected: T; onChange: (option: T) => void }) {
  return (
    <Picker selection={selected} onSelectionChange={onChange} modifiers={[pickerStyle('segmented'), labelsHidden(), fixedSize()]}>
      {(Object.keys(options) as T[]).map((option) => (
        <Text key={option} modifiers={[tag(option)]}>
          {options[option]}
        </Text>
      ))}
    </Picker>
  );
}
