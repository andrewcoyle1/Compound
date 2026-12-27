import { Button, Divider, HStack, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, buttonStyle, contentShape, fixedSize, foregroundStyle, frame, labelStyle, lineLimit, monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { Glyph } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ControlSize, IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { CardSlice } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';

import { type FoodLog, itemMacros } from './mealDay';
import { itemDetail } from './text';

type MealItemRowProps = {
  item: MealItem;
  settings: FoodLog;
  /** Beside the meal's first food. */
  time?: Date;
  /** Whether it is at the top and the foot of its meal's card. */
  isFirst: boolean;
  isLast: boolean;
  onPress?: () => void;
  onEdit?: () => void;
};

/** A food on its meal's card, with the meal's time beside the first of them. */
export function MealItemRow({ item, settings, time, isFirst, isLast, onPress, onEdit }: MealItemRowProps) {
  const isLeft = settings.timestampSide === 'left';
  const gutter = settings.showsFoodTimestamps ? (
    <HStack modifiers={[frame({ width: Spacing.gutter, alignment: isLeft ? 'leading' : 'trailing' })]}>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), fixedSize()]}>{time ? format.time(time) : ''}</Text>
    </HStack>
  ) : null;
  return (
    <HStack>
      {isLeft ? gutter : null}
      <CardSlice isFirst={isFirst} isLast={isLast}>
        <VStack spacing={0}>
          {/* At the top: a row is drawn over the foot of the one above it. */}
          {isFirst ? null : <Divider modifiers={[padding({ leading: Spacing.l })]} />}
          <HStack spacing={Spacing.xs} modifiers={[padding({ leading: Spacing.l, trailing: onEdit ? Spacing.xs : Spacing.l, vertical: Spacing.s })]}>
            {onPress ? (
              <Button onPress={onPress} modifiers={[buttonStyle('plain')]}>
                <MealItemLabel item={item} settings={settings} />
              </Button>
            ) : (
              <MealItemLabel item={item} settings={settings} />
            )}
            {onEdit ? (
              <Button
                label={t('nutritionEditItem', { name: item.displayName })}
                systemImage={Symbol.edit}
                onPress={onEdit}
                modifiers={[
                  labelStyle('iconOnly'), buttonStyle('plain'), Type.rowDetail, foregroundStyle(Ink.secondary), frame({ width: ControlSize.row, height: ControlSize.row }),
                  contentShape(shapes.rectangle()),
                ]}
              />
            ) : null}
          </HStack>
        </VStack>
      </CardSlice>
      {isLeft ? null : gutter}
    </HStack>
  );
}

export function MealItemLabel({ item, settings }: { item: MealItem; settings: FoodLog }) {
  const shows = !settings.hideFoodDetails;
  return (
    <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
      {settings.showFoodImageInTimeline ? <Glyph name={Symbol.meal} size={IconSize.small} style={Ink.secondary} /> : null}
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <HStack alignment="firstTextBaseline" spacing={Spacing.s}>
          <Text modifiers={[Type.rowTitle, lineLimit(2), frame({ maxWidth: Infinity, alignment: 'leading' })]}>{item.displayName}</Text>
          {shows && settings.showCaloriesInTimeline ? (
            <Text modifiers={[Type.metricSmall, monospacedDigit(), fixedSize()]}>{format.kcal(itemMacros(item).calories)}</Text>
          ) : null}
        </HStack>
        {/* Wraps, so the amount always shows. */}
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), fixedSize({ horizontal: false, vertical: true })]}>
          {itemDetail(item, { calories: false, macros: shows && settings.showMacrosInTimeline })}
        </Text>
      </VStack>
    </HStack>
  );
}
