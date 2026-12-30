import { Button, HStack, List, ProgressView, Section, Text, Toolbar, VStack } from '@expo/ui/swift-ui';
import { disabled, listRowBackground, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { reportError } from '@/data/store';
import { ListRow, ListRowButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Spacing, Type } from '@/design/tokens';
import type { SignInMethod } from '@/features/auth/auth';
import { useSession } from '@/features/auth/SessionProvider';
import { SignInButtons } from '@/features/auth/SignInButtons';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { accountSaved } from './account';
import { openSubscriptions } from './openSubscriptions';

/** Gives an account made without signing in Apple or Google to come back with. */
export function SaveAccountPage() {
  const { session, auth, store } = useSession();
  const { pop } = useNavigation();
  const [isSigningIn, setIsSigningIn] = useState(false);

  const signIn = async (method: SignInMethod) => {
    if (isSigningIn || session.status === 'signedOut') return;
    const before = session.user;
    setIsSigningIn(true);
    try {
      const isIn = await auth.signIn(method, () => confirmed(t('saveAccountExistsTitle'), t('saveAccountExistsMessage'), t('saveAccountExistsButton')));
      if (!isIn) return;
      const change = accountSaved(before, auth.currentUser());
      // The account is saved all the same: only the profile is behind.
      if (change) await applyChanges(store, [change]).catch((error: unknown) => reportError('Could not note the sign-in', error));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('Auth_SaveAccount_Success', { method });
      pop();
    } catch (error) {
      reportError(`Could not save the account with ${method}`, error);
      tellFailure(t('signInFailure'));
    } finally {
      setIsSigningIn(false);
    }
  };

  return (
    <Toolbar modifiers={[navigationTitle(t('settingsSaveAccount')), navigationBarTitleDisplayMode('inline')]}>
      <List>
        <Section>
          <Text modifiers={[Type.rowTitle]}>{t('saveAccountMessage')}</Text>
        </Section>
        <Section>
          <VStack spacing={Spacing.s} modifiers={[listRowBackground(Colors.clear)]}>
            {isSigningIn ? <ProgressView /> : null}
            <SignInButtons isDisabled={isSigningIn} onSignIn={(method) => void signIn(method)} />
          </VStack>
        </Section>
      </List>
    </Toolbar>
  );
}

const deleted = [
  ['deleteAccountItemProfile', Symbol.profile],
  ['deleteAccountItemWorkouts', Symbol.workout],
  ['deleteAccountItemMeals', Symbol.meal],
  ['deleteAccountItemBody', Symbol.measurement],
  ['deleteAccountItemSocial', Symbol.friends],
] as const;

/** What deleting the account takes with it, the subscription it doesn't cancel, and the button. */
export function DeleteAccountPage() {
  const { session, deleteAccount } = useSession();
  const [isDeleting, setIsDeleting] = useState(false);
  if (session.status === 'signedOut') return null;
  const { isAnonymous } = session.user;

  const remove = async () => {
    // Signing in again is the confirmation, which an anonymous account can't be asked for.
    if (isAnonymous && !(await confirmed(`${t('settingsDeleteAccount')}?`, t('deleteAccountWhatIsDeletedFooter'), t('settingsDeleteAccount')))) return;
    setIsDeleting(true);
    try {
      if (!(await deleteAccount())) return track('Settings_DeleteAccount_Cancelled');
      track('Settings_DeleteAccount_Success');
      Alert.alert(t('deleteAccountDeleted'), t('deleteAccountDeletedMessage'));
    } catch (error) {
      reportError('Could not delete the account', error);
      tellFailure(t('deleteAccountFailedTitle'), t('deleteAccountFailedMessage'));
    } finally {
      setIsDeleting(false);
    }
  };

  return (
    <Toolbar modifiers={[navigationTitle(t('settingsDeleteAccount')), navigationBarTitleDisplayMode('inline')]}>
      <List>
        <Section title={t('deleteAccountWhatIsDeleted')} footer={<Text>{t('deleteAccountWhatIsDeletedFooter')}</Text>}>
          {deleted.map(([title, symbol]) => (
            <ListRow key={title} title={t(title)} systemImage={symbol} />
          ))}
        </Section>
        <Section title={t('deleteAccountSubscriptionHeader')} footer={<Text>{t('deleteAccountSubscriptionMessage')}</Text>}>
          <ListRowButton
            title={t('deleteAccountManageSubscription')}
            onPress={openSubscriptions}
          />
        </Section>
        <Section footer={isAnonymous ? undefined : <Text>{t('deleteAccountSignInAgain')}</Text>}>
          <HStack spacing={Spacing.s}>
            <Button label={t('settingsDeleteAccount')} role="destructive" onPress={() => void remove()} modifiers={[disabled(isDeleting)]} />
            {isDeleting ? <ProgressView /> : null}
          </HStack>
        </Section>
      </List>
    </Toolbar>
  );
}
