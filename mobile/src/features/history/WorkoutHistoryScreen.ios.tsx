import { Button, ContentUnavailableView, HStack, List, Section, Spacer, Text, Toolbar } from '@expo/ui/swift-ui';
import {
  accessibilityHint, buttonStyle, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, onAppear, scrollIndicators,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { firstWeekday } from '@/day';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink } from '@/design/tokens';
import { formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { finishedWorkouts } from './describe';
import { WorkoutSummary } from './WorkoutSummary';

/** Drawn at a time: each workout is a lot of views, and years of them would take seconds. */
const pageSize = 15;

/** Every finished workout, newest first. */
export function WorkoutHistoryScreen() {
  return (
    <Toolbar modifiers={[navigationTitle(t('workoutHistoryTitle')), navigationBarTitleDisplayMode('inline')]}>
      <History />
    </Toolbar>
  );
}

function History() {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const live = useLive(sources.sessions(uid));
  const sessions = valueOf(live);
  const finished = useMemo(() => finishedWorkouts(sessions ?? []), [sessions]);
  const [shown, setShown] = useState(pageSize);

  if (live.status === 'failed') return <LoadFailure title={t('workoutHistoryLoadFailure')} />;
  if (!sessions) return <LoadingView />;
  if (finished.length === 0) {
    return <ContentUnavailableView title={t('workoutHistoryEmptyTitle')} systemImage={Symbol.history} description={t('workoutHistoryEmptyMessage')} />;
  }
  const header = (
    <HStack>
      <Text>{t('workoutHistoryCompletedHeader')}</Text>
      <Spacer />
      <Text modifiers={[foregroundStyle(Ink.secondary)]}>{formatNumber(finished.length)}</Text>
    </HStack>
  );
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {finished.slice(0, shown).map((session, index) => (
        <Section key={session.id} header={index === 0 ? header : undefined}>
          <Button
            onPress={() => push({ screen: 'workoutDetail', sessionId: session.id })}
            modifiers={[
              buttonStyle('plain'),
              accessibilityHint(t('workoutOpensHint')),
              ...(index === shown - 1 ? [onAppear(() => setShown((count) => count + pageSize))] : []),
            ]}>
            <WorkoutSummary session={session} history={finished} firstWeekday={firstWeekday()} />
          </Button>
        </Section>
      ))}
    </List>
  );
}
