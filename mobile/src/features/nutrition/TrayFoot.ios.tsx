import { Button, HStack, Image, Picker, Spacer, Text, TextField, type TextFieldRef, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, autocorrectionDisabled, background, buttonStyle, contentShape, disabled, fixedSize, foregroundStyle, frame, keyboardType, labelsHidden, lineLimit, minimumScaleFactor,
  monospacedDigit, multilineTextAlignment, padding, pickerStyle, shapes, submitLabel, tag,
} from '@expo/ui/swift-ui/modifiers';
import { type Ref, useImperativeHandle, useRef, useState } from 'react';

import { useRoll } from '@/design/roll';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, TraySize, Type } from '@/design/tokens';
import { QuietButton } from '@/design/components';
import { Lift } from '@/design/views';
import { formatNumber, t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';

import { DayFigureLine, MacroMeter, RoundButton, shownMacros } from './DayFoot';
import { amountText, enteredAmount, inUnit, withAmount } from './logMeal';
import { type FoodLog, dayFigure, itemMacros, macroOf } from './mealDay';
import { type Amount, type Pick, baseUnit, pickedItem, servingUnits } from './portions';
import { itemAmount, unitName } from './text';
import { nudged } from './tray';
import { amountSpot, editorSpot } from './TrayTiles';
import type { Tray } from './useTray';

/** The day's macros, with what the plate would add to them drawn fainter. */
function Meters({ tray: { eaten, base, target }, settings }: { tray: Tray; settings: FoodLog }) {
  const shown = shownMacros(settings);
  if (!target || shown.length === 0) return null;
  return (
    <HStack spacing={Spacing.m} modifiers={[accessibilityElement('combine')]}>
      {shown.map((macro) => (
        <MacroMeter key={macro} macro={macro} eaten={macroOf(macro, eaten)} target={macroOf(macro, target)} base={macroOf(macro, base)} />
      ))}
    </HStack>
  );
}

/** Logs the plate, and says what is on it. */
function LogButton({ calories, isEmpty, onPress }: { calories: number; isEmpty: boolean; onPress: () => void }) {
  const value = formatNumber(calories);
  const roll = useRoll(value);
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), disabled(isEmpty), accessibilityLabel(isEmpty ? t('nutritionLogMeal') : t('trayLogCalories', { calories: value }))]}>
      <HStack
        modifiers={[
          foregroundStyle(isEmpty ? Ink.tertiary : Colors.onAccent), padding({ horizontal: Spacing.xl }), frame({ minHeight: ControlSize.foot }),
          background(isEmpty ? Colors.secondaryFill : Colors.accent, shapes.capsule()), contentShape(shapes.capsule()), fixedSize(),
        ]}>
        <Text modifiers={[Type.rowTitleStrong, monospacedDigit(), ...roll]}>{isEmpty ? t('addMealLog') : t('trayLog', { calories: value })}</Text>
      </HStack>
    </Button>
  );
}

export type SearchFieldRef = { focus: () => void; /** Empties it, and puts the keyboard away if told to. */ clear: (andLeave?: boolean) => void; type: (text: string) => void };

type TrayFootProps = {
  tray: Tray;
  settings: FoodLog;
  isSearching: boolean;
  search: Ref<SearchFieldRef>;
  onType: (text: string) => void;
  onFocusChange: (isFocused: boolean) => void;
  onScan: () => void;
  onPhotograph: () => void;
};

/** What the day would have left and Log, over the ways to find a food that has no tile. Only the field stays while it is typed in. */
export function TrayFoot({ tray, settings, isSearching, search, onType, onFocusChange, onScan, onPhotograph }: TrayFootProps) {
  const field = useRef<TextFieldRef>(null);
  const clear = (andLeave = false) => {
    void field.current?.clear();
    onType('');
    if (andLeave) void field.current?.blur();
  };
  const type = (text: string) => {
    void field.current?.setText(text);
    onType(text);
  };
  useImperativeHandle(search, () => ({ focus: () => void field.current?.focus(), clear, type }));
  const { eaten, target, onlyThis, plate } = tray;
  return (
    <VStack spacing={Spacing.m}>
      {isSearching ? null : (
        <HStack spacing={Spacing.s}>
          {settings.showCaloriesRing ? <DayFigureLine figure={dayFigure(eaten, target)} /> : null}
          <Spacer minLength={0} />
          <LogButton calories={onlyThis.calories} isEmpty={plate.items.length === 0} onPress={() => void tray.submit()} />
        </HStack>
      )}
      {isSearching ? null : <Meters tray={tray} settings={settings} />}
      <HStack key="field" spacing={Spacing.s}>
        <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l }), frame({ maxWidth: Infinity, minHeight: ControlSize.foot }), background(Colors.secondaryFill, shapes.capsule())]}>
          <Image systemName={Symbol.search} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} />
          <TextField ref={field} placeholder={t('traySearchPrompt')} onTextChange={onType} onFocusChange={onFocusChange} modifiers={[Type.rowTitle, autocorrectionDisabled(), submitLabel('search'), lineLimit(1)]} />
        </HStack>
        {isSearching ? (
          <RoundButton label={t('traySearchDone')} systemImage={Symbol.close} onPress={() => clear(true)} />
        ) : (
          <>
            <RoundButton label={t('createFoodScanBarcode')} systemImage={Symbol.barcode} onPress={onScan} />
            <RoundButton label={t('nutritionPhotographMeal')} systemImage={Symbol.camera} onPress={onPhotograph} />
          </>
        )}
      </HStack>
    </VStack>
  );
}

