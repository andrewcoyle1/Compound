import { List, Section, Toolbar } from '@expo/ui/swift-ui';
import { navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { ListRowButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { notBuilt } from '@/notBuilt';

/** The Training tab: everything the user has built or done. */
export function TrainingScreen() {
  const { push } = useNavigation();
  return (
    <Toolbar modifiers={[navigationTitle(t('tabTraining'))]}>
      <List modifiers={[scrollIndicators('hidden')]}>
        <Section title={t('trainingLibraryHeader')}>
          <ListRowButton title={t('programMacrocyclesTitle')} systemImage={Symbol.macrocycle} onPress={notBuilt} />
          <ListRowButton title={t('programMesocyclesTitle')} systemImage={Symbol.library} onPress={notBuilt} />
          <ListRowButton title={t('trainingWorkoutsRow')} systemImage={Symbol.workout} onPress={notBuilt} />
          <ListRowButton title={t('trainingExercisesRow')} systemImage={Symbol.exercise} onPress={() => push({ screen: 'exercises' })} />
          <ListRowButton title={t('workoutHistoryTitle')} systemImage={Symbol.history} onPress={() => push({ screen: 'workoutHistory' })} />
        </Section>
      </List>
    </Toolbar>
  );
}
