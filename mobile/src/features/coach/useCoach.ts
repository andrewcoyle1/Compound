import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { paths, sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { t } from '@/l10n';
import { privateUserSettings } from '@/models/user';
import { tellFailure } from '@/tellFailure';

const { keys } = privateUserSettings;

/** Whether the coach is on and may read the user's data. */
export function useCoach() {
  const { uid, store } = useUserData();
  const live = useLive(sources.privateSettings(uid));
  const settings = valueOf(live);
  const save = (stored: Record<string, unknown>) => store.merge(paths.privateSettings(uid), stored);

  return {
    /** On until it is switched off. */
    isOn: settings?.coachEnabled ?? true,
    /** Undefined until it is known. Unread, it counts as not given: asking again does no harm. */
    hasConsented: live.status === 'loading' ? undefined : (settings?.coachConsent ?? false),
    setIsOn: (isOn: boolean) => {
      track('SettingsView_Coach_Toggle', { enabled: isOn });
      save({ [keys.coachEnabled]: isOn }).catch((error: unknown) => {
        reportError('Could not switch the coach', error);
        tellFailure(t('workoutSettingsSaveFailed'));
      });
    },
    /** False when it couldn't be saved. */
    async giveConsent(): Promise<boolean> {
      try {
        await save({ [keys.coachConsent]: true, [keys.coachConsentAt]: new Date() });
        track('CoachView_Consent_Success');
        return true;
      } catch (error) {
        reportError('Could not save consent to the coach', error);
        tellFailure(t('coachConsentFailed'), t('metricTryAgain'));
        return false;
      }
    },
    /** Consent goes first, so nothing more is read whatever becomes of the chats. */
    async withdrawConsent(): Promise<boolean> {
      try {
        await save({ [keys.coachConsent]: false });
        const chats = await store.readAll({ collection: paths.coachChats(uid) });
        await Promise.all(chats.map(({ path }) => store.delete(path)));
        track('CoachChatsView_Withdraw_Success');
        return true;
      } catch (error) {
        reportError('Could not withdraw consent to the coach', error);
        tellFailure(t('coachWithdrawFailed'), t('metricTryAgain'));
        return false;
      }
    },
    deleteChat: (chatId: string) => {
      track('CoachChatsView_DeleteChat_Start');
      store.delete(`${paths.coachChats(uid)}/${chatId}`).catch((error: unknown) => {
        reportError('Could not delete a chat', error);
        tellFailure(t('coachDeleteFailed'), t('metricTryAgain'));
      });
    },
  };
}
