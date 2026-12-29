import { router } from 'expo-router';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { t } from '@/l10n';

import { mealDraft } from './mealDraft';
import type { Pick } from './portions';

/** How the logger first finds food, when not by its tiles. */
export type AddMode = 'search' | 'quickAdd' | 'scan' | 'library' | 'photo' | 'describe';
/** One of the user's own foods or recipes. */
export type PickToOpen = { of: Pick['of']; id: string; /** How many of a recipe's servings; else what is usual. */ servings?: number };

/** Opens the meal logger, on one food or recipe or with a way of adding food when given it, first asking what to do with a plate that was left unlogged. */
export function useLogMeal() {
  const { uid } = useUserData();
  return (at: Date, pick?: PickToOpen, adds?: AddMode) => {
    const open = (on: Date) =>
      router.push({ pathname: '/meal', params: { at: `${on.getTime()}`, ...(adds ? { adds } : {}), ...(pick ? { [pick.of]: pick.id, ...(pick.servings ? { servings: `${pick.servings}` } : {}) } : {}) } });
    const draft = mealDraft.read(uid);
    if (!draft) return open(at);
    Alert.alert(t('addMealDraftTitle'), draft.items.map(({ displayName }) => displayName).join(', '), [
      { text: t('addMealDraftContinue'), onPress: () => open(draft.date) },
      {
        text: t('addMealDraftDiscard'),
        style: 'destructive',
        onPress: () => {
          mealDraft.clear(uid);
          open(at);
        },
      },
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };
}
