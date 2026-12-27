import { Button, ContentUnavailableView, HStack, Label, List, Section, Spacer, Text, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityHint, buttonStyle, contentShape, foregroundStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, searchable, shapes,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useDeferredValue, useState } from 'react';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { Chevron, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink } from '@/design/tokens';
import { mesocycleSymbol } from '@/features/programs/MesocycleHeader';
import { WorkoutEditorSheet } from '@/features/workoutEditor/WorkoutEditorSheet';
import { formatNumber, t } from '@/l10n';
import type { WorkoutTemplate } from '@/models/training';
import { useNavigation } from '@/navigation';

import { prebuiltWorkouts } from './prebuilt';
import { WorkoutPlanRow } from './WorkoutPlanRow';
import { byName, findWorkouts, mesocycleDays } from './workouts';

/** Every planned workout: the user's own, the days of their mesocycles, and the ones that come with the app. */
export function WorkoutsScreen({ isCreating: opensCreating = false }: { isCreating?: boolean }) {
  const [isCreating, setIsCreating] = useState(opensCreating);
  return (
    <WorkoutEditorSheet isPresented={isCreating} onClose={() => setIsCreating(false)}>
      <Toolbar modifiers={[navigationTitle(t('trainingWorkoutsRow')), navigationBarTitleDisplayMode('inline')]}>
        <Workouts />
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('editorNewWorkout')} systemImage={Symbol.add} onPress={() => setIsCreating(true)} modifiers={[labelStyle('iconOnly')]} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </WorkoutEditorSheet>
  );
}

function Workouts() {
  const { uid } = useUserData();
  const own = useLive(sources.workouts(uid));
  const cycles = useLive(sources.mesocycles(uid));
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());

  const status = statusOf(own, cycles);
  if (status === 'failed') return <LoadFailure title={t('workoutsLoadFailure')} />;
  if (status === 'loading') return <LoadingView />;

  const mine = valueOf(own) ?? [];
  const found = query ? findWorkouts(mine, query) : [];
  const inMesocycles = mesocycleDays(valueOf(cycles) ?? [], query);
  const days = inMesocycles.map(({ mesocycle, days: plans }) => (
    <Section
      key={mesocycle.id}
      header={<CountedHeader count={plans.length}>{<Label title={mesocycle.name} systemImage={mesocycleSymbol(mesocycle)} />}</CountedHeader>}
      footer={<Text>{t('workoutsMesocycleFooter')}</Text>}>
      {plans.map((plan) => (
        <WorkoutButton key={plan.workoutId} plan={plan} mesocycleId={mesocycle.id} />
      ))}
    </Section>
  ));
  return (
    <List modifiers={[scrollIndicators('hidden'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('workoutsSearchHint'), onChange: setTyped })]}>
      {query ? (
        <>
          {found.length + inMesocycles.length === 0 ? (
            <Section>
              <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
            </Section>
          ) : null}
          <WorkoutSection title={t('workoutsSearchHeader')} plans={found} />
          {days}
        </>
      ) : (
        <>
          <WorkoutSection title={t('workoutsCustomHeader')} plans={byName(mine)} />
          {days}
          <WorkoutSection title={t('workoutsPrebuiltHeader')} plans={byName(prebuiltWorkouts())} footer={t('workoutsPrebuiltFooter')} />
        </>
      )}
    </List>
  );
}

const CountedHeader = ({ count, children }: { count: number; children: ReactNode }) => (
  <HStack>
    {children}
    <Spacer />
    <Text modifiers={[foregroundStyle(Ink.secondary)]}>{formatNumber(count)}</Text>
  </HStack>
);

function WorkoutSection({ title, plans, footer }: { title: string; plans: readonly WorkoutTemplate[]; footer?: string }) {
  if (plans.length === 0) return null;
  return (
    <Section header={<CountedHeader count={plans.length}>{<Text>{title}</Text>}</CountedHeader>} footer={footer ? <Text>{footer}</Text> : undefined}>
      {plans.map((plan) => (
        <WorkoutButton key={plan.workoutId} plan={plan} />
      ))}
    </Section>
  );
}

/** A planned workout that opens. */
export function WorkoutButton({ plan, mesocycleId }: { plan: WorkoutTemplate; mesocycleId?: string }) {
  const { push } = useNavigation();
  return (
    <Button
      onPress={() => push({ screen: 'workoutPlan', workoutId: plan.workoutId, mesocycleId })}
      modifiers={[buttonStyle('plain'), accessibilityHint(t('workoutOpensPlanHint'))]}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <WorkoutPlanRow plan={plan} />
        <Spacer />
        <Chevron />
      </HStack>
    </Button>
  );
}
