import { useEffect } from 'react';

import { type Companion, Refusal } from '@/data/companion';
import { reportError } from '@/data/store';
import type { Session } from '@/features/auth/session';
import { t } from '@/l10n';

/** With nobody signed in, the widgets show nothing of the last account, the icon offers nothing, and Siri says to sign in. */
export function useSignedOutCompanion({ status }: Session, companion: Companion) {
  useEffect(() => {
    if (status !== 'signedOut') return;
    companion.writeWidgets(undefined).catch((error: unknown) => reportError('Could not clear the widgets', error));
    companion.offerQuickActions([]).catch((error: unknown) => reportError('Could not clear the quick actions', error));
    const refuse = async () => {
      throw new Refusal(t('intentNotSignedIn'));
    };
    return companion.answer({ workouts: refuse, startWorkout: refuse, logWeight: refuse, workoutsThisWeek: refuse, todaysWorkout: refuse, browseRecipes: refuse, quickAction: refuse });
  }, [status, companion]);
}
