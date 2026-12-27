import { Button, ContentUnavailableView, ContextMenu, DisclosureGroup, HStack, List, Menu, Section, Spacer, SwipeActions, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  buttonStyle, contentShape, foregroundStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { useState } from 'react';

import { useLive, useUserData } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { Chevron, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { prebuiltMesocycles } from '@/features/library/prebuilt';
import { WorkoutButton } from '@/features/library/WorkoutsScreen';
import { WorkoutPlanRow, dayInsets } from '@/features/library/WorkoutPlanRow';
import { byName } from '@/features/library/workouts';
import { t } from '@/l10n';
import type { Mesocycle } from '@/models/training';
import { useNavigation } from '@/navigation';

import { MesocycleEditorSheet, type OpenedMesocycle } from './MesocycleEditorSheet';
import { MesocycleHeader } from './MesocycleHeader';
import { isRest } from './schedule';
import { useProgramActions } from './useProgramActions';

/** The user's mesocycles, and the ones that come with the app. */
export function MesocyclesScreen({ isCreating = false }: { isCreating?: boolean }) {
  const { present, push } = useNavigation();
  const [opened, setOpened] = useState<OpenedMesocycle | undefined>(isCreating ? {} : undefined);
  return (
    <MesocycleEditorSheet opened={opened} onClose={() => setOpened(undefined)}>
      <Toolbar modifiers={[navigationTitle(t('programMesocyclesTitle')), navigationBarTitleDisplayMode('inline')]}>
        <Mesocycles onOpen={setOpened} />
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Menu label={t('programAddMesocycle')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
              <Button label={t('programCreateMesocycle')} systemImage={Symbol.mesocycle} onPress={() => setOpened({})} />
              <Button label={t('programImportProgramEllipsis')} systemImage={Symbol.importFile} onPress={() => present({ sheet: 'importProgram', onSaved: (opens) => push({ screen: 'macrocycles', opens }) })} />
            </Menu>
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </MesocycleEditorSheet>
  );
}

function Mesocycles({ onOpen }: { onOpen: (opened: OpenedMesocycle) => void }) {
  const { uid, profile } = useUserData();
  const { push } = useNavigation();
  const live = useLive(sources.mesocycles(uid));
  if (live.status === 'failed') return <LoadFailure title={t('trainingAnalyticsLoadFailure')} />;
  if (live.status === 'loading') return <LoadingView />;
  const mesocycles = live.value ?? [];
  const active = mesocycles.find(({ id }) => id === profile.submittedActiveMesocycleId);
  const saved = byName(mesocycles.filter((mesocycle) => mesocycle !== active));
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {active ? (
        <Section title={t('programActiveMesocycle')}>
          <OwnMesocycle mesocycle={active} onEdit={() => onOpen({ mesocycle: active })} />
        </Section>
      ) : null}
      {saved.length > 0 ? (
        <Section title={t('programSavedMesocycles')} footer={<Text>{t('programSavedMesocyclesFooter')}</Text>}>
          {saved.map((mesocycle) => (
            <OwnMesocycle key={mesocycle.id} mesocycle={mesocycle} onEdit={() => onOpen({ mesocycle })} canDelete />
          ))}
        </Section>
      ) : null}
      {mesocycles.length === 0 ? (
        <Section>
          <ContentUnavailableView
            title={t('programNoMesocycles')}
            systemImage={Symbol.mesocycle}
            description={t('programNoMesocyclesMessage')}
            actions={
              <Button onPress={() => onOpen({})} modifiers={[buttonStyle('borderedProminent')]}>
                <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('programCreateMesocycle')}</Text>
              </Button>
            }
          />
        </Section>
      ) : null}
      <Section title={t('programTemplates')} footer={<Text>{t('programTemplatesFooter')}</Text>}>
        {prebuiltMesocycles().map((mesocycle) => (
          <Button key={mesocycle.id} onPress={() => push({ screen: 'prebuiltMesocycle', mesocycleId: mesocycle.id })} modifiers={[buttonStyle('plain')]}>
            <HStack modifiers={[contentShape(shapes.rectangle())]}>
              <MesocycleHeader mesocycle={mesocycle} />
              <Spacer />
              <Chevron />
            </HStack>
          </Button>
        ))}
      </Section>
    </List>
  );
}

/** One of the user's, opening on its days. */
function OwnMesocycle({ mesocycle, onEdit, canDelete = false }: { mesocycle: Mesocycle; onEdit: () => void; canDelete?: boolean }) {
  const { present } = useNavigation();
  const { deleteMesocycle } = useProgramActions();
  const remove = <Button label={t('programDeleteMesocycle')} systemImage={Symbol.delete} role="destructive" onPress={() => void deleteMesocycle(mesocycle)} />;
  const header = (
    <ContextMenu>
      <ContextMenu.Trigger>
        <MesocycleHeader mesocycle={mesocycle} />
      </ContextMenu.Trigger>
      <ContextMenu.Items>
        <Button label={t('programEditMesocycle')} systemImage={Symbol.edit} onPress={onEdit} />
        <Button label={t('shareWithFriends')} systemImage={Symbol.share} onPress={() => present({ sheet: 'sendToFriends', plan: { kind: 'mesocycle', payload: mesocycle } })} />
        {canDelete ? remove : null}
      </ContextMenu.Items>
    </ContextMenu>
  );
  return (
    <DisclosureGroup>
      <DisclosureGroup.Label>
        {canDelete ? (
          <SwipeActions>
            {header}
            <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
              {remove}
            </SwipeActions.Actions>
          </SwipeActions>
        ) : (
          header
        )}
      </DisclosureGroup.Label>
      {mesocycle.workoutTemplates.map((day, index) => (
        <HStack key={`${index} ${day.workoutId}`} modifiers={[dayInsets]}>
          {isRest(day) ? <WorkoutPlanRow plan={day} /> : <WorkoutButton plan={day} mesocycleId={mesocycle.id} />}
        </HStack>
      ))}
    </DisclosureGroup>
  );
}
