import { Button, ContentUnavailableView, DatePicker, HStack, List, Section, SwipeActions, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { datePickerStyle, frame, labelStyle, navigationBarTitleDisplayMode, navigationTitle, padding, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { dayKeyOf } from '@/day';
import { ListRowButton, LoadingView, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Spacing } from '@/design/tokens';
import { mealMacros } from '@/features/today/day';
import * as format from '@/format';
import { t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';
import { useNavigation } from '@/navigation';

import { macroOf, macros } from './mealDay';
import { itemAmount, itemDetail, macroName } from './text';
import { useMealActions } from './useMealActions';

/** A meal that was logged: when it was eaten, what it came to and what was in it, all of which can be corrected here. */
export function MealDetailScreen({ mealId }: { mealId: string }) {
  const { uid } = useUserData();
  const { pop } = useNavigation();
  const { deleteMeal } = useMealActions();
  const meal = valueOf(useLive(sources.meals(uid)))?.find((one) => one.mealId === mealId);
  return (
    <Toolbar modifiers={[navigationTitle(t('mealDetailTitle')), navigationBarTitleDisplayMode('inline')]}>
      <MealDetail mealId={mealId} />
      {meal ? (
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Button
              label={t('mealDetailDelete')}
              systemImage={Symbol.delete}
              onPress={() => void deleteMeal(meal).then((isDeleted) => isDeleted && pop())}
              modifiers={[labelStyle('iconOnly')]}
            />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function MealDetail({ mealId }: { mealId: string }) {
  const { uid } = useUserData();
  const { push, pop } = useNavigation();
  const { move, deleteItem, logAgain } = useMealActions();
  const meals = useLive(sources.meals(uid));
  if (meals.status === 'failed') return <LoadFailure title={t('nutritionDayLoadFailed')} />;
  const logged = valueOf(meals);
  if (!logged) return <LoadingView />;
  const meal = logged.find((one) => one.mealId === mealId);
  if (!meal) return <ContentUnavailableView title={t('mealDetailNoItems')} systemImage={Symbol.meal} description={t('mealDetailNoItemsMessage')} />;

  const totals = mealMacros(meal);
  // The meal goes with its last food.
  const remove = (item: MealItem) => void deleteItem(meal, item).then((isDeleted) => isDeleted && meal.items.length === 1 && pop());
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <DatePicker
          title={t('addMealTimeTitle')}
          selection={meal.date}
          displayedComponents={['date', 'hourAndMinute']}
          onDateChange={(date) => void move(meal, date)}
          modifiers={[datePickerStyle('compact')]}
        />
        <HStack modifiers={[padding({ vertical: Spacing.s })]}>
          {macros.map((macro) => (
            <HStack key={macro} modifiers={[frame({ maxWidth: Infinity })]}>
              <Stat value={macro === 'calories' ? format.kcal(totals.calories) : format.grams(macroOf(macro, totals))} label={t(macroName[macro])} alignment="center" />
            </HStack>
          ))}
        </HStack>
      </Section>
      <Section title={t('mealDetailItems')}>
        {meal.items.length > 0 ? (
          meal.items.map((item) => (
            <SwipeActions key={item.itemId}>
              <ListRowButton
                title={item.displayName}
                subtitle={itemDetail(item, { calories: true, macros: true, amount: false })}
                detail={itemAmount(item)}
                onPress={() => push({ screen: 'mealItemAmount', mealId, itemId: item.itemId })}
              />
              <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
                <Button label={t('nutritionDeleteItem')} systemImage={Symbol.delete} role="destructive" onPress={() => remove(item)} />
              </SwipeActions.Actions>
            </SwipeActions>
          ))
        ) : (
          <ContentUnavailableView title={t('mealDetailNoItems')} systemImage={Symbol.meal} description={t('mealDetailNoItemsMessage')} />
        )}
      </Section>
      <Section>
        <Button label={t('nutritionLogMealAgain')} systemImage={Symbol.logAgain} onPress={() => void logAgain(meal, dayKeyOf(meal.date))} />
      </Section>
    </List>
  );
}
