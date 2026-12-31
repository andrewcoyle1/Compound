import { useRef, useState } from 'react';
import { Alert, Linking } from 'react-native';

import { deviceStore } from '@/data/deviceStore';
import { newId } from '@/data/newId';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { type PhotoSource, pickPhoto } from '@/photos';
import { isScreenshot } from '@/sample/scenario';
import { sampleMeal } from '@/sample/photos';
import { tellFailure } from '@/tellFailure';

import { estimatedItem, longestDescription } from './foodEstimates';
import { foodKey } from './portions';
import { useEstimates } from './useEstimates';
import type { Tray } from './useTray';

/** Kept once the user has been told where a meal's photo goes. */
const toldKey = 'meal_photo_disclosed';

/** What an AI makes of a meal, in a photo or in words, put straight on the plate for the user to correct. */
export function useTrayEstimates({ bring, forget }: Pick<Tray, 'bring' | 'forget'>) {
  const { callables } = useSession();
  const [photo, setPhoto] = useState<string>();
  const ofPhoto = useEstimates();
  const ofWords = useEstimates();
  /** What the photo's foods are on the plate by, to take them off again for another photo. */
  const seen = useRef<string[]>([]);

  const estimate = async ({ ask }: typeof ofPhoto, question: () => Promise<unknown>) => {
    const items = (await ask(question))?.map((one) => estimatedItem(one, newId)) ?? [];
    bring(items);
    return items;
  };

  const take = async (from: PhotoSource) => {
    // A simulator has no camera to show the rest with.
    const picked = isScreenshot() ? ({ status: 'picked', uri: sampleMeal, base64: '' } as const) : await pickPhoto(from);
    switch (picked.status) {
      case 'cancelled':
        // The last photo stays, with what was found in it.
        return;
      case 'unreadable':
        return tellFailure(t('onboardingPhotoLoadFailed'));
      case 'denied':
        return Alert.alert(t('aiScanCameraOffTitle'), t('aiScanCameraOffMessage'), [
          { text: t('labelChooseFromLibrary'), onPress: () => void take('library') },
          { text: t('aiScanOpenSettings'), onPress: () => void Linking.openSettings() },
          { text: t('trackerCancel'), style: 'cancel' },
        ]);
      case 'unavailable':
        return Alert.alert(t('aiScanCameraUnavailableTitle'), t('aiScanCameraUnavailableMessage'), [
          { text: t('labelChooseFromLibrary'), onPress: () => void take('library') },
          { text: t('trackerCancel'), style: 'cancel' },
        ]);
      case 'picked': {
        forget(seen.current);
        seen.current = [];
        setPhoto(picked.uri);
        const items = await estimate(ofPhoto, () => callables.analyzeMealPhoto(picked.base64));
        seen.current = items.map(foodKey);
      }
    }
  };

  /** Straight to the camera, but for the first time, when it says where the photo goes. */
  const photograph = () => {
    if (isScreenshot() || deviceStore.get(toldKey)) return void take('camera');
    const go = (from: PhotoSource) => () => {
      deviceStore.set(toldKey, 'true');
      void take(from);
    };
    Alert.alert(t('nutritionPhotographMeal'), t('aiScanDisclosure'), [
      { text: t('aiScanTakePhoto'), onPress: go('camera') },
      { text: t('labelChooseFromLibrary'), onPress: go('library') },
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };

  return {
    photo,
    photoState: ofPhoto.state,
    photograph,
    take,
    wordsState: ofWords.state,
    /** Answers whether there was any food in it. */
    async describe(words: string) {
      const items = await estimate(ofWords, () => callables.describeMeal([...words.trim()].slice(0, longestDescription).join('')));
      if (items.length === 0) return false;
      ofWords.startOver();
      return true;
    },
    forgetWords: ofWords.startOver,
  };
}
export type TrayEstimates = ReturnType<typeof useTrayEstimates>;
