import { Button, Section, Text } from '@expo/ui/swift-ui';
import { disabled, foregroundStyle, lineLimit, textSelection } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';
import { Alert, Linking } from 'react-native';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { type PaywallTest, paywallTests, testProperties } from '@/data/abTests';
import { setAnalyticsProperties, track } from '@/data/analytics';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { ListRow, ListRowButton, RowValue, type SymbolName } from '@/design/components';
import { PickerRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Ink, Type } from '@/design/tokens';
import { openSubscriptions } from '@/features/account/openSubscriptions';
import { DeleteAccountPage, SaveAccountPage } from '@/features/account/AccountPages';
import { useSession } from '@/features/auth/SessionProvider';
import { CoachPage } from '@/features/coach/CoachPage';
import { openWeightGoal } from '@/features/goal/openWeightGoal';
import { NotificationsPage } from '@/features/notifications/NotificationsPage';
import { objectiveName } from '@/features/progress/goal';
import { placeholder } from '@/format';
import { type MessageKey, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import type { Route } from '@/routes';
import { requestReview } from '@/features/review/askForReview';
import { IntegrationsPage } from '@/features/strava/IntegrationsPage';
import { useShareInvite } from '@/features/social/useInvite';
import { tellFailure } from '@/tellFailure';

import { AboutPage, LegalPage, LicencesPage, MethodsPage } from './InformationPages';
import { ExpenditurePage, FoodLogPage, FoodLogTogglesPage, MeasurementsPage, StrategyPage } from './NutritionPages';
import { SettingsPage } from './SettingsPage';
import { AnalyticsPage, SiriPage, UnitsPage } from './GeneralPages';
import { ExerciseTimerPage, RestTimerPage, SmartProgressionPage, TimerDurationPage, WorkoutPage } from './WorkoutPages';
import type { SettingsPageId } from './pages';

const supportEmail = 'andrewcoyle.1@outlook.com';

/** Settings, or one of the screens under it. */
export function SettingsScreen({ page }: { page?: SettingsPageId }) {
  switch (page) {
    case undefined:
      return <Settings />;
    case 'saveAccount':
      return <SaveAccountPage />;
    case 'deleteAccount':
      return <DeleteAccountPage />;
    case 'notifications':
      return <NotificationsPage />;
    case 'integrations':
      return <IntegrationsPage />;
    case 'coach':
      return <CoachPage />;
    case 'units':
      return <UnitsPage />;
    case 'analytics':
      return <AnalyticsPage />;
    case 'about':
      return <AboutPage />;
    case 'licences':
      return <LicencesPage />;
    case 'siri':
      return <SiriPage />;
    case 'legal':
      return <LegalPage />;
    case 'methods':
      return <MethodsPage />;
    case 'foodLog':
      return <FoodLogPage />;
    case 'timelineTiles':
    case 'loggerTiles':
    case 'loggerBanner':
      return <FoodLogTogglesPage page={page} />;
    case 'measurements':
      return <MeasurementsPage />;
    case 'expenditure':
      return <ExpenditurePage />;
    case 'strategy':
      return <StrategyPage />;
    case 'workout':
      return <WorkoutPage />;
    case 'restTimer':
      return <RestTimerPage />;
    case 'timerDuration':
      return <TimerDurationPage />;
    case 'exerciseTimer':
      return <ExerciseTimerPage />;
    case 'smartProgression':
      return <SmartProgressionPage />;
  }
}

const page = (id: SettingsPageId): Route => ({ screen: 'settings', page: id });

/** A row, and the screen it opens; one without has an action in `Settings`. */
type Row = { title: MessageKey; symbol: SymbolName; opens?: Route };

const sections: readonly { header: MessageKey; rows: readonly Row[] }[] = [
  {
    header: 'settingsGeneralHeader',
    rows: [
      { title: 'settingsSubscription', symbol: Symbol.subscription },
      { title: 'settingsNotificationSettings', symbol: Symbol.notifications, opens: page('notifications') },
      { title: 'settingsIntegrations', symbol: Symbol.integrations, opens: page('integrations') },
      { title: 'settingsCoachHeader', symbol: Symbol.coach, opens: page('coach') },
      { title: 'settingsUnits', symbol: Symbol.units, opens: page('units') },
      { title: 'settingsAnalytics', symbol: Symbol.analytics, opens: page('analytics') },
      { title: 'settingsSiri', symbol: Symbol.siri, opens: page('siri') },
    ],
  },
  {
    header: 'settingsNutritionHeader',
    rows: [
      { title: 'weightGoalTitle', symbol: Symbol.goal },
      { title: 'settingsFoodLog', symbol: Symbol.food, opens: page('foodLog') },
      { title: 'settingsExpenditure', symbol: Symbol.expenditure, opens: page('expenditure') },
      { title: 'settingsStrategy', symbol: Symbol.strategy, opens: page('strategy') },
      { title: 'settingsNutritionPlan', symbol: Symbol.meal },
    ],
  },
  {
    header: 'settingsTrainingHeader',
    rows: [
      { title: 'gymProfilesTitle', symbol: Symbol.gym, opens: { screen: 'gymProfiles' } },
      { title: 'settingsWorkoutSettings', symbol: Symbol.workout, opens: page('workout') },
    ],
  },
];

function Settings() {
  const shareInvite = useShareInvite();
  const { push, present } = useNavigation();
  const { uid, profile } = useUserData();
  const goal = valueOf(useLive(sources.goal(uid, profile.submittedCurrentGoalId)));
  const { premium } = useSession();
  const actions: Partial<Record<MessageKey, () => void>> = {
    weightGoalTitle: () => openWeightGoal(present, goal),
    // A subscriber is shown their subscription, not sold one.
    settingsSubscription: () => (premium.isPremium ? openSubscriptions() : present({ sheet: 'paywall' })),
    settingsNutritionPlan: () => present({ sheet: 'dietPlan' }),
  };
  const details: Partial<Record<MessageKey, string>> = {
    weightGoalTitle: t(goal ? objectiveName[goal.objective] : 'profileNotSet'),
    settingsSubscription: t(premium.isPremium ? 'settingsSubscriptionActive' : 'settingsSubscriptionInactive'),
  };
  return (
    <SettingsPage title={t('settingsTitle')}>
      {sections.map(({ header, rows }) => (
        <Section key={header} title={t(header)}>
          {rows.map(({ title, symbol, opens }) => (
            <ListRowButton
              key={title}
              title={t(title)}
              systemImage={symbol}
              detail={details[title]}
              onPress={actions[title] ?? (() => opens && push(opens))}
            />
          ))}
        </Section>
      ))}
      <Section title={t('settingsCommunityHeader')}>
        <ListRowButton title={t('inviteCardTitle')} systemImage={Symbol.invite} onPress={() => void shareInvite()} />
        <ListRowButton title={t('settingsSupport')} systemImage={Symbol.help} onPress={writeToSupport} />
        <ListRowButton title={t('settingsRate')} systemImage={Symbol.rate} onPress={() => void requestReview()} />
      </Section>
      <Section title={t('settingsOtherHeader')}>
        <ListRowButton title={t('settingsLegal')} systemImage={Symbol.legal} onPress={() => push(page('legal'))} />
        <ListRowButton title={t('settingsMethodsAndSources')} systemImage={Symbol.knowledgeBase} onPress={() => push(page('methods'))} />
        <ListRowButton title={t('settingsAbout')} systemImage={Symbol.info} onPress={() => push(page('about'))} />
      </Section>
      <Security />
      <Tests />
    </SettingsPage>
  );
}

/** Starts an email, or gives the address on a phone with no mail app. */
const writeToSupport = () =>
  Linking.openURL(`mailto:${supportEmail}`).catch(() => Alert.alert(t('settingsSupport'), t('settingsSupportMessage', { email: supportEmail })));

const paywallNames: Record<PaywallTest, string> = { custom: 'Compound', storeKit: 'App Store', revenueCat: 'RevenueCat' };

/** Development only: which of the tested paywalls this device shows. Nothing where the server decides, or with no store to sell from. */
function Tests() {
  const { abTests, purchases } = useSession();
  const [paywall, setPaywall] = useState(abTests.paywall);
  const { choosePaywall } = abTests;
  if (!choosePaywall || !purchases.hasStore) return null;
  const choose = (test: PaywallTest) => {
    choosePaywall(test);
    setPaywall(test);
    setAnalyticsProperties(testProperties(abTests));
  };
  return (
    <Section title={t('devSettingsTitle')}>
      <PickerRow title={t('devSettingsPaywallTest')} options={paywallTests.map((test) => ({ value: test, label: paywallNames[test] }))} selected={paywall} onChange={choose} />
    </Section>
  );
}

function Security() {
  const { session, auth } = useSession();
  const { push } = useNavigation();
  const { profile } = useUserData();
  const [isSigningOut, setIsSigningOut] = useState(false);
  if (session.status !== 'ready') return null;
  const { isAnonymous, providers, email } = session.user;
  const provider = providers[0];
  const method = isAnonymous
    ? t('settingsSignInNotSaved')
    : provider
      ? t(provider === 'apple' ? 'settingsSignInApple' : 'settingsSignInGoogle')
      : placeholder;

  const signOut = () => {
    track('Settings_SignOut_Start');
    setIsSigningOut(true);
    auth.signOut().catch((error: unknown) => {
      reportError('Could not sign out', error);
      setIsSigningOut(false);
      tellFailure(t('settingsSignOutFailed'));
    });
  };
  return (
    <Section title={t('settingsSecurityHeader')}>
      <ListRow title={t('settingsSignInMethod')} accessory={<RowValue>{method}</RowValue>} />
      <ListRow
        title={t('profileEmail')}
        accessory={
          <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary), lineLimit(1), textSelection(true)]}>
            {profile.email ?? email ?? t('settingsEmailNotProvided')}
          </Text>
        }
      />
      {/* Signing out of an unsaved account would lose it for good, so it is offered saving instead. */}
      {isAnonymous ? (
        <Button label={t('settingsSaveAccount')} onPress={() => push(page('saveAccount'))} />
      ) : (
        <Button label={t('signOutButton')} onPress={signOut} modifiers={[disabled(isSigningOut)]} />
      )}
      <Button label={t('settingsDeleteAccount')} role="destructive" onPress={() => push(page('deleteAccount'))} />
    </Section>
  );
}
