import { Button, HStack, ProgressView, Section, Spacer } from '@expo/ui/swift-ui';
import { buttonStyle, disabled } from '@expo/ui/swift-ui/modifiers';
import Constants from 'expo-constants';
import * as Haptics from 'expo-haptics';
import { useEffect, useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { athleteName } from '@/data/strava';
import { ListRow, ListRowButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Type } from '@/design/tokens';
import { SettingsPage } from '@/features/settings/SettingsPage';
import { t } from '@/l10n';

import { tellStravaFailure, useNotOnStrava, useStrava } from './useStrava';

/** A test upload is a real activity on the user's Strava, so the app that ships has none. */
const canTestUpload = Constants.expoConfig?.ios?.bundleIdentifier?.endsWith('.dev') === true;

type Busy = 'connecting' | 'disconnecting' | 'testing';

/** Strava's connection, the workouts to send it and what is on its way. Apple Health has no row: it is asked about where it is first used. */
export function IntegrationsPage() {
  const { account, isAvailable, athlete, pending } = useStrava();
  const missing = useNotOnStrava();
  const [busy, setBusy] = useState<Busy>();
  useEffect(() => void account.refresh(), [account]);

  const run = async (what: Busy, event: string, title: Parameters<typeof tellStravaFailure>[0], work: () => Promise<void>) => {
    if (busy) return;
    setBusy(what);
    try {
      await work();
      track(`IntegrationsView_${event}_Success`);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    } catch (error) {
      tellStravaFailure(title, error);
    } finally {
      setBusy(undefined);
    }
  };
  const sendMissing = () => {
    track('IntegrationsView_StravaBackfill', { count: missing.length });
    void account.enqueue(missing.map(({ id }) => id));
  };
  const connect = () =>
    run('connecting', 'StravaConnect', 'stravaConnectFailed', async () => {
      await account.connect();
      if (missing.length === 0) return;
      Alert.alert(t('stravaBackfillTitle', { count: missing.length }), t('stravaBackfillMessage'), [
        { text: t('stravaNotNow'), style: 'cancel' },
        { text: t('stravaUploadPastWorkouts'), isPreferred: true, onPress: sendMissing },
      ]);
    });
  const disconnect = async () => {
    if (await confirmed(t('stravaDisconnectTitle'), t('stravaDisconnectMessage'), t('stravaDisconnectConfirm'))) await run('disconnecting', 'StravaDisconnect', 'stravaDisconnectFailed', account.disconnect);
  };
  const testUpload = () =>
    run('testing', 'StravaTestUpload', 'stravaUploadFailed', async () => {
      await account.uploadTest();
      Alert.alert(t('stravaTestUploadSent'));
    });

  const name = athlete && athleteName(athlete);
  const status = !isAvailable ? t('stravaUnavailable') : !athlete ? t('stravaNotConnected') : name ? t('stravaConnectedAs', { name }) : t('stravaConnected');
  // Borderless, so that only the button answers a tap and not the whole row.
  const connectButton = <Button label={t('stravaConnect')} onPress={() => void connect()} modifiers={[Type.rowDetail, buttonStyle('borderless')]} />;
  return (
    <SettingsPage title={t('integrationsTitle')}>
      <Section title={t('integrationsAvailable')}>
        <ListRow
          title={t('stravaTitle')}
          subtitle={status}
          systemImage={Symbol.cardio}
          tint={Colors.metric.workouts}
          accessory={busy === 'connecting' ? <ProgressView /> : isAvailable && !athlete ? connectButton : undefined}
        />
        {athlete && missing.length > 0 ? (
          <ListRowButton title={t('stravaUploadPastWorkouts')} subtitle={t('stravaNotOnStrava', { count: missing.length })} systemImage={Symbol.history} onPress={sendMissing} />
        ) : null}
        {athlete && pending.length > 0 ? <ListRow title={t('stravaWaiting', { count: pending.length })} systemImage={Symbol.duration} /> : null}
        {athlete && canTestUpload ? (
          <HStack>
            <Button label={t('stravaTestUpload')} onPress={() => void testUpload()} modifiers={[disabled(busy !== undefined)]} />
            <Spacer />
            {busy === 'testing' ? <ProgressView /> : null}
          </HStack>
        ) : null}
        {athlete ? <Button label={t('stravaDisconnect')} role="destructive" onPress={() => void disconnect()} modifiers={[disabled(busy !== undefined)]} /> : null}
      </Section>
    </SettingsPage>
  );
}
