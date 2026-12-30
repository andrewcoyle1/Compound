import { Section, Text } from '@expo/ui/swift-ui';

import { ListRowButton } from '@/design/components';
import { ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { useSession } from '@/features/auth/SessionProvider';
import { SettingsPage } from '@/features/settings/SettingsPage';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { useCoach } from './useCoach';

/** The coach's settings: whether it is on, and its chats. */
export function CoachPage() {
  const { push, present } = useNavigation();
  const { premium } = useSession();
  const { isOn, setIsOn } = useCoach();
  return (
    <SettingsPage title={t('settingsCoachHeader')}>
      <Section footer={<Text>{t('settingsCoachFooter')}</Text>}>
        {premium.isPremium ? (
          <ToggleRow title={t('settingsCoachToggle')} systemImage={Symbol.coach} isOn={isOn} onChange={setIsOn} />
        ) : (
          <ListRowButton title={t('settingsCoachToggle')} systemImage={Symbol.coach} detail={t('settingsCoachPremium')} onPress={() => present({ sheet: 'paywall' })} />
        )}
        {/* Here whether it is on or not: deleting the chats and withdrawing permission are behind it. */}
        <ListRowButton title={t('coachChats')} systemImage={Symbol.history} onPress={() => push({ screen: 'coachChats', about: { kind: 'today' } })} />
      </Section>
    </SettingsPage>
  );
}
