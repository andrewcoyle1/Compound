import { Button, Section, Text } from '@expo/ui/swift-ui';

import { useUserData } from '@/data/LiveProvider';
import { PickerRow, ToggleRow } from '@/design/rows';
import { profilePath } from '@/features/auth/session';
import { isHidden, sections } from '@/features/progress/sections';
import { t } from '@/l10n';
import { user } from '@/models/user';

import { DocumentPage, SettingsPage } from './SettingsPage';
import { analytics } from './documents';
import { type Units, canHide, showingAll, unitsOf, withSection } from './rules';
import { saveFailed } from './useSettings';

export function UnitsPage() {
  const { uid, profile, store } = useUserData();
  const units = unitsOf(profile);
  const change = (field: keyof Units, unit: string) => {
    store.merge(profilePath(uid), { [user.keys[field]]: unit }).catch(saveFailed);
  };
  return (
    <SettingsPage title={t('settingsUnits')}>
      <Section title={t('profileWeightUnits')}>
        <PickerRow
          style="inline"
          title={t('profileWeightUnits')}
          options={[{ value: 'kilograms', label: t('unitKilograms') }, { value: 'pounds', label: t('unitPounds') }]}
          selected={units.submittedWeightUnitPreference}
          onChange={(unit) => change('submittedWeightUnitPreference', unit)}
        />
      </Section>
      <Section title={t('profileHeightUnits')} footer={<Text>{t('unitsHeightFooter')}</Text>}>
        <PickerRow
          style="inline"
          title={t('profileHeightUnits')}
          options={[{ value: 'centimeters', label: t('unitCentimeters') }, { value: 'inches', label: t('unitInches') }]}
          selected={units.submittedLengthUnitPreference}
          onChange={(unit) => change('submittedLengthUnitPreference', unit)}
        />
      </Section>
      <Section title={t('profileDistanceUnits')}>
        <PickerRow
          style="inline"
          title={t('profileDistanceUnits')}
          options={[{ value: 'kilometers', label: t('unitKilometers') }, { value: 'miles', label: t('unitMiles') }]}
          selected={units.submittedDistanceUnitPreference}
          onChange={(unit) => change('submittedDistanceUnitPreference', unit)}
        />
      </Section>
    </SettingsPage>
  );
}

/** Which sections the Progress tab shows. */
export const AnalyticsPage = () => (
  <DocumentPage title={t('customiseAnalyticsTitle')} document={analytics}>
    {(settings, change) => (
      <>
        <Section title={t('customiseAnalyticsSectionsHeader')} footer={<Text>{t('customiseAnalyticsFooter')}</Text>}>
          {sections.map(({ id, title, symbol }) => (
            <ToggleRow
              key={id}
              title={t(title)}
              systemImage={symbol}
              isOn={!isHidden(id, settings)}
              isDisabled={!canHide(id, settings)}
              onChange={(isShown) => change({ hiddenSectionIds: withSection(id, isShown, settings) })}
            />
          ))}
        </Section>
        {sections.some(({ id }) => isHidden(id, settings)) ? (
          <Section>
            <Button label={t('customiseAnalyticsShowAll')} onPress={() => change({ hiddenSectionIds: showingAll(settings) })} />
          </Section>
        ) : null}
      </>
    )}
  </DocumentPage>
);
