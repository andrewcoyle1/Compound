import { requireNativeModule } from 'expo';
import * as Clipboard from 'expo-clipboard';
import * as Haptics from 'expo-haptics';
import { useRef } from 'react';
import { Share } from 'react-native';

import { track } from '@/data/analytics';
import { reportError } from '@/data/store';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

import type { ShareCard } from './shareCard';

const renderShareCard = (card: ShareCard) => requireNativeModule<{ renderShareCard: (card: ShareCard) => Promise<string> }>('CompoundViews').renderShareCard(card);

/** Draws a card and offers it to other apps. */
export const shareCard = async (card: ShareCard) => void (await Share.share({ url: await renderShareCard(card) }));

/** The same from a button, which says so when it fails. */
export function useShareCard(failure: string) {
  const isBusy = useRef(false);
  return async (card: ShareCard) => {
    if (isBusy.current) return;
    isBusy.current = true;
    track('ShareImage_Press', { story: card.isStory });
    try {
      await shareCard(card);
    } catch (error) {
      reportError('Could not share a picture', error);
      tellFailure(failure, t('socialTryAgain'));
    } finally {
      isBusy.current = false;
    }
  };
}

export async function copyLink(link: string) {
  await Clipboard.setStringAsync(link);
  void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
}
