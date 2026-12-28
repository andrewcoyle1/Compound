import { HStack, Picker, Section, Text } from '@expo/ui/swift-ui';
import { frame, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';

import { bareRow } from '@/design/components';
import { ControlSize } from '@/design/tokens';
import { t } from '@/l10n';

import { type LengthUnit, centimetersIn, feetAndInches } from './height';

const span = (from: number, to: number) => Array.from({ length: to - from + 1 }, (_, index) => from + index);
const heights = { centimeters: span(100, 250), feet: span(3, 8), inches: span(0, 11) };

type HeightWheelsProps = {
  centimeters: number;
  unit: LengthUnit;
  onChange: (centimeters: number) => void;
  /** Offers the other unit. Without it, the wheels keep to this one. */
  onUnitChange?: (unit: LengthUnit) => void;
};

/** A list's sections for a height. */
export function HeightWheels({ centimeters, unit, onChange, onUnitChange }: HeightWheelsProps) {
  const { feet, inches } = feetAndInches(centimeters);
  const wheel = (label: string, values: number[], selected: number, text: (value: number) => string, onSelect: (value: number) => void) => (
    <Picker label={label} selection={selected} onSelectionChange={onSelect} modifiers={[pickerStyle('wheel')]}>
      {values.map((value) => (
        <Text key={value} modifiers={[tag(value)]}>
          {text(value)}
        </Text>
      ))}
    </Picker>
  );
  return (
    <>
      {onUnitChange ? (
        <Section>
          <Picker label={t('onboardingUnits')} selection={unit} onSelectionChange={onUnitChange} modifiers={[pickerStyle('segmented'), ...bareRow]}>
            <Text modifiers={[tag('centimeters')]}>{t('logMeasurementMetric')}</Text>
            <Text modifiers={[tag('inches')]}>{t('onboardingImperial')}</Text>
          </Picker>
        </Section>
      ) : null}
      <Section>
        <HStack key={unit} spacing={0} modifiers={[frame({ height: ControlSize.wheel }), ...bareRow]}>
          {unit === 'centimeters' ? (
            wheel(t('unitCentimeters'), heights.centimeters, Math.round(centimeters), (value) => t('onboardingCentimetres', { value }), onChange)
          ) : (
            <>
              {wheel(t('onboardingFeetLabel'), heights.feet, feet, (value) => t('onboardingFeet', { value }), (value) => onChange(centimetersIn({ feet: value, inches })))}
              {wheel(t('unitInches'), heights.inches, inches, (value) => t('onboardingInches', { value }), (value) => onChange(centimetersIn({ feet, inches: value })))}
            </>
          )}
        </HStack>
      </Section>
    </>
  );
}
