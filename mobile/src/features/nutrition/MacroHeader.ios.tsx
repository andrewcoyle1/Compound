import { Button, Circle, HStack, ProgressView, ScrollView, Text, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityHidden, accessibilityLabel, accessibilityValue, buttonStyle, clipped, containerRelativeFrame, contentShape, foregroundStyle, frame, id, lineLimit,
  minimumScaleFactor, monospacedDigit, padding, scrollIndicators, scrollPosition, scrollTargetBehavior, scrollTargetLayout, shapes, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { type Macros, macroProgress, macroRemaining } from '@maths';

import { Colors, IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { formatNumber, t } from '@/l10n';

import { type FoodLog, type Macro, macroOf, macros } from './mealDay';
import { macroName } from './text';

type Page = 'consumed' | 'remaining';
const pages: readonly Page[] = ['consumed', 'remaining'];

type MacroHeaderProps = { eaten: Macros; target: Macros; settings: FoodLog; /** Opens the day's nutrients. */ onPress: () => void };

/** The day's calories and macros against their targets: what was eaten and, a swipe away, what is left. */
export function MacroHeader({ eaten, target, settings, onPress }: MacroHeaderProps) {
  const position = useNativeState<string | null>('consumed');
  const [page, setPage] = useState<string>('consumed');
  const shows: Record<Macro, boolean> = {
    calories: settings.showCaloriesRing,
    fat: settings.showFatRing,
    protein: settings.showProteinRing,
    carbs: settings.showCarbsRing,
  };
  const shown = macros.filter((macro) => shows[macro]);
  if (shown.length === 0) return null;
  /** A page is one button, so it is read out whole. */
  const spoken = (one: Page) =>
    shown
      .map((macro) => {
        const { figure } = barFigure({ eaten: macroOf(macro, eaten), target: macroOf(macro, target), page: one, showsOverages: settings.showOverages });
        return `${t(macroName[macro])} ${figure}`;
      })
      .join(', ');
  return (
    <VStack spacing={Spacing.m} modifiers={[padding({ bottom: Spacing.s })]}>
      <ScrollView
        axes="horizontal"
        modifiers={[
          scrollTargetBehavior('paging'), scrollIndicators('hidden'), scrollPosition(position, { onChange: (at) => at && setPage(at) }),
          // On an iPad it scrolls on into the margins, where the next page would show.
          clipped(),
        ]}>
        <HStack spacing={0} modifiers={[scrollTargetLayout()]}>
          {pages.map((one) => (
            <Button
              key={one}
              onPress={onPress}
              modifiers={[
                buttonStyle('plain'), accessibilityLabel(t('nutritionOverviewTitle')), accessibilityValue(spoken(one)), containerRelativeFrame({ axes: 'horizontal' }), id(one),
              ]}>
              <HStack spacing={Spacing.m} modifiers={[padding({ horizontal: Spacing.l }), contentShape(shapes.rectangle())]}>
                {shown.map((macro) => (
                  <MacroBar key={macro} macro={macro} eaten={macroOf(macro, eaten)} target={macroOf(macro, target)} page={one} showsOverages={settings.showOverages} />
                ))}
              </HStack>
            </Button>
          ))}
        </HStack>
      </ScrollView>
      <HStack spacing={Spacing.xs} modifiers={[accessibilityHidden(true)]}>
        {pages.map((one) => (
          <Circle key={one} modifiers={[foregroundStyle(one === page ? Ink.secondary : Ink.quaternary), frame({ width: IconSize.dot, height: IconSize.dot })]} />
        ))}
      </HStack>
    </VStack>
  );
}

type MacroBarProps = { macro: Macro; eaten: number; target: number; page: Page; showsOverages: boolean };

function barFigure({ eaten, target, page, showsOverages }: Omit<MacroBarProps, 'macro'>) {
  const left = macroRemaining({ total: eaten, target, showOverages: showsOverages });
  const isConsumed = page === 'consumed';
  const figure = isConsumed
    ? t('nutritionMacroConsumed', { total: formatNumber(eaten), target: formatNumber(target) })
    : t('macroLeft', { value: formatNumber(left) });
  return { left, isConsumed, figure };
}

function MacroBar({ macro, eaten, target, page, showsOverages }: MacroBarProps) {
  const { left, isConsumed, figure } = barFigure({ eaten, target, page, showsOverages });
  return (
    <VStack
      alignment="leading"
      spacing={Spacing.xs}
      modifiers={[frame({ maxWidth: Infinity })]}>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1), minimumScaleFactor(0.75)]}>{t(macroName[macro])}</Text>
      <HStack alignment="firstTextBaseline" spacing={Spacing.xxs} modifiers={[monospacedDigit(), lineLimit(1), minimumScaleFactor(0.75)]}>
        <Text modifiers={[Type.metricSmall, foregroundStyle(Ink.primary)]}>{isConsumed ? formatNumber(eaten) : figure}</Text>
        {isConsumed ? <Text modifiers={[Type.metricOf, foregroundStyle(Ink.secondary)]}>{`/${formatNumber(target)}`}</Text> : null}
      </HStack>
      <ProgressView value={macroProgress(isConsumed ? eaten : left, target)} modifiers={[tint(Colors.metric[macro])]} />
    </VStack>
  );
}
