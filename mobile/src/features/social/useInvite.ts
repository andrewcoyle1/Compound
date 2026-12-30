import { getRandomBytes } from 'expo-crypto';
import { useRef } from 'react';
import { Share } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { reportError } from '@/data/store';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

import { inviteLink, myInvite, newInviteCode } from './invite';

/** Shares the user's own invite, which is also the link to their profile. */
export function useShareInvite() {
  const { uid, store } = useUserData();
  const isBusy = useRef(false);
  return async () => {
    if (isBusy.current) return;
    track('SocialView_InviteFriend_Press');
    isBusy.current = true;
    try {
      const code = await myInvite(store, uid, { now: new Date(), newCode: () => newInviteCode(getRandomBytes) });
      await Share.share({ message: t('inviteShareMessage', { link: inviteLink(code) }) });
    } catch (error) {
      reportError('Could not share an invite', error);
      tellFailure(t('inviteCreateFailed'), t('socialTryAgain'));
    } finally {
      isBusy.current = false;
    }
  };
}
