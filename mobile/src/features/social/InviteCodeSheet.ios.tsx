import { List, Section, Text, TextField, useNativeState } from '@expo/ui/swift-ui';
import { accessibilityLabel, autocorrectionDisabled, onSubmit, submitLabel, textInputAutocapitalization } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton } from '@/design/components';
import { FootButton } from '@/design/views';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { user } from '@/models/user';
import { SheetPage, useNavigation } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { acceptedText, inviteCode, refusedText } from './invite';
import { firstName } from './profile';

/** Joins a friend by their invite's code. What was typed stays when it is refused. */
export function InviteCodeSheet({ code, onClose }: { code?: string; onClose: () => void }) {
  const { store } = useUserData();
  const { callables } = useSession();
  const { push } = useNavigation();
  const [typed, setTyped] = useState(code ?? '');
  const text = useNativeState(typed);
  const [isJoining, setIsJoining] = useState(false);
  const canJoin = typed.trim() !== '' && !isJoining;

  const join = async () => {
    if (!canJoin) return;
    const code = inviteCode(typed);
    if (!code) return tellFailure(t('inviteAcceptFailed'), t('inviteInvalidCode'));
    setIsJoining(true);
    try {
      const accepted = await callables.acceptInvite(code);
      track('Invite_Accept_Success');
      // Only for their name: joined is joined.
      const stored = await store.readFromServer(`${paths.publicProfiles}/${accepted.inviterId}`).catch(() => undefined);
      const name = (stored && firstName(user.decode(stored))) ?? t('inviteYourFriend');
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      const open = () => {
        onClose();
        push({ screen: 'person', userId: accepted.inviterId });
      };
      // Over the sheet, which closes with it: an alert can't open over one on its way out.
      Alert.alert(acceptedText(accepted, name), undefined, [{ text: t('settingsOk'), onPress: open }]);
    } catch (error) {
      reportError('Could not accept an invite', error);
      track('Invite_Accept_Fail');
      setIsJoining(false);
      tellFailure(t('inviteAcceptFailed'), refusedText(error));
    }
  };
  return (
    <SheetPage title={t('inviteEnterCode')} onClose={onClose}>
      <FootButton button={<CallToActionButton label={t('inviteJoin')} isDisabled={!canJoin} onPress={() => void join()} />}>
        <List>
          <Section footer={<Text>{t('inviteCodeFooter')}</Text>}>
            <TextField
              placeholder={t('inviteCode')}
              text={text}
              autoFocus={!code}
              onTextChange={setTyped}
              modifiers={[textInputAutocapitalization('characters'), autocorrectionDisabled(), submitLabel('join'), onSubmit(() => void join()), accessibilityLabel(t('inviteCode'))]}
            />
          </Section>
        </List>
      </FootButton>
    </SheetPage>
  );
}
