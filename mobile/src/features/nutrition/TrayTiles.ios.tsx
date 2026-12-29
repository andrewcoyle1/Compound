import { Button, HStack, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityHidden, accessibilityLabel, accessibilityValue, background, buttonStyle, contentShape, foregroundStyle, frame, lineLimit, minimumScaleFactor,
  monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { useRoll } from '@/design/roll';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, PlateSize, Spacing, TraySize, Type } from '@/design/tokens';
import { Lift, MacroBar, PopIn, Tile } from '@/design/views';
import { formatNumber, t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';

import { type FoodLog, itemMacros, macroEnergy, plateMacros, totalsOfItems } from './mealDay';
import { itemAmount } from './text';
import { type UsualMeal, mealFoods } from './tray';

/** What the amount in the editor is lifted by, and one on a tile. */
export const editorSpot = 'editor';
export const amountSpot = (key: string) => `amount ${key}`;

type UsualMealCardProps = { meal: UsualMeal; isOn: boolean; settings: FoodLog; onPress: () => void };

/** A whole meal eaten before, put on the plate with one tap. */
export function UsualMealCard({ meal, isOn, settings, onPress }: UsualMealCardProps) {
  const { first, second, rest } = mealFoods(meal.items);
  const macros = totalsOfItems(meal.items);
  const times = t('trayTimes', { count: meal.times });
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(isOn ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <Tile isOn={isOn}>
        <VStack alignment="leading" spacing={0} modifiers={[padding({ all: PlateSize.inset }), frame({ width: TraySize.meal, alignment: 'topLeading' }), accessibilityElement('combine')]}>
          <HStack alignment="top" spacing={Spacing.s}>
            <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), lineLimit(2)]}>{second ? t('trayMealTitle', { first, second }) : first}</Text>
            <Spacer minLength={0} />
            <HStack modifiers={[frame({ width: TraySize.mark, height: TraySize.mark }), background(isOn ? Colors.accent : Colors.secondaryFill, shapes.circle()), accessibilityHidden(true)]}>
              {isOn ? (
                <PopIn delay={0}>
                  <Image systemName={Symbol.selected} modifiers={[Type.labelStrong, foregroundStyle(Colors.onAccent)]} />
                </PopIn>
              ) : (
                <Image systemName={Symbol.add} modifiers={[Type.labelStrong, foregroundStyle(Ink.primary)]} />
              )}
            </HStack>
          </HStack>
          <Spacer minLength={Spacing.s} />
          {settings.showCaloriesInLogger ? (
            <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
              <Text modifiers={[Type.ghostFigure, foregroundStyle(Ink.primary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5)]}>{formatNumber(macros.calories)}</Text>
              <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary)]}>{t('nutritionOverviewKcal')}</Text>
            </HStack>
          ) : null}
          {settings.showMacrosInLogger ? <MacroBar parts={plateMacros.map((macro) => macroEnergy(macro, macros))} colors={plateMacros.map((macro) => Colors.metric[macro])} delay={0} /> : null}
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1), padding({ top: Spacing.s })]}>{[...rest, times].join(' · ')}</Text>
        </VStack>
      </Tile>
    </Button>
  );
}

type FoodTileProps = {
  /** As it is on the plate, or would be. */
  item: MealItem;
  isOn: boolean;
  settings: FoodLog;
  /** How long it waits to be outlined, in seconds, when it is one of a meal's. */
  delay: number;
  /** How many times its amount has come back from the editor. */
  returns: number;
  spot: string;
  onToggle: () => void;
  onNudge: (by: 1 | -1) => void;
  onEdit: () => void;
};

/** A food to put on the plate. While it is on, its amount is changed right there. */
export function FoodTile({ item, isOn, settings, delay, returns, spot, onToggle, onNudge, onEdit }: FoodTileProps) {
  const name = item.displayName;
  const calories = formatNumber(itemMacros(item).calories);
  const amount = itemAmount(item);
  const roll = useRoll(calories);
  const energy = t('unitKcal', { value: calories });
  return (
    <Tile isOn={isOn} delay={delay}>
      <VStack alignment="leading" spacing={0} modifiers={[frame({ maxWidth: Infinity, minHeight: TraySize.tile, alignment: 'topLeading' })]}>
        <Button
          onPress={onToggle}
          modifiers={[
            buttonStyle('plain'), accessibilityLabel(name), accessibilityValue([amount, ...(settings.showCaloriesInLogger ? [energy] : [])].join(', ')),
            ...(isOn ? [accessibilityAddTraits(['isSelected'])] : []),
          ]}>
          <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[padding({ horizontal: PlateSize.inset, top: PlateSize.inset }), frame({ maxWidth: Infinity, maxHeight: Infinity, alignment: 'topLeading' }), contentShape(shapes.rectangle())]}>
            <HStack alignment="top" spacing={Spacing.xs}>
              <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary), lineLimit(isOn ? 1 : 2)]}>{name}</Text>
              <Spacer minLength={0} />
              {isOn ? null : <Image systemName={Symbol.add} modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.secondary)]} />}
            </HStack>
            {isOn ? null : <Spacer minLength={0} />}
            {!isOn && settings.showPortionInLogger ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>{amount}</Text> : null}
            {settings.showCaloriesInLogger ? (
              <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit(), lineLimit(1), ...(isOn ? [] : [padding({ bottom: PlateSize.inset })]), ...roll]}>{energy}</Text>
            ) : null}
          </VStack>
        </Button>
        {isOn ? (
          <HStack spacing={0} modifiers={[padding({ horizontal: Spacing.xs, bottom: Spacing.xs })]}>
            <Nudge by={-1} name={name} delay={delay} onPress={() => onNudge(-1)} />
            <Button onPress={onEdit} modifiers={[buttonStyle('plain'), accessibilityLabel(t('trayChangeAmount', { name })), accessibilityValue(amount)]}>
              <HStack modifiers={[frame({ maxWidth: Infinity, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
                <Lift name={spot} from={returns > 0 ? editorSpot : undefined} move={returns}>
                  <Text modifiers={[Type.metricSmall, foregroundStyle(Ink.primary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.6)]}>{amount}</Text>
                </Lift>
              </HStack>
            </Button>
            <Nudge by={1} name={name} delay={delay} onPress={() => onNudge(1)} />
          </HStack>
        ) : null}
      </VStack>
    </Tile>
  );
}

const Nudge = ({ by, name, delay, onPress }: { by: 1 | -1; name: string; delay: number; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(t(by > 0 ? 'trayMore' : 'trayLess', { name }))]}>
    <HStack modifiers={[frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]}>
      <PopIn delay={delay}>
        <HStack modifiers={[frame({ width: TraySize.nudge, height: TraySize.nudge }), background(Colors.secondaryFill, shapes.circle())]}>
          <Image systemName={by > 0 ? Symbol.add : Symbol.decrease} modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary)]} />
        </HStack>
      </PopIn>
    </HStack>
  </Button>
);
