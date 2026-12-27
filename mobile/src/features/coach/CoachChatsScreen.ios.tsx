import { Button, ContentUnavailableView, List, Section, SwipeActions, Text } from '@expo/ui/swift-ui';
import { disabled, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { confirmed } from '@/confirm';
import { type CoachContext, coachContextKinds } from '@/data/coach';
import { LoadFailure } from '@/data/LoadFailure';
import { useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { startOfDay } from '@/day';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { fullDate } from '@/format';
import { t } from '@/l10n';
import type { CoachChat } from '@/models/social';
import { useNavigation } from '@/navigation';

import { chatsByDay } from './conversation';
import { useCoach } from './useCoach';

/** The saved chats by day, and the permission behind them. */
export function CoachChatsScreen({ about }: { about: CoachContext }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const { hasConsented, deleteChat } = useCoach();
  const live = useLive(sources.coachChats(uid));
  const title = [navigationTitle(t('coachChatsTitle')), navigationBarTitleDisplayMode('inline')];
  if (live.status !== 'ready') return <List modifiers={title}>{live.status === 'failed' ? <LoadFailure title={t('coachChatsLoadFailed')} /> : <LoadingView />}</List>;

  /** One from before there was a chat a day is about what it was opened from. */
  const contextOf = ({ day, contextKind }: CoachChat): CoachContext => ({ kind: (day === undefined && coachContextKinds.find((kind) => kind === contextKind)) || about.kind });
  return (
    <List modifiers={title}>
      {live.value.length === 0 ? (
        <Section>
          <ContentUnavailableView title={t('coachChatsEmptyTitle')} systemImage={Symbol.coach} description={t('coachChatsEmptyMessage')} />
        </Section>
      ) : null}
      {chatsByDay(live.value).map(({ day, chats }) => (
        <Section key={day} title={fullDate(startOfDay(day))}>
          {chats.map((chat) => (
            <SwipeActions key={chat.id}>
              <ListRowButton title={chat.title} systemImage={Symbol.coach} onPress={() => push({ screen: 'coachChat', about: contextOf(chat), chatId: chat.id })} />
              <SwipeActions.Actions edge="trailing">
                <Button label={t('coachDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => deleteChat(chat.id)} />
              </SwipeActions.Actions>
            </SwipeActions>
          ))}
        </Section>
      ))}
      {hasConsented ? <DataSharing /> : null}
    </List>
  );
}

function DataSharing() {
  const { withdrawConsent } = useCoach();
  const [isWithdrawing, setIsWithdrawing] = useState(false);
  const withdraw = async () => {
    if (!(await confirmed(t('coachWithdrawTitle'), t('coachWithdrawMessage'), t('coachWithdrawConfirm')))) return;
    setIsWithdrawing(true);
    if (await withdrawConsent()) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    setIsWithdrawing(false);
  };
  return (
    <Section title={t('coachDataSharingHeader')} footer={<Text>{t('coachDataSharingFooter')}</Text>}>
      <Button label={t('coachWithdraw')} role="destructive" onPress={() => void withdraw()} modifiers={[disabled(isWithdrawing)]} />
    </Section>
  );
}
