import * as Haptics from 'expo-haptics';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { type MessageKey, t } from '@/l10n';
import type { MealItem, MealLog } from '@/models/nutrition';

import { type Change, copied, copiedDay, itemChanged, itemDeleted, mealDeleted, mealSaved } from './logMeal';

/** What can be done to logged meals. Each says so if it can't be saved on the device, and answers whether it was. */
export function useMealActions() {
  const { store } = useUserData();

  const apply = async (changes: Change[], failure: string): Promise<boolean> => {
    try {
      await Promise.all(changes.map(({ path, stored }) => (stored ? store.merge(path, stored) : store.delete(path))));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      return true;
    } catch (error) {
      reportError('Could not save a meal', error);
      Alert.alert(failure, t('mealDetailTryAgain'));
      return false;
    }
  };

  /** Asks first: a delete can't be undone. */
  const confirmed = (title: MessageKey, message: string, button: MessageKey) =>
    new Promise<boolean>((resolve) =>
      Alert.alert(t(title), message, [
        { text: t('trackerCancel'), style: 'cancel', onPress: () => resolve(false) },
        { text: t(button), style: 'destructive', onPress: () => resolve(true) },
      ]),
    );

  return {
    log: (meal: MealLog) => apply([mealSaved(meal)], t('addMealSaveFailedTitle')),
    changeItem: (meal: MealLog, item: MealItem) => apply([itemChanged(meal, item)], t('addMealSaveFailedTitle')),
    deleteItem: (meal: MealLog, item: MealItem) => apply([itemDeleted(meal, item.itemId)], t('nutritionDeleteFailed')),
    /** The same foods as a new meal now. Says so from another day, where the copy is out of sight. */
    async logAgain(meal: MealLog, day: string) {
      const now = new Date();
      const isLogged = await apply([mealSaved(copied(meal, newId(), now))], t('nutritionLogMealFailed'));
      if (isLogged && day !== dayKeyOf(now)) Alert.alert(t('nutritionLoggedAgainToday'));
    },
    deleteMeal: async (meal: MealLog) =>
      (await confirmed('mealDetailDeleteTitle', t('mealDetailDeleteMessage'), 'mealDetailDeleteConfirm')) &&
      apply([mealDeleted(meal)], t('mealDetailDeleteFailed')),
    copyDay: (meals: readonly MealLog[], day: string) => apply(copiedDay(meals, day, newId).map(mealSaved), t('timelineCopyFailed')),
    clearDay: async (meals: readonly MealLog[]) =>
      (await confirmed('timelineClearTitle', t('timelineClearMessage', { count: meals.length }), 'timelineClearDay')) &&
      apply(meals.map(mealDeleted), t('timelineClearFailed')),
  };
}
