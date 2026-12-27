import { router } from 'expo-router';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { t } from '@/l10n';

import { mealDraft } from './mealDraft';

/** Opens the meal logger, first asking what to do with a plate that was left unlogged. */
export function useLogMeal() {
  const { uid } = useUserData();
  const open = (at: Date) => router.push({ pathname: '/meal', params: { at: `${at.getTime()}` } });
  return (at: Date) => {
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
