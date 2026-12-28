import { Button, HStack, Image, Label } from '@expo/ui/swift-ui';
import { accessibilityAddTraits, accessibilityLabel, buttonBorderShape, buttonStyle, foregroundStyle, contentShape, shapes } from '@expo/ui/swift-ui/modifiers';

import { bordered, ListRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing, Type } from '@/design/tokens';
import { formatNumber, t } from '@/l10n';

import type { FoodLog } from './mealDay';
import { type Amount, type Pick, pickName, pickedItem } from './portions';
import { itemDetail } from './text';

type FoodPickRowProps = {
  pick: Pick;
  /** The amount its figures are for, which is what + adds. */
  at: Amount;
  settings: FoodLog;
  /** How many times it is on the plate, or whether it is in the recipe. */
  added: number | boolean;
  onPress: () => void;
  onQuickAdd: () => void;
};

/** A food or recipe to put on the plate, with the figures for the amount + adds. */
export function FoodPickRow({ pick, at, settings, added, onPress, onQuickAdd }: FoodPickRowProps) {
  const name = pickName(pick);
  const { imageUrl } = pick.of === 'food' ? pick.food : pick.recipe;
  const detail = itemDetail(pickedItem(pick, at, ''), {
    calories: settings.showCaloriesInLogger,
    macros: settings.showMacrosInLogger,
    amount: settings.showPortionInLogger,
  });
  return (
    <HStack spacing={Spacing.s}>
      <Button onPress={onPress} modifiers={[buttonStyle('plain')]}>
        <HStack modifiers={[contentShape(shapes.rectangle())]}>
          <ListRow title={name} subtitle={detail || undefined} picture={settings.showFoodImageInLogger ? { name, image: imageUrl } : undefined} />
        </HStack>
      </Button>
      <Button
        onPress={onQuickAdd}
        modifiers={[
          ...bordered,
          buttonBorderShape(typeof added === 'number' && added > 0 ? 'capsule' : 'circle'),
          accessibilityLabel([t(pick.of === 'food' ? 'addMealQuickAddFood' : 'addMealQuickAddRecipe', { name }), typeof added === 'number' && added > 0 && t('addMealOnPlate', { count: added })].filter(Boolean).join(', ')),
          ...(added === true ? [accessibilityAddTraits(['isSelected'])] : []),
        ]}>
        {typeof added === 'number' && added > 0 ? <Label title={formatNumber(added)} systemImage={Symbol.selected} modifiers={[foregroundStyle(Ink.primary)]} /> : <Image systemName={added === true ? Symbol.selected : Symbol.add} modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]} />}
      </Button>
    </HStack>
  );
}
