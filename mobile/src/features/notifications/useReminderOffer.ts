import { useEffect } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { deviceStore } from '@/data/deviceStore';
import { useLive, useUserData } from '@/data/LiveProvider';
import { paths, sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { privateUserSettings } from '@/models/user';
import { tellFailure } from '@/tellFailure';

import { type Offer, offerSwitch, shouldOffer } from './reminders';

/** Kept on this device under the older apps' names. */
const shownKey = { meal: 'hasShownReminderOffer_meal_reminders', streak: 'hasShownReminderOffer_streak_reminder' } as const;

/** Offers a reminder that is off until it is chosen, once, while `isHere`. Either answer is kept, so another device doesn't ask again. */
export function useReminderOffer(offer: Offer, { isHere, weeks = 0 }: { isHere: boolean; weeks?: number }) {
  const { uid, store } = useUserData();
  const { notifier } = useSession();
  const live = useLive(sources.privateSettings(uid));
  const isDue = isHere && live.status === 'ready' && shouldOffer(offer, { settings: live.value, wasShown: deviceStore.get(shownKey[offer]) !== undefined, weeks });

  useEffect(() => {
    if (!isDue || deviceStore.get(shownKey[offer])) return;
    deviceStore.set(shownKey[offer], 'true');
    track('ReminderOffer_Shown', { reminder: offer });
    const answer = (isAccepted: boolean) => async () => {
      track('ReminderOffer_Answered', { reminder: offer, accepted: isAccepted });
      try {
        if (isAccepted) await notifier.ask();
        await store.merge(paths.privateSettings(uid), { [privateUserSettings.keys[offerSwitch(offer)]]: isAccepted });
      } catch (error) {
        reportError('Could not save an answer to a reminder', error);
        tellFailure(t('reminderOfferSaveFailed'));
      }
    };
    const [title, message, accept] =
      offer === 'meal'
        ? [t('reminderOfferMealTitle'), t('reminderOfferMealMessage'), t('reminderOfferMealAccept')]
        : [t('reminderOfferStreakTitle'), t('reminderOfferStreakMessage', { weeks }), t('reminderOfferStreakAccept')];
    Alert.alert(title, message, [
      { text: t('reminderOfferNotNow'), style: 'cancel', onPress: () => void answer(false)() },
      { text: accept, isPreferred: true, onPress: () => void answer(true)() },
    ]);
  }, [isDue, offer, weeks, uid, store, notifier]);
}
