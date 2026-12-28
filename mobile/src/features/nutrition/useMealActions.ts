import * as Haptics from 'expo-haptics';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { askForReviewAfter } from '@/features/review/askForReview';
import { daysInARow } from '@/features/review/review';
import { t } from '@/l10n';
import type { MealItem, MealLog } from '@/models/nutrition';
import { tellFailure } from '@/tellFailure';

import { copied, copiedDay, itemChanged, itemDeleted, mealDeleted, mealSaved, movedTo } from './logMeal';

/** What can be done to logged meals. Each says so if it can't be saved on the device, and answers whether it was. */
export function useMealActions() {
  const { uid, store } = useUserData();
  const logged = valueOf(useLive(sources.meals(uid)));

  const add = async (event: string, meal: MealLog, failure: string) => {
    const isSaved = await apply(event, [mealSaved(meal)], failure);
    const days = [...(logged ?? []), meal].map(({ date }) => dayKeyOf(date));
    if (isSaved) askForReviewAfter({ after: 'food', daysInARow: daysInARow(days, dayKeyOf(new Date())) });
    return isSaved;
  };

  const apply = async (event: string, changes: Change[], failure: string): Promise<boolean> => {
    try {
      await applyChanges(store, changes);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track(`${event}_Success`);
      return true;
    } catch (error) {
      reportError('Could not save a meal', error);
      tellFailure(failure, t('mealDetailTryAgain'));
      return false;
    }
  };

  return {
    log: (meal: MealLog) => add('AddMealView_SaveMeal', meal, t('addMealSaveFailedTitle')),
    changeItem: (meal: MealLog, item: MealItem) => apply('MealDetailView_ChangeItem', [itemChanged(meal, item)], t('addMealSaveFailedTitle')),
    /** To another time, and that time's day. */
    move: (meal: MealLog, date: Date) => apply('MealDetailView_Move', [mealSaved(movedTo(meal, date))], t('addMealSaveFailedTitle')),
    deleteItem: (meal: MealLog, item: MealItem) => apply('MealDetailView_DeleteItem', [itemDeleted(meal, item.itemId)], t('nutritionDeleteFailed')),
    /** The same foods as a new meal now. Says so from another day, where the copy is out of sight. */
    async logAgain(meal: MealLog, day: string) {
      const now = new Date();
      const isLogged = await add('NutritionView_LogAgain', copied(meal, newId(), now), t('nutritionLogMealFailed'));
      if (isLogged && day !== dayKeyOf(now)) Alert.alert(t('nutritionLoggedAgainToday'));
    },
    deleteMeal: async (meal: MealLog) =>
      (await confirmed(t('mealDetailDeleteTitle'), t('mealDetailDeleteMessage'), t('mealDetailDeleteConfirm'))) &&
      apply('MealDetailView_Delete', [mealDeleted(meal)], t('mealDetailDeleteFailed')),
    copyDay: (meals: readonly MealLog[], day: string) => apply('TimelineActionsView_CopyDay', copiedDay(meals, day, newId).map(mealSaved), t('timelineCopyFailed')),
    clearDay: async (meals: readonly MealLog[]) =>
      (await confirmed(t('timelineClearTitle'), t('timelineClearMessage', { count: meals.length }), t('timelineClearDay'))) &&
      apply('TimelineActionsView_ClearDay', meals.map(mealDeleted), t('timelineClearFailed')),
  };
}
