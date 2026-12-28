import { Button, Section, Text } from '@expo/ui/swift-ui';
import { useCallback, useEffect, useState } from 'react';
import { AppState, Linking } from 'react-native';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import type { Permission } from '@/data/notifier';
import { paths, sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { IconLine, type SymbolName } from '@/design/components';
import { PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { useSession } from '@/features/auth/SessionProvider';
import { SettingsPage } from '@/features/settings/SettingsPage';
import { hourName } from '@/format';
import { type MessageKey, t } from '@/l10n';
import { privateUserSettings } from '@/models/user';
import { tellFailure } from '@/tellFailure';

import { type PushSwitch, defaultReminderHour, isOn } from './reminders';

const { keys } = privateUserSettings;
type Row = readonly [PushSwitch, MessageKey, SymbolName];

const social: readonly Row[] = [
  ['socialPushLikes', 'notificationSettingsLikes', Symbol.favorite],
  ['socialPushComments', 'notificationSettingsComments', Symbol.comments],
  ['socialPushMentions', 'notificationSettingsMentions', Symbol.mention],
  ['socialPushFollows', 'notificationSettingsFollows', Symbol.friends],
  ['socialPushNudges', 'notificationSettingsNudges', Symbol.nudge],
  ['socialPushShares', 'notificationSettingsShares', Symbol.share],
  ['socialPushChallenges', 'notificationSettingsChallenges', Symbol.challenge],
];
const others: readonly Row[] = [
  ['socialPushWeeklyDigest', 'notificationSettingsWeeklyDigest', Symbol.weeklyReview],
  ['pushComeBackReminders', 'notificationSettingsWorkoutReminders', Symbol.workout],
  ['pushMealReminders', 'notificationSettingsMealReminders', Symbol.meal],
];
const hours = Array.from({ length: 24 }, (_, hour) => ({ value: hour, label: hourName(hour) }));

/** Which pushes and reminders arrive. The switches wait for the system to allow notifications, which is asked for above them. */
export function NotificationsPage() {
  const { uid, store } = useUserData();
  const settings = valueOf(useLive(sources.privateSettings(uid)));
  const { permission, ask } = usePermission();
  const isDisabled = permission !== 'allowed';

  const save = (stored: Record<string, unknown>) => {
    store.merge(paths.privateSettings(uid), stored).catch((error: unknown) => {
      reportError('Could not save a notification setting', error);
      tellFailure(t('notificationSettingsSaveFailed'));
    });
  };
  const toggle = ([key, title, symbol]: Row) => (
    <ToggleRow key={key} title={t(title)} systemImage={symbol} isOn={isOn(settings, key)} isDisabled={isDisabled} onChange={(isOn) => {
        track('NotificationsView_Toggle', { setting: keys[key], enabled: isOn });
        save({ [keys[key]]: isOn });
      }} />
  );
  return (
    <SettingsPage title={t('settingsNotificationSettings')}>
      {permission === 'unasked' ? (
        <Section>
          <IconLine title={t('notificationSettingsAskFirst')} systemImage={Symbol.info} />
          <Button label={t('notificationSettingsTurnOn')} onPress={() => void ask()} />
        </Section>
      ) : null}
      {permission === 'denied' ? (
        <Section>
          <IconLine title={t('notificationSettingsDenied')} systemImage={Symbol.warning} />
          <Button label={t('notificationSettingsOpenSettings')} onPress={() => void Linking.openSettings()} />
        </Section>
      ) : null}
      <Section title={t('notificationSettingsSocialHeader')} footer={<Text>{t('notificationSettingsSocialFooter')}</Text>}>
        {social.map(toggle)}
      </Section>
      <Section title={t('notificationSettingsRemindersHeader')} footer={<Text>{t('notificationSettingsRemindersFooter')}</Text>}>
        {toggle(['socialPushStreakReminder', 'notificationSettingsStreakReminder', Symbol.streak])}
        {isOn(settings, 'socialPushStreakReminder') && !isDisabled ? (
          <PickerRow
            title={t('notificationSettingsRemindAt')}
            systemImage={Symbol.duration}
            options={hours}
            selected={settings?.reminderHour ?? defaultReminderHour}
            onChange={(hour) => save({ [keys.reminderHour]: hour })}
          />
        ) : null}
        {others.map(toggle)}
      </Section>
    </SettingsPage>
  );
}

/** Read again on each return to the app: a refusal is undone in the system's settings. */
function usePermission() {
  const { notifier } = useSession();
  const [permission, setPermission] = useState<Permission>();
  const read = useCallback(() => {
    notifier.permission().then(setPermission, (error: unknown) => {
      reportError('Could not check the notification permission', error);
      tellFailure(t('notificationSettingsCheckFailed'));
    });
  }, [notifier]);
  useEffect(() => {
    read();
    const watching = AppState.addEventListener('change', (state) => state === 'active' && read());
    return () => watching.remove();
  }, [read]);
  const ask = () =>
    notifier.ask().then((answer) => {
      track('NotificationSettingsView_RequestPermission_Success', { granted: answer === 'allowed' });
      setPermission(answer);
    }, (error: unknown) => {
      reportError('Could not ask to notify', error);
      tellFailure(t('notificationSettingsEnableFailed'));
    });
  return { permission, ask };
}
