import { Alert } from 'react-native';

import { t } from '@/l10n';
import type { WeightGoal } from '@/models/user';
import type { Sheet } from '@/routes';

/** Opens the weight goal's questions. With one running, asks first whether to edit it or begin again from today's weight. */
export function openWeightGoal(present: (sheet: Sheet) => void, goal?: WeightGoal) {
  if (goal?.status !== 'active') return present({ sheet: 'weightGoal' });
  Alert.alert(t('weightGoalTitle'), t('weightGoalChoicesMessage'), [
    { text: t('weightGoalEdit'), onPress: () => present({ sheet: 'weightGoal', isEditing: true }) },
    { text: t('weightGoalStartNew'), onPress: () => present({ sheet: 'weightGoal' }) },
    { text: t('weightGoalCancel'), style: 'cancel' },
  ]);
}
