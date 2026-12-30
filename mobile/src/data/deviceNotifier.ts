import * as Notifications from 'expo-notifications';

import { linkFromData, links } from '@/features/notifications/links';
import { shownInFront } from '@/features/notifications/reminders';
import { t } from '@/l10n';

import type { Notifier, Permission } from './notifier';
import { reportError } from './store';

/** A push's data is beside its text, where one the app set has it inside. */
function dataOf({ request: { content, trigger } }: Notifications.Notification): Record<string, unknown> {
  const payload = trigger && 'payload' in trigger ? (trigger.payload as Record<string, unknown> | null) : undefined;
  return { ...payload, ...(content.data as Record<string, unknown> | null) };
}
const isPush = ({ request: { trigger } }: Notifications.Notification) => trigger !== null && 'type' in trigger && trigger.type === 'push';

const permissionOf = ({ status, canAskAgain, ios }: Notifications.NotificationPermissionsStatus): Permission => {
  if (status === 'granted' || ios?.status === Notifications.IosAuthorizationStatus.PROVISIONAL) return 'allowed';
  return status === 'undetermined' && canAskAgain ? 'unasked' : 'denied';
};

/** The system's notifications, through expo-notifications. What is tapped goes to `links`. `startsAfresh` drops the reminders the older app left set, which would come beside this one's. */
export function deviceNotifier({ startsAfresh = false } = {}): Notifier {
  Notifications.setNotificationHandler({
    async handleNotification(notification) {
      const shown = shownInFront({ kind: notification.request.identifier, type: dataOf(notification)['type'] });
      return { shouldShowBanner: shown === 'banner', shouldShowList: shown !== 'none', shouldPlaySound: shown === 'banner', shouldSetBadge: false };
    },
  });
  const follow = (response: Notifications.NotificationResponse | null) => {
    if (!response) return;
    links.hold(linkFromData(dataOf(response.notification)));
    // Else the next launch would follow it again.
    Notifications.clearLastNotificationResponse();
  };
  // The tap that opened the app came before anyone listened.
  follow(Notifications.getLastNotificationResponse());
  Notifications.addNotificationResponseReceivedListener(follow);

  // In the order asked, or a reminder could be set after it was withdrawn.
  let last: Promise<unknown> = Promise.resolve();
  const inOrder = (work: () => Promise<void>): Promise<void> => {
    const done = last.then(work);
    last = done.catch(() => undefined);
    return done;
  };
  if (startsAfresh) inOrder(() => Notifications.cancelAllScheduledNotificationsAsync()).catch((error: unknown) => reportError('Could not drop the older reminders', error));
  const permission = async () => permissionOf(await Notifications.getPermissionsAsync());

  return {
    permission,
    ask: async () => permissionOf(await Notifications.requestPermissionsAsync({ ios: { allowAlert: true, allowBadge: true, allowSound: true } })),
    set: ({ kind, when, title, body, level, isSilent, data }) =>
      inOrder(async () => {
      if (('at' in when && when.at.getTime() <= Date.now()) || (await permission()) !== 'allowed') return;
      await Notifications.scheduleNotificationAsync({
        identifier: kind,
        content: { title: t(title), body: typeof body === 'string' ? body : t(body.key), sound: !isSilent, interruptionLevel: level ?? 'active', data },
        trigger:
          'at' in when
            ? { type: Notifications.SchedulableTriggerInputTypes.DATE, date: when.at }
            : { type: Notifications.SchedulableTriggerInputTypes.DAILY, hour: when.hour, minute: when.minute },
      });
      }),
    withdraw: (kind) =>
      inOrder(async () => {
        await Notifications.cancelScheduledNotificationAsync(kind);
        await Notifications.dismissNotificationAsync(kind);
      }),
    async clearPushes() {
      const shown = await Notifications.getPresentedNotificationsAsync();
      await Promise.all(shown.filter(isPush).map(({ request }) => Notifications.dismissNotificationAsync(request.identifier)));
    },
  };
}
