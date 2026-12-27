import { type Messaging, deleteToken, getToken, onTokenRefresh } from '@react-native-firebase/messaging';

import type { PushAddress } from './notifier';

/** Firebase Cloud Messaging's token for this device, which is what `functions/` sends to. */
export const firebasePushAddress = (messaging: Messaging): PushAddress => ({
  watch(onToken, onError) {
    const stop = onTokenRefresh(messaging, onToken);
    // Fails until Apple has given the device a token of its own; the refresh then brings it.
    getToken(messaging).then((token) => token && onToken(token), onError);
    return stop;
  },
  retire: () => deleteToken(messaging),
});
