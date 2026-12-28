import { Button, Section, Text } from '@expo/ui/swift-ui';
import { Linking } from 'react-native';

import { track } from '@/data/analytics';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { ListRow } from '@/design/components';
import { PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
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
    store.merge(profilePath(uid), { [user.keys[field]]: unit }).then(() => track('UnitsView_Save_Success'), saveFailed);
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

/** What can be asked of Siri, and the way to the Shortcuts app. */
export const SiriPage = () => (
  <SettingsPage title={t('settingsSiri')}>
    <Section title={t('siriAskHeader')}>
      <ListRow title={t('siriStartWorkout')} subtitle={t('siriStartWorkoutPhrase')} systemImage={Symbol.start} />
      <ListRow title={t('siriLogWeight')} subtitle={t('siriLogWeightPhrase')} systemImage={Symbol.scaleWeight} />
      <ListRow title={t('siriWorkoutsThisWeek')} subtitle={t('siriWorkoutsThisWeekPhrase')} systemImage={Symbol.calendar} />
      <ListRow title={t('siriTodaysWorkout')} subtitle={t('siriTodaysWorkoutPhrase')} systemImage={Symbol.workout} />
      <ListRow title={t('siriRecipes')} subtitle={t('siriRecipesPhrase')} systemImage={Symbol.recipe} />
    </Section>
    <Section footer={<Text>{t('siriFooter')}</Text>}>
      <Button
        label={t('siriOpenShortcuts')}
        systemImage={Symbol.openExternally}
        onPress={() => void Linking.openURL('shortcuts://').catch((error: unknown) => reportError('Could not open Shortcuts', error))}
      />
    </Section>
  </SettingsPage>
);
