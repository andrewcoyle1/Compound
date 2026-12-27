import { ContentUnavailableView, List, Section, Text } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { CallToActionButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { FootButton } from '@/design/views';
import { PersonCheckRow } from '@/features/social/People';
import { mutuals } from '@/features/social/circle';
import { useFollowing, useSocialSaveOnce } from '@/features/social/usePeople';
import { t } from '@/l10n';
import { SheetPage } from '@/navigation';

import { type SharedPlan, sending } from './sharing';

/** Whom to send a workout or a mesocycle to. */
export function SendToFriends({ plan, onDone }: { plan: SharedPlan; onDone: () => void }) {
  const { profile } = useUserData();
  const save = useSocialSaveOnce();
  const { following, isLoading } = useFollowing();
  const friends = mutuals(profile, following);
  const [chosen, setChosen] = useState<readonly string[]>([]);
  const press = (id: string) => setChosen((current) => (current.includes(id) ? current.filter((one) => one !== id) : [...current, id]));
  const send = async () => {
    if (!(await save(sending(plan, chosen, { me: profile, now: new Date(), newId }), t('shareToFollowerFailed'), 'ShareToFollowerView_Send'))) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    onDone();
  };
  const title = [navigationTitle(t('shareToFollowerTitle', { name: plan.payload.name })), navigationBarTitleDisplayMode('inline')];
  if (isLoading) return <LoadingView />;
  if (friends.length === 0) {
    return <ContentUnavailableView title={t('shareToFollowerNoOneTitle')} systemImage={Symbol.friends} description={t('shareToFollowerNoOneMessage')} modifiers={title} />;
  }
  return (
    <FootButton button={<CallToActionButton label={t('shareToFollowerSend')} isDisabled={chosen.length === 0} onPress={() => void send()} />}>
      <List modifiers={title}>
        <Section footer={<Text>{t('createChallengeMembersFooter')}</Text>}>
          {friends.map((person) => (
            <PersonCheckRow key={person.userId} person={person} isSelected={chosen.includes(person.userId)} onPress={() => press(person.userId)} />
          ))}
        </Section>
      </List>
    </FootButton>
  );
}

export const SendToFriendsSheet = ({ plan, onClose }: { plan: SharedPlan; onClose: () => void }) => (
  <SheetPage title={t('shareToFollowerTitle', { name: plan.payload.name })} onClose={onClose}>
    <SendToFriends plan={plan} onDone={onClose} />
  </SheetPage>
);
