import { Button, HStack, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityHint, accessibilityLabel, accessibilityValue, background, buttonStyle, contentShape, controlSize, fixedSize, foregroundStyle, frame, lineLimit,
  minimumScaleFactor, monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { type Macros, macroProgress } from '@maths';

import { QuietButton, type SymbolName } from '@/design/components';
import { useRoll } from '@/design/roll';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { FillBar, PopIn } from '@/design/views';
import * as format from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { type DayFigure, type FoodLog, type PlateMacro, dayFigure, isMet, macroOf, plateMacros } from './mealDay';
import { macroName } from './text';
import type { AddMode } from './useLogMeal';

const units: Record<DayFigure['kind'], MessageKey> = { left: 'nutritionKcalLeft', toEat: 'nutritionKcalToEat', over: 'nutritionKcalOver', eaten: 'nutritionKcalEaten' };

type DayFootProps = { day: string; eaten: Macros; target?: Macros; settings: FoodLog; /** Opens the logger, the picker as `adds` has it. */ onLog: (adds?: AddMode) => void };

/** What the day has left, at the foot of the screen, with the ways to log beside it and its macros under it. */
export function DayFoot({ day, eaten, target, settings, onLog }: DayFootProps) {
  const { push, present } = useNavigation();
  const shown = shownMacros(settings);
  return (
    <VStack spacing={Spacing.m}>
      <HStack spacing={Spacing.s}>
        {settings.showCaloriesRing ? (
          <DayFigureLine figure={dayFigure(eaten, target)} />
        ) : null}
        <Spacer minLength={0} />
        <RoundButton label={t('createFoodScanBarcode')} systemImage={Symbol.barcode} onPress={() => onLog('scan')} />
        <RoundButton label={t('nutritionPhotographMeal')} systemImage={Symbol.camera} onPress={() => onLog('photo')} />
        <Button onPress={() => onLog()} modifiers={[buttonStyle('plain'), accessibilityLabel(t('nutritionLogMeal'))]}>
          <HStack
            spacing={Spacing.xs}
            modifiers={[
              foregroundStyle(Colors.onAccent), padding({ leading: Spacing.l, trailing: Spacing.l }), frame({ minHeight: ControlSize.foot }), background(Colors.accent, shapes.capsule()),
              contentShape(shapes.capsule()), fixedSize(),
            ]}>
            <Image systemName={Symbol.add} modifiers={[Type.rowTitleStrong]} />
            <Text modifiers={[Type.rowTitleStrong]}>{t('addMealLog')}</Text>
          </HStack>
        </Button>
      </HStack>
      {!target ? (
        <HStack spacing={Spacing.m}>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), frame({ maxWidth: Infinity, alignment: 'leading' })]}>{t('nutritionNoTargets')}</Text>
          <QuietButton label={t('nutritionSetTargets')} onPress={() => present({ sheet: 'dietPlan' })} modifiers={[controlSize('large')]} />
        </HStack>
      ) : shown.length > 0 ? (
        <Button onPress={() => push({ screen: 'nutritionOverview', day })} modifiers={[buttonStyle('plain'), accessibilityHint(t('nutritionOverviewTitle'))]}>
          <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
            {shown.map((macro) => (
              <MacroMeter key={macro} macro={macro} eaten={macroOf(macro, eaten)} target={macroOf(macro, target)} />
            ))}
          </HStack>
        </Button>
      ) : null}
    </VStack>
  );
}

/** The macros the settings have on the card. */
export function shownMacros({ showProteinRing, showCarbsRing, showFatRing }: FoodLog): PlateMacro[] {
  const shows: Record<PlateMacro, boolean> = { protein: showProteinRing, carbs: showCarbsRing, fat: showFatRing };
  return plateMacros.filter((macro) => shows[macro]);
}

/** The day's big figure, over what it is. */
export function DayFigureLine({ figure: { kind, calories } }: { figure: DayFigure }) {
  const value = formatNumber(calories);
  const roll = useRoll(value);
  return (
    <VStack alignment="leading" spacing={0}>
      <Text modifiers={[Type.figure, foregroundStyle(Ink.primary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5), accessibilityLabel(t(units[kind])), accessibilityValue(value), ...roll]}>{value}</Text>
      <HStack spacing={Spacing.xs}>
        <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary), lineLimit(1), accessibilityHidden(true)]}>{t(units[kind])}</Text>
        {kind === 'eaten' ? null : <MethodInfoButton method="habits.adherenceBand" />}
      </HStack>
    </VStack>
  );
}

export const RoundButton = ({ label, systemImage, onPress }: { label: string; systemImage: SymbolName; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(label)]}>
    <HStack modifiers={[frame({ width: ControlSize.foot, height: ControlSize.foot }), background(Colors.secondaryFill, shapes.circle()), contentShape(shapes.circle())]}>
      <Image systemName={systemImage} modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]} />
    </HStack>
  </Button>
);

/** A macro against its target, with a check once enough protein is eaten: it is the one to reach, where the others are to stay near. */
export function MacroMeter({ macro, eaten, target, base }: { macro: PlateMacro; eaten: number; target: number; /** How much of `eaten` is logged already, when some is only on the plate. */ base?: number }) {
  const isReached = macro === 'protein' && isMet(eaten, target);
  return (
    <VStack
      spacing={Spacing.xs}
      modifiers={[
        frame({ maxWidth: Infinity }), accessibilityElement('ignore'), accessibilityLabel(t(macroName[macro])),
        accessibilityValue([`${format.grams(eaten)} / ${format.grams(target)}`, ...(isReached ? [t('calendarGoalMet')] : [])].join(', ')),
      ]}>
      <HStack spacing={Spacing.xxs} modifiers={[lineLimit(1), minimumScaleFactor(0.75)]}>
        <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.primary)]}>{t(macroName[macro])}</Text>
        {isReached ? (
          <PopIn>
            <Image systemName={Symbol.selected} modifiers={[Type.labelStrong, foregroundStyle(Colors.success)]} />
          </PopIn>
        ) : null}
        <Spacer minLength={0} />
        <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary), monospacedDigit()]}>{`${formatNumber(eaten)}/${formatNumber(target)}`}</Text>
      </HStack>
      <FillBar value={macroProgress(eaten, target)} base={base === undefined ? undefined : macroProgress(base, target)} color={Colors.metric[macro]} />
    </VStack>
  );
}
