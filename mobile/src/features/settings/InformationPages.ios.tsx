import { Section, Text } from '@expo/ui/swift-ui';
import Constants from 'expo-constants';
import { useState } from 'react';

import { ListRow, ListRowButton } from '@/design/components';
import { t } from '@/l10n';
import { notBuilt } from '@/notBuilt';
import { MethodInfo } from '@/science/MethodInfoButton';
import { type MethodId, methods } from '@/science/methods';

import { SettingsPage } from './SettingsPage';

export function AboutPage() {
  const { version, ios } = Constants.expoConfig ?? {};
  return (
    <SettingsPage title={t('aboutTitle')}>
      <Section footer={<Text>{version ? t('aboutBodyVersion', { version, build: ios?.buildNumber ?? '1' }) : t('aboutBody')}</Text>}>
        <ListRowButton title={t('aboutViewLicences')} onPress={notBuilt} />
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
