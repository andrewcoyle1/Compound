import { List, Picker, Section, Text } from '@expo/ui/swift-ui';
import { labelsHidden, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';

import { weeklySessionGoal } from '@maths';

import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { bareRow } from '@/design/components';
import { t } from '@/l10n';
import { SheetPage } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';
import { tellFailure } from '@/tellFailure';

import { profileChange } from './profileChange';

const goals = [1, 2, 3, 4, 5, 6, 7];

/** How many workouts a week the user means to do. Picking one saves it and closes the sheet. */
export function WeeklyGoalSheet({ onClose }: { onClose: () => void }) {
  const { uid, profile, store } = useUserData();
  const goal = profile.weeklySessionGoal === undefined ? undefined : weeklySessionGoal(profile.weeklySessionGoal);
  const pick = async (picked: number) => {
    try {
      await applyChanges(store, [profileChange(uid, { weeklySessionGoal: picked })]);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('WeeklyGoalView_Save_Success', { goal: picked });
      onClose();
    } catch (error) {
      reportError('Could not save the weekly goal', error);
      tellFailure(t('weeklyGoalSaveFailed'), t('editorTryAgain'));
    }
  };
  return (
    <SheetPage title={t('weeklyGoalTitle')} onClose={onClose}>
      <List>
        <Section
          header={<MethodInfoHeader title={goal === undefined ? t('weeklyGoalPrompt') : t('profileSessionsAWeek', { count: goal })} method="habits.weeklyGoal" />}
          footer={<Text>{t('weeklyGoalFooter')}</Text>}>
          {/* Nothing is selected until a goal is set, so the usual 3 can still be picked. */}
          <Picker label={t('weeklyGoalTitle')} selection={goal ?? 0} onSelectionChange={(picked: number) => void pick(picked)} modifiers={[pickerStyle('segmented'), labelsHidden(), ...bareRow]}>
            {goals.map((count) => (
              <Text key={count} modifiers={[tag(count)]}>{`${count}`}</Text>
            ))}
          </Picker>
        </Section>
      </List>
    </SheetPage>
  );
}
