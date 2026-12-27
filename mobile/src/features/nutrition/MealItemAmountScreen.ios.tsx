import { ContentUnavailableView } from '@expo/ui/swift-ui';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';
import { useNavigation } from '@/navigation';

import { AmountForm } from './AmountForm';
import { withAmount } from './logMeal';
import { unitName } from './text';
import { useMealActions } from './useMealActions';

/** Corrects the amount of a food in a logged meal. */
export function MealItemAmountScreen({ mealId, itemId }: { mealId: string; itemId: string }) {
  const { uid } = useUserData();
  const { pop } = useNavigation();
  const { changeItem } = useMealActions();
  const meal = valueOf(useLive(sources.meals(uid)))?.find((one) => one.mealId === mealId);
  const item = meal?.items.find((one) => one.itemId === itemId);
  if (!meal || !item) return <ContentUnavailableView title={t('mealDetailNoItems')} systemImage={Symbol.meal} />;
  return <ItemAmount item={item} onSave={(changed) => void changeItem(meal, changed).then((isSaved) => isSaved && pop())} />;
}

/** The amount of an item that is there already, in the unit it was logged in. */
export const ItemAmount = ({ item, onSave }: { item: MealItem; onSave: (item: MealItem) => void }) => (
  <AmountForm title={item.displayName} opensAt={{ value: item.amount }} unitName={unitName(item.unit)} itemOf={({ value }) => withAmount(item, value)} actions={{ onSave }} />
);
