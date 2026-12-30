import { Section, Text } from '@expo/ui/swift-ui';

import { ListRowButton } from '@/design/components';
import { QuestionScreen } from '@/design/question';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { FeatureRows } from './FeatureRows';
import { useSignOut } from './useSignOut';

/** "Why Subscribe?", where someone who isn't a subscriber is held, with every way out of the account. */
export function SubscribeScreen() {
  const { push, present } = useNavigation();
  const signOut = useSignOut();
  return (
    <QuestionScreen
      index={0}
      title={t('subscribeTitle')}
      subtitle={t('subscribeSubtitle')}
      action={{ onPress: () => push({ screen: 'paywall', isOnboarding: true }) }}
      other={{ label: t('signOutButton'), onPress: signOut }}>
      <Section>
        <FeatureRows />
      </Section>
      <Section footer={<Text>{t('subscribeAccountFooter')}</Text>}>
        <ListRowButton title={t('paywallAccount')} systemImage={Symbol.profile} onPress={() => present({ sheet: 'editProfile' })} />
        <ListRowButton title={t('settingsDeleteAccount')} systemImage={Symbol.delete} onPress={() => push({ screen: 'settings', page: 'deleteAccount' })} />
      </Section>
    </QuestionScreen>
  );
}
