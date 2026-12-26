import { Button, ContentUnavailableView, HStack, List, Section, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { frame, labelStyle, navigationBarTitleDisplayMode, navigationTitle, padding, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { LoadingView, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Spacing } from '@/design/tokens';
import { mealMacros } from '@/features/today/day';
import * as format from '@/format';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { defaultFoodLog, macroOf, macros } from './mealDay';
import { MealItemLabel } from './MealItemRow';
import { macroName } from './text';
import { useMealActions } from './useMealActions';

/** A meal that was logged: what it came to and what was in it. */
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
  const meals = useLive(sources.meals(uid));
  if (meals.status === 'failed') return <LoadFailure title={t('nutritionDayLoadFailed')} />;
  const logged = valueOf(meals);
  if (!logged) return <LoadingView />;
  const meal = logged.find((one) => one.mealId === mealId);
  if (!meal) return <ContentUnavailableView title={t('mealDetailNoItems')} systemImage={Symbol.meal} description={t('mealDetailNoItemsMessage')} />;

  const totals = mealMacros(meal);
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section title={format.shortDateTime(meal.date)}>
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
          meal.items.map((item) => <MealItemLabel key={item.itemId} item={item} settings={defaultFoodLog} />)
        ) : (
          <ContentUnavailableView title={t('mealDetailNoItems')} systemImage={Symbol.meal} description={t('mealDetailNoItemsMessage')} />
        )}
      </Section>
    </List>
  );
}
