import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

/** Signs out from where nothing else can be reached, saying so when it can't. */
export function useSignOut() {
  const { auth } = useSession();
  return () => {
    auth.signOut().catch((error: unknown) => {
      reportError('Could not sign out', error);
      tellFailure(t('settingsSignOutFailed'), t('paywallLoadFailedMessage'));
    });
  };
}
