import { List, Section, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { listSectionSpacing, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';

import { LoadFailure } from '@/data/LoadFailure';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { notBuilt } from '@/notBuilt';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { MetricCards } from './MetricCard';
import { CardsHeader } from './ProgressScreen';
import { type SectionId, cardGroups, sectionOf } from './sections';
import { useProgress } from './useProgress';

/** Everything in one of the Progress tab's sections, as cards. */
export function ProgressSectionScreen({ section }: { section: SectionId }) {
  const { title, method } = sectionOf(section);
  return (
    <Toolbar modifiers={[navigationTitle(t(title)), navigationBarTitleDisplayMode('inline')]}>
      <Groups section={section} />
      {method ? (
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <MethodInfoButton method={method} />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function Groups({ section }: { section: SectionId }) {
  const { push } = useNavigation();
  const { hasFailed, progress } = useProgress();
  if (hasFailed) return <LoadFailure title={t('progressLoadFailure')} />;
  if (!progress) return <LoadingView />;
  return (
    <List modifiers={[listSectionSpacing('compact')]}>
      {section === 'muscle_groups' ? (
        <Section>
          <ListRowButton title={t('muscleBalanceTitle')} systemImage={Symbol.muscleGroup} onPress={() => push({ screen: 'muscleBalance' })} />
        </Section>
      ) : null}
      {cardGroups(section, progress).map(({ title, metrics, empty }, index) => (
        <Section key={title ?? index} header={title ? <CardsHeader title={t(title)} /> : undefined}>
          <MetricCards metrics={metrics} progress={progress} empty={empty ? t(empty) : ''} />
        </Section>
      ))}
      {section === 'body_metrics' ? (
        <Section header={<CardsHeader title={t('progressPhotosHeader')} />}>
          <ListRowButton title={t('progressPhotosTitle')} systemImage={Symbol.camera} onPress={notBuilt} />
        </Section>
      ) : null}
    </List>
  );
}