type AmountFootProps = {
  tray: Tray;
  settings: FoodLog;
  /** Its food's key, and the item as it was when opened. */
  editing: { key: string; item: MealItem };
  onDone: () => void;
};

/** How much of a food was eaten, typed in large where the tile's own amount has risen to. The plate follows as it is typed. */
export function AmountFoot({ tray, settings, editing: { key, item }, onDone }: AmountFootProps) {
  const pick: Pick | undefined = tray.byKey.get(key);
  const counted = pick?.of === 'food' ? { units: servingUnits(pick.food), base: baseUnit(pick.food) } : { units: [], base: item.unit };
  // A unit the food has since lost is all it can be counted in: 3 slices are not 3 g.
  const { units, base } = [counted.base, ...counted.units.map(({ name }) => name)].includes(item.unit) ? counted : { units: [], base: item.unit };
  const field = useRef<TextFieldRef>(null);
  const [amount, setAmount] = useState<Amount>({ value: item.amount, unit: units.find(({ name }) => name === item.unit) });
  const text = useNativeState(amountText(item.amount));

  /** The item in the unit it is counted in now: the food worked out again when that has changed, else the one there scaled. */
  const itemOf = (next: Amount): MealItem =>
    (next.unit?.name ?? base) === item.unit || !pick ? withAmount(item, next.value) : pickedItem(pick, next, item.itemId);
  const change = (next: Amount) => {
    setAmount(next);
    if (next.value > 0) tray.setItem(itemOf(next));
  };
  const set = (next: Amount) => {
    change(next);
    void field.current?.setText(amountText(next.value));
  };
  const nudge = (by: 1 | -1) => set({ ...amount, value: nudged(amount.value, amount.unit?.name ?? base, by) });
  const done = () => {
    if (amount.value <= 0) tray.remove(key);
    onDone();
  };

  const calories = t('unitKcal', { value: formatNumber(itemMacros(itemOf(amount)).calories) });
  const roll = useRoll(calories);
  const usual = pick && tray.asItem(pick);
  const isUsual = usual && usual.unit === (amount.unit?.name ?? base) && usual.amount === amount.value;
  return (
    <VStack spacing={Spacing.m}>
      <HStack alignment="firstTextBaseline" spacing={Spacing.s}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), lineLimit(1)]}>{item.displayName}</Text>
        <Spacer minLength={0} />
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit(), lineLimit(1), fixedSize(), ...roll]}>{calories}</Text>
      </HStack>
      <HStack spacing={Spacing.s}>
        <RoundButton label={t('trayLess', { name: item.displayName })} systemImage={Symbol.decrease} onPress={() => nudge(-1)} />
        <HStack alignment="firstTextBaseline" spacing={Spacing.xs} modifiers={[frame({ maxWidth: Infinity })]}>
          <Lift name={editorSpot} from={amountSpot(key)}>
            <TextField
              ref={field}
              text={text}
              autoFocus
              placeholder="0"
              onTextChange={(typed) => {
                const value = enteredAmount(typed);
                if (value !== amount.value) change({ ...amount, value });
              }}
              // All of it selected, so typing replaces the amount.
              onFocusChange={(isFocused) => isFocused && void field.current?.setSelection(0, amountText(amount.value).length)}
              modifiers={[Type.figure, monospacedDigit(), keyboardType('decimal-pad'), multilineTextAlignment('trailing'), minimumScaleFactor(0.5), frame({ maxWidth: TraySize.amount }), accessibilityLabel(t('addMealAmount'))]}
            />
          </Lift>
          {units.length > 0 ? (
            <Picker
              label={t('addMealUnit')}
              selection={amount.unit?.name ?? base}
              onSelectionChange={(name) => set(inUnit(amount, units.find((unit) => unit.name === name)))}
              modifiers={[pickerStyle('menu'), labelsHidden(), fixedSize()]}>
              {[...units.map(({ name }) => name), base].map((name) => (
                <Text key={name} modifiers={[tag(name)]}>
                  {name}
                </Text>
              ))}
            </Picker>
          ) : (
            <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Ink.secondary)]}>{unitName(base)}</Text>
          )}
        </HStack>
        <RoundButton label={t('trayMore', { name: item.displayName })} systemImage={Symbol.add} onPress={() => nudge(1)} />
      </HStack>
      <Meters tray={tray} settings={settings} />
      <HStack spacing={Spacing.s}>
        {usual && !isUsual ? (
          <QuietButton
            label={t('trayUsual', { amount: itemAmount(usual) })}
            onPress={() => set({ value: usual.amount, unit: units.find(({ name }) => name === usual.unit) })}
          />
        ) : null}
        <QuietButton
          label={t('trayRemove')}
          onPress={() => {
            tray.remove(key);
            onDone();
          }}
        />
        <Spacer minLength={0} />
        <Button onPress={done} modifiers={[buttonStyle('plain')]}>
          <HStack modifiers={[padding({ horizontal: Spacing.xl }), frame({ minHeight: ControlSize.row }), background(Colors.accent, shapes.capsule()), contentShape(shapes.capsule()), fixedSize()]}>
            <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Colors.onAccent)]}>{t('trackerColumnDone')}</Text>
          </HStack>
        </Button>
      </HStack>
    </VStack>
  );
}
