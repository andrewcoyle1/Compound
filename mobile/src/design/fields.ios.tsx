import { HStack, Picker, Spacer, Text, TextField, useNativeState } from '@expo/ui/swift-ui';
import { accessibilityLabel, foregroundStyle, keyboardType, labelsHidden, layoutPriority, multilineTextAlignment, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';

import { t } from '@/l10n';

import { Ink, Spacing, Type } from './tokens';

type NumberFieldProps<U extends string> = {
  name: string;
  placeholder?: string;
  /** What is in it when it appears. */
  typed?: string;
  autoFocus?: boolean;
  onTextChange: (text: string) => void;
} & ({ unit?: string; units?: undefined; onUnitChange?: undefined } | { unit: U; units: readonly U[]; onUnitChange: (unit: U) => void });

/** A named number in a form, with the unit it is in or a choice of them. */
export function NumberField<U extends string>({ name, placeholder = '0', typed = '', autoFocus = false, onTextChange, unit, units, onUnitChange }: NumberFieldProps<U>) {
  const text = useNativeState(typed);
  return (
    <HStack spacing={Spacing.s}>
      <Text modifiers={[layoutPriority(1)]}>{name}</Text>
      <TextField
        text={text}
        placeholder={placeholder}
        autoFocus={autoFocus}
        onTextChange={onTextChange}
        modifiers={[keyboardType('decimal-pad'), multilineTextAlignment('trailing'), accessibilityLabel(unit && !units ? `${name}, ${unit}` : name)]}
      />
      {units ? (
        <Picker label={t('addMealUnit')} selection={unit} onSelectionChange={onUnitChange} modifiers={[pickerStyle('menu'), labelsHidden()]}>
          {units.map((one) => (
            <Text key={one} modifiers={[tag(one)]}>
              {one}
            </Text>
          ))}
        </Picker>
      ) : unit ? (
        <Text modifiers={[foregroundStyle(Ink.secondary)]}>{unit}</Text>
      ) : null}
    </HStack>
  );
}

/** A section's title that says it can't be left blank. */
export const RequiredHeader = ({ title }: { title: string }) => (
  <HStack alignment="firstTextBaseline">
    <Text>{title}</Text>
    <Spacer />
    <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('createFoodRequired')}</Text>
  </HStack>
);
