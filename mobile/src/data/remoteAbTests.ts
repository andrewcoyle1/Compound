import { type RemoteConfig, fetchAndActivate, getString } from '@react-native-firebase/remote-config';

import { type AbTests, paywallKey, paywallTestOf } from './abTests';

/** Production's, assigned by Remote Config. Until it has answered once the groups are the defaults. */
export function remoteAbTests(config: RemoteConfig): AbTests {
  // Asked for at each launch, as the older apps do.
  config.settings = { minimumFetchIntervalMillis: 0, fetchTimeoutMillis: 60_000 };
  return {
    paywall: () => paywallTestOf(getString(config, paywallKey)),
    fetch: async () => void (await fetchAndActivate(config)),
  };
}
