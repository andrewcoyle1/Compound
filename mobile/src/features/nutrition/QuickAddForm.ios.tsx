import { HStack, List, Picker, Section, Text, TextField } from '@expo/ui/swift-ui';
import { accessibilityLabel, frame, keyboardType, labelsHidden, multilineTextAlignment, pickerStyle, scrollDismissesKeyboard, tag } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { CallToActionButton } from '@/design/components';
import { Spacing } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { newId } from '@/data/newId';
import { formatNumber, t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { type QuickAdd, emptyQuickAdd, macroEnergy, quickAddItem } from './logMeal';

const macros = [
  { field: 'protein', name: 'nutritionMacroProtein' },
  { field: 'carbs', name: 'nutritionMacroCarbs' },
  { field: 'fat', name: 'nutritionMacroFat' },
  { field: 'alcohol', name: 'addMealQuickAddAlcohol' },
] as const;

type QuickAddFormProps = { onAdd: (item: MealItem) => void; onLog: (item: MealItem) => void };

/** Energy or macros typed in, with no food behind them. */
export function QuickAddForm({ onAdd, onLog }: QuickAddFormProps) {
  const [form, setForm] = useState(emptyQuickAdd);
  const onChange = (change: Partial<QuickAdd>) => setForm((current) => ({ ...current, ...change }));
  const isReady = quickAddItem(form, () => '') !== undefined;
  const submit = (use: (item: MealItem) => void) => () => {
    const item = quickAddItem(form, newId);
    if (item) use(item);
  };
  return (
    <FootButton
      button={
        <HStack spacing={Spacing.m}>
          <CallToActionButton label={t('addMealAddToPlate')} isPrimary={false} isDisabled={!isReady} onPress={submit(onAdd)} />
          <CallToActionButton label={t('addMealLog')} isDisabled={!isReady} onPress={submit(onLog)} />
        </HStack>
      }>
      <List modifiers={[scrollDismissesKeyboard('interactively')]}>
        <Section title={t('addMealQuickAddName')}>
          <TextField placeholder={t('addMealQuickAddName')} onTextChange={(name) => onChange({ name })} />
        </Section>
        <Section
          footer={
            <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
              <Text>{t('addMealQuickAddMacroEnergy', { amount: formatNumber(macroEnergy(form)), unit: form.energyUnit })}</Text>
              <MethodInfoButton method="macro-split" />
            </HStack>
          }>
          <NumberRow
            name={t('addMealQuickAddEnergy')}
            onTextChange={(energy) => onChange({ energy })}
            units={['kcal', 'kJ']}
            unit={form.energyUnit}
            onUnitChange={(energyUnit) => onChange({ energyUnit })}
          />
        </Section>
        <Section title={t('addMealQuickAddMacros')}>
          {macros.map(({ field, name }) => (
            <NumberRow
              key={field}
              name={t(name)}
              onTextChange={(typed) => onChange({ [field]: typed })}
              units={['g', 'oz']}
              unit={form.macroUnit}
              onUnitChange={(macroUnit) => onChange({ macroUnit })}
            />
          ))}
        </Section>
      </List>
    </FootButton>
  );
}

type NumberRowProps<U extends string> = { name: string; onTextChange: (text: string) => void; units: readonly U[]; unit: U; onUnitChange: (unit: U) => void };

function NumberRow<U extends string>({ name, onTextChange, units, unit, onUnitChange }: NumberRowProps<U>) {
  return (
    <HStack>
      <Text modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>{name}</Text>
      <TextField placeholder="0" onTextChange={onTextChange} modifiers={[keyboardType('decimal-pad'), multilineTextAlignment('trailing'), accessibilityLabel(name)]} />
      <Picker label={t('addMealUnit')} selection={unit} onSelectionChange={onUnitChange} modifiers={[pickerStyle('menu'), labelsHidden()]}>
        {units.map((one) => (
          <Text key={one} modifiers={[tag(one)]}>
            {one}
          </Text>
        ))}
      </Picker>
    </HStack>
  );
}
