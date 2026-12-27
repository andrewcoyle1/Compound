import { Button, ContentUnavailableView, List, Menu, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { buttonStyle, foregroundStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { t } from '@/l10n';
import type { Macrocycle } from '@/models/training';
import { useNavigation } from '@/navigation';

import { MacrocycleEditorSheet, type OpenedMacrocycle } from './MacrocycleEditorSheet';
import { runningMacrocycle } from './schedule';

/** The runs of mesocycles the user has put together: the one followed, then the rest. */
export function MacrocyclesScreen({ isCreating = false, opens: opensAtFirst }: { isCreating?: boolean; /** The macrocycle to open at once, by its id. */ opens?: string }) {
  const { uid } = useUserData();
  const macrocycles = valueOf(useLive(sources.macrocycles(uid)));
  const [opened, setOpened] = useState<OpenedMacrocycle | undefined>(isCreating ? {} : undefined);
  const { present } = useNavigation();
  const [opens, setOpens] = useState(opensAtFirst);
  useEffect(() => {
    const macrocycle = macrocycles?.find(({ id }) => id === opens);
    if (!macrocycle) return;
    setOpens(undefined);
    setOpened({ macrocycle });
  }, [macrocycles, opens]);
  const importOne = () => present({ sheet: 'importProgram', onSaved: setOpens });
  return (
    <MacrocycleEditorSheet opened={opened} onClose={() => setOpened(undefined)}>
      <Toolbar modifiers={[navigationTitle(t('programMacrocyclesTitle')), navigationBarTitleDisplayMode('inline')]}>
        <Macrocycles onOpen={setOpened} onImport={importOne} />
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Menu label={t('programAddMacrocycle')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
              <Button label={t('programNewMacrocycle')} systemImage={Symbol.macrocycle} onPress={() => setOpened({})} />
              <Button label={t('programImportProgramEllipsis')} systemImage={Symbol.importFile} onPress={importOne} />
            </Menu>
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </MacrocycleEditorSheet>
  );
}

function Macrocycles({ onOpen, onImport }: { onOpen: (opened: OpenedMacrocycle) => void; onImport: () => void }) {
  const { uid } = useUserData();
  const live = useLive(sources.macrocycles(uid));
  if (live.status === 'failed') return <LoadFailure title={t('trainingAnalyticsLoadFailure')} />;
  if (live.status === 'loading') return <LoadingView />;
  const macrocycles = live.value ?? [];
  const current = runningMacrocycle(macrocycles);
  const others = macrocycles.filter((one) => one !== current).sort((a, b) => b.dateModified.getTime() - a.dateModified.getTime());
  if (macrocycles.length === 0) {
    return (
      <ContentUnavailableView
        title={t('programNoMacrocycles')}
        systemImage={Symbol.macrocycle}
        description={t('programNoMacrocyclesMessage')}
        actions={
          <>
            <Button onPress={() => onOpen({})} modifiers={[buttonStyle('borderedProminent')]}>
              <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('programNewMacrocycle')}</Text>
            </Button>
            <Button label={t('programImportProgramEllipsis')} onPress={onImport} />
          </>
        }
      />
    );
  }
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {current ? (
        <Section title={t('programFollowing')}>
          <Row macrocycle={current} onPress={() => onOpen({ macrocycle: current })} />
        </Section>
      ) : null}
      {others.length > 0 ? (
        <Section title={t('programSaved')}>
          {others.map((macrocycle) => (
            <Row key={macrocycle.id} macrocycle={macrocycle} onPress={() => onOpen({ macrocycle })} />
          ))}
        </Section>
      ) : null}
    </List>
  );
}

const Row = ({ macrocycle, onPress }: { macrocycle: Macrocycle; onPress: () => void }) => (
  <ListRowButton title={macrocycle.name} subtitle={standing(macrocycle)} systemImage={Symbol.macrocycle} onPress={onPress} />
);

/** "3 mesocycles · Mesocycle 2 of 3" */
function standing({ status, mesocycleIds, mesocycleIndex }: Macrocycle): string {
  const count = mesocycleIds.length;
  const progress = {
    active: () => t('programMesocycleOf', { number: mesocycleIndex + 1, count }),
    completed: () => t('programComplete'),
    notStarted: () => t('programNotStarted'),
    ended: () => t('programEnded'),
  }[status];
  return `${t('programMesocycleCount', { count })} · ${progress()}`;
}
