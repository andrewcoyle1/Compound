import { useEffect } from 'react';

import { type AbTests, testProperties } from '@/data/abTests';
import { setAnalyticsProperties, track } from '@/data/analytics';

/** Asks for the user's test groups as the app opens, and tells analytics of them. Offline, the last ones stand. */
export function useAbTests(abTests: AbTests) {
  useEffect(() => {
    abTests.fetch().then(
      () => {
        track('ABMan_FetchRemote_Success');
        setAnalyticsProperties(testProperties(abTests));
      },
      () => track('ABMan_FetchRemote_Fail'),
    );
  }, [abTests]);
}
