import { Button, ContextMenu, HStack, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityLabel, background, buttonStyle, foregroundStyle, frame, lineLimit, minimumScaleFactor, monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, PlateSize, Spacing, Type } from '@/design/tokens';
import { MacroBar, Plate } from '@/design/views';
import { mealMacros } from '@/features/today/day';
import { mealNames } from '@/features/today/momentText';
import { mealName } from '@/features/today/moments';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { MealLog } from '@/models/nutrition';
import { useNavigation } from '@/navigation';

import { type FoodLog, foodsOnPlate, itemMacros, macroEnergy, plateMacros } from './mealDay';
import { macroInitials } from './text';
import { useMealActions } from './useMealActions';

const room = [padding({ all: PlateSize.inset }), frame({ maxWidth: Infinity, minHeight: PlateSize.height, alignment: 'topLeading' })];

type MealPlateProps = {
  meal: MealLog;
  settings: FoodLog;
  /** It takes the place of the ghost that was tapped, filling from its +. */
  pours: boolean;
  /** How long it waits before it pours, in seconds. */
  pourDelay?: number;
  /** How long its bar waits before it draws, in seconds. */
  delay: number;
};

/** A logged meal: when, how much, what it was made of and the foods in it. It opens into its page. */
export function MealPlate({ meal, settings, pours, pourDelay, delay }: MealPlateProps) {
  const { push } = useNavigation();
  const { logAgain, deleteMeal } = useMealActions();
  const open = () => push({ screen: 'mealDetail', mealId: meal.mealId, opensFrom: 'plate' });
  const macros = mealMacros(meal);
  const showsCalories = !settings.hideFoodDetails && settings.showCaloriesInTimeline;
  const { shown, more } = foodsOnPlate(meal);
  return (
    <ContextMenu>
      <ContextMenu.Trigger>
        <Button onPress={open} modifiers={[buttonStyle('plain')]}>
          <Plate plateId={meal.mealId} pours={pours} delay={pourDelay}>
            <VStack alignment="leading" spacing={0} modifiers={[...room, accessibilityElement('combine')]}>
              <HStack alignment="firstTextBaseline">
                <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), lineLimit(1)]}>{t(mealNames[mealName(meal.date)])}</Text>
                <Spacer />
                {settings.showsFoodTimestamps ? <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary), lineLimit(1), accessibilityLabel(format.time(meal.date))]}>{format.clock(meal.date)}</Text> : null}
              </HStack>
              {showsCalories ? <Calories value={formatNumber(macros.calories)} /> : null}
              {!settings.hideFoodDetails && settings.showMacrosInTimeline ? (
                <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ top: Spacing.s })]}>
                  <MacroBar parts={plateMacros.map((macro) => macroEnergy(macro, macros))} colors={plateMacros.map((macro) => Colors.metric[macro])} delay={delay} />
                  <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.75)]}>{macroInitials(macros)}</Text>
                </VStack>
              ) : null}
              <Spacer minLength={Spacing.m} />
              {shown.map((item) => (
                <HStack key={item.itemId} spacing={Spacing.s}>
                  <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>{item.displayName}</Text>
                  <Spacer minLength={0} />
                  {showsCalories ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit(), lineLimit(1)]}>{formatNumber(itemMacros(item).calories)}</Text> : null}
                </HStack>
              ))}
              {more > 0 ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('nutritionMoreFoods', { count: more })}</Text> : null}
            </VStack>
          </Plate>
        </Button>
      </ContextMenu.Trigger>
      <ContextMenu.Items>
        <Button label={t('nutritionViewMeal')} systemImage={Symbol.meal} onPress={open} />
        <Button label={t('nutritionLogMealAgain')} systemImage={Symbol.logAgain} onPress={() => void logAgain(meal, meal.dayKey)} />
        <Button label={t('mealDetailDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => void deleteMeal(meal)} />
      </ContextMenu.Items>
    </ContextMenu>
  );
}

const Calories = ({ value, isGhost = false }: { value: string; isGhost?: boolean }) => (
  <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
    <Text modifiers={[isGhost ? Type.ghostFigure : Type.figure, foregroundStyle(isGhost ? Ink.secondary : Ink.primary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5)]}>{value}</Text>
    <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary)]}>{t('nutritionOverviewKcal')}</Text>
  </HStack>
);

type GhostPlateProps = { title: string; calories?: number; detail: string; onPress: () => void };

/** Something eaten before, to log again with one tap. */
export const GhostPlate = ({ title, calories, detail, onPress }: GhostPlateProps) => (
  <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(t('nutritionLogNamed', { name: title }))]}>
    <Plate isGhost>
      <VStack alignment="leading" spacing={Spacing.xs} modifiers={room}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), lineLimit(2)]}>{title}</Text>
        {calories === undefined ? null : <Calories value={formatNumber(calories)} isGhost />}
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(3)]}>{detail}</Text>
        <Spacer minLength={0} />
        <HStack>
          <Spacer />
          <HStack modifiers={[frame({ width: ControlSize.row, height: ControlSize.row }), background(Colors.secondaryFill, shapes.circle()), accessibilityHidden(true)]}>
            <Image systemName={Symbol.add} modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary)]} />
          </HStack>
        </HStack>
      </VStack>
    </Plate>
  </Button>
);
