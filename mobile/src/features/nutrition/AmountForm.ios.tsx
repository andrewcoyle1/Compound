import { Button, HStack, List, Picker, Section, Text, TextField, type TextFieldRef, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, disabled, foregroundStyle, frame, keyboardType, labelsHidden, navigationBarTitleDisplayMode, navigationTitle, padding, pickerStyle, tag,
} from '@expo/ui/swift-ui/modifiers';
import { useRef, useState } from 'react';

import { CallToActionButton, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing } from '@/design/tokens';
import { FootButton } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import type { MealItem, NutrientKey } from '@/models/nutrition';

import { amountText, enteredAmount, inUnit } from './logMeal';
import type { Amount, ServingUnit } from './portions';

const stats = [
  { key: 'calories', name: 'nutritionMacroCalories' },
  { key: 'fat_total', name: 'nutritionMacroFat' },
  { key: 'protein', name: 'nutritionMacroProtein' },
  { key: 'carbs', name: 'nutritionMacroCarbs' },
] as const satisfies { key: NutrientKey; name: string }[];

type AmountFormProps = {
  title: string;
  opensAt: Amount;
  /** What the amount counts when it isn't in one of `units`. */
  unitName: string;
  units?: readonly ServingUnit[];
  itemOf: (amount: Amount) => MealItem;
  actions:
    /** One button, "Save" unless it says otherwise. */
    | { onSave: (item: MealItem) => void; label?: string }
    | { onAdd: (item: MealItem) => void; onLog: (item: MealItem) => void };
};

/** How much of a food was eaten, and what that comes to. */
export function AmountForm({ title, opensAt, unitName, units = [], itemOf, actions }: AmountFormProps) {
  const field = useRef<TextFieldRef>(null);
  const [amount, setAmount] = useState(opensAt);
  const text = useNativeState(amountText(opensAt.value));
  const { nutrients } = itemOf(amount);
  const isEmpty = amount.value <= 0;

  const setUnit = (name: string) => {
    const next = inUnit(amount, units.find((unit) => unit.name === name));
    setAmount(next);
    void field.current?.setText(amountText(next.value));
  };

  const form = (
    <List>
      <Section title={t('addMealAmount')}>
        <HStack>
          <TextField
            ref={field}
            text={text}
            autoFocus
            placeholder="0"
            onTextChange={(typed) => setAmount((current) => ({ ...current, value: enteredAmount(typed) }))}
            // All of it selected, so typing replaces the amount.
            onFocusChange={(isFocused) => isFocused && void field.current?.setSelection(0, amountText(amount.value).length)}
            modifiers={[keyboardType('decimal-pad'), accessibilityLabel(t('addMealAmount'))]}
          />
          {units.length > 0 ? (
            <Picker label={t('addMealUnit')} selection={amount.unit?.name ?? unitName} onSelectionChange={setUnit} modifiers={[pickerStyle('menu'), labelsHidden()]}>
              {[...units.map(({ name }) => name), unitName].map((name) => (
                <Text key={name} modifiers={[tag(name)]}>
                  {name}
                </Text>
              ))}
            </Picker>
          ) : (
            <Text modifiers={[foregroundStyle(Ink.secondary)]}>{unitName}</Text>
          )}
        </HStack>
      </Section>
      <Section title={t('addMealEstimatedMacros')}>
        <HStack modifiers={[padding({ vertical: Spacing.s })]}>
          {stats.map(({ key, name }) => {
            const value = nutrients[key];
            const shown = value === undefined ? format.placeholder : key === 'calories' ? format.kcal(value) : format.grams(value);
            return (
              <HStack key={key} modifiers={[frame({ maxWidth: Infinity })]}>
                <Stat value={shown} label={t(name)} alignment="center" />
              </HStack>
            );
          })}
        </HStack>
      </Section>
    </List>
  );

  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      {'onSave' in actions ? (
        form
      ) : (
        <FootButton
          button={
            <HStack spacing={Spacing.m}>
              <CallToActionButton label={t('addMealAddToPlate')} isPrimary={false} isDisabled={isEmpty} onPress={() => actions.onAdd(itemOf(amount))} />
              <CallToActionButton label={t('addMealLog')} isDisabled={isEmpty} onPress={() => actions.onLog(itemOf(amount))} />
            </HStack>
          }>
          {form}
        </FootButton>
      )}
      {'onSave' in actions ? (
        <Toolbar.Content>
          <ToolbarItem placement="confirmationAction">
            <Button label={actions.label ?? t('addMealSaveAmount')} systemImage={Symbol.selected} onPress={() => actions.onSave(itemOf(amount))} modifiers={[disabled(isEmpty)]} />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}
