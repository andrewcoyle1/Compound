import { ContentUnavailableView, Label, List, Section, Text, Toolbar, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { CallToActionButton, ListRow, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { prebuiltMesocycles } from '@/features/library/prebuilt';
import { WorkoutButton } from '@/features/library/WorkoutsScreen';
import { formatNumber, t } from '@/l10n';
import type { Mesocycle } from '@/models/training';
import { useNavigation } from '@/navigation';

import { MesocycleHeader, workoutCount } from './MesocycleHeader';
import { isRest } from './schedule';
import { useProgramActions } from './useProgramActions';

const deloadNames = { none: 'none', start: 'programDeloadFirst', end: 'programDeloadLast' } as const satisfies Record<Mesocycle['deload'], string>;

/** A mesocycle that comes with the app: how it runs and its days, before starting it. */
export function PrebuiltMesocycleScreen({ mesocycleId }: { mesocycleId: string }) {
  const mesocycle = prebuiltMesocycles().find(({ id }) => id === mesocycleId);
  const { pop } = useNavigation();
  const { startPrebuilt } = useProgramActions();
  const start = async (chosen: Mesocycle) => {
    if (await startPrebuilt(chosen)) pop();
  };
  return (
    <Toolbar modifiers={[navigationTitle(mesocycle?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {mesocycle ? (
        <FootButton button={<CallToActionButton label={t('programStartMesocycle')} onPress={() => void start(mesocycle)} />}>
          <Overview mesocycle={mesocycle} />
        </FootButton>
      ) : (
        <ContentUnavailableView title={t('programNoMesocycles')} systemImage={Symbol.mesocycle} />
      )}
    </Toolbar>
  );
}

function Overview({ mesocycle }: { mesocycle: Mesocycle }) {
  const { workoutTemplates: days, numMicrocycles, deload, periodisation } = mesocycle;
  const row = (title: string, value: string) => <ListRow title={title} accessory={<RowValue>{value}</RowValue>} />;
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section>
        <MesocycleHeader mesocycle={mesocycle} />
      </Section>
      <Section title={t('onboardingOverview')}>
        {row(t('programDaysPerMicrocycle'), formatNumber(days.length))}
        {row(t('programWorkoutsPerMicrocycle'), formatNumber(workoutCount(mesocycle)))}
        {row(t('programMicrocycles'), formatNumber(numMicrocycles))}
        {row(t('programDeload'), t(deloadNames[deload]))}
        {row(t('programPeriodization'), t(periodisation ? 'programOn' : 'workoutSettingsOff'))}
      </Section>
      <Section title={t('programDays')}>
        {days.map((day, index) => (
          <VStack key={`${index} ${day.workoutId}`} alignment="leading" spacing={Spacing.xs}>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('programDayNumber', { number: index + 1 })}</Text>
            {isRest(day) ? (
              <Label title={t('programRest')} systemImage={Symbol.restDay} modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary), accessibilityElement('combine')]} />
            ) : (
              // What each exercise asks for is on the workout's own screen.
              <WorkoutButton plan={day} mesocycleId={mesocycle.id} />
            )}
          </VStack>
        ))}
      </Section>
    </List>
  );
}
