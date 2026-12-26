import { Button, HStack, Text, VStack } from '@expo/ui/swift-ui';
import {
  background, buttonBorderShape, buttonStyle, contentShape, fixedSize, foregroundStyle, frame, labelStyle, lineLimit,
  padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { Glyph } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import * as format from '@/format';
import { t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';

import type { FoodLog } from './mealDay';
import { itemDetail } from './text';

type MealItemRowProps = {
  item: MealItem;
  settings: FoodLog;
  /** Beside the meal's first food. */
  time?: Date;
  onPress?: () => void;
  onEdit?: () => void;
};

/** A food on its card, with the meal's time beside the first of them. */
export function MealItemRow({ item, settings, time, onPress, onEdit }: MealItemRowProps) {
  const isLeft = settings.timestampSide === 'left';
  const gutter = settings.showsFoodTimestamps ? (
    <HStack modifiers={[frame({ width: Spacing.gutter, alignment: isLeft ? 'leading' : 'trailing' })]}>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), fixedSize()]}>{time ? format.time(time) : ''}</Text>
    </HStack>
  ) : null;
  return (
    <HStack>
      {isLeft ? gutter : null}
      <HStack
        spacing={Spacing.m}
        modifiers={[padding({ all: Spacing.l }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl }))]}>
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
            modifiers={[labelStyle('iconOnly'), buttonStyle('bordered'), buttonBorderShape('circle')]}
          />
        ) : null}
      </HStack>
      {isLeft ? null : gutter}
    </HStack>
  );
}

export function MealItemLabel({ item, settings }: { item: MealItem; settings: FoodLog }) {
  const shows = !settings.hideFoodDetails;
  return (
    <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
      {settings.showFoodImageInTimeline ? <Glyph name="fork.knife.circle.fill" style={Ink.secondary} /> : null}
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle, lineLimit(1)]}>{item.displayName}</Text>
        {/* Wraps, so the amount always shows. */}
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), fixedSize({ horizontal: false, vertical: true })]}>
          {itemDetail(item, { calories: shows && settings.showCaloriesInTimeline, macros: shows && settings.showMacrosInTimeline })}
        </Text>
      </VStack>
    </HStack>
  );
}
