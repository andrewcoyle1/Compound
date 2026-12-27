import { Section, Text } from '@expo/ui/swift-ui';
import { textSelection } from '@expo/ui/swift-ui/modifiers';
import Constants from 'expo-constants';
import { useState } from 'react';

import { ListRow, ListRowButton } from '@/design/components';
import { Type } from '@/design/tokens';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { MethodInfo } from '@/science/MethodInfoButton';
import { type MethodId, methods } from '@/science/methods';

import { packages } from './licences';
import { SettingsPage } from './SettingsPage';

export function AboutPage() {
  const { push } = useNavigation();
  const { version, ios } = Constants.expoConfig ?? {};
  return (
    <SettingsPage title={t('aboutTitle')}>
      <Section footer={<Text>{version ? t('aboutBodyVersion', { version, build: ios?.buildNumber ?? '1' }) : t('aboutBody')}</Text>}>
        <ListRowButton title={t('aboutViewLicences')} onPress={() => push({ screen: 'settings', page: 'licences' })} />
      </Section>
    </SettingsPage>
  );
}

/** The packages the app is built on. */
export function LicencesPage() {
  const { push } = useNavigation();
  return (
    <SettingsPage title={t('licencesTitle')}>
      <Section footer={<Text>{t('licencesIntro')}</Text>}>
        {packages.map(({ id, name, license }) => (
          <ListRowButton key={id} title={name} detail={license} onPress={() => push({ screen: 'licence', id })} />
        ))}
      </Section>
    </SettingsPage>
  );
}

export function LicencePage({ id }: { id: string }) {
  const found = packages.find((one) => one.id === id);
  return (
    <SettingsPage title={found?.name ?? ''}>
      <Section>
        <Text modifiers={[Type.label, textSelection(true)]}>{found?.text ?? ''}</Text>
      </Section>
    </SettingsPage>
  );
}

export const LegalPage = () => (
  <SettingsPage title={t('settingsLegal')}>
    <Section title={t('legalAgreementsHeader')} footer={<Text>{t('legalNotPublished')}</Text>}>
      {(['legalTermsOfService', 'legalPrivacyPolicy', 'legalHealthDisclaimer', 'legalConsumerHealthPrivacy'] as const).map((title) => (
        <ListRow key={title} title={t(title)} />
      ))}
    </Section>
  </SettingsPage>
);

const methodIds = Object.keys(methods) as MethodId[];

/** How every calculated figure is worked out, in one place. */
export function MethodsPage() {
  const [method, setMethod] = useState<MethodId>();
  return (
    <SettingsPage title={t('settingsMethodsAndSources')}>
      <Section footer={<Text>{t('methodsAndSourcesFooter')}</Text>}>
        {methodIds.map((id) => (
          <ListRowButton key={id} title={t(methods[id].title)} onPress={() => setMethod(id)} />
        ))}
        <MethodInfo method={method} onClose={() => setMethod(undefined)} />
      </Section>
    </SettingsPage>
  );
}
