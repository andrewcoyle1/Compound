import { Linking } from 'react-native';

import { reportError } from '@/data/store';

/** The App Store's own page for changing or canceling a subscription. */
export const openSubscriptions = () =>
  void Linking.openURL('https://apps.apple.com/account/subscriptions').catch((error: unknown) => reportError('Could not open the subscriptions', error));
