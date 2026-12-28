import * as Haptics from 'expo-haptics';
import { useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import type { ProgressPhoto } from '@/models/user';
import { photoToKeep } from '@/photos';
import { tellFailure } from '@/tellFailure';

import { type Pose, addPhoto, deletePhoto, poseNames, poses, weightAt } from './progressPhotos';

/** The user's photos, and what can be done to them. */
export function useProgressPhotos() {
  const { uid, store } = useUserData();
  const { images } = useSession();
  const live = useLive(sources.progressPhotos(uid));
  const measurements = valueOf(useLive(sources.measurements(uid)));
  const [isUploading, setIsUploading] = useState(false);

  const add = async (uri: string, pose: Pose) => {
    setIsUploading(true);
    try {
      const now = new Date();
      await addPhoto(store, images, { uri, pose, uid, now, id: newId(), weightKg: weightAt(measurements ?? [], now) });
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('ProgressPhotosView_Add_Success', { pose });
    } catch (error) {
      reportError('Could not add a progress photo', error);
      tellFailure(t('progressPhotosAddFailed'), t('progressPhotosFailedMessage'));
    } finally {
      setIsUploading(false);
    }
  };

  return {
    live,
    isUploading,
    /** The pose is known before the shutter, so nothing is asked after it. */
    async take(pose: Pose) {
      const uri = await photoToKeep('camera', 'progress');
      if (uri) await add(uri, pose);
    },
    async choose() {
      const uri = await photoToKeep('library', 'progress');
      const pose = uri && (await askPose());
      if (pose) await add(uri, pose);
    },
    /** Asks first. */
    async remove(photo: ProgressPhoto) {
      if (!(await confirmed(t('progressPhotosDeleteQuestion'), undefined, t('progressPhotosDelete')))) return;
      try {
        await deletePhoto(store, images, photo);
        track('ProgressPhotosView_Delete_Success');
      } catch (error) {
        reportError('Could not delete a progress photo', error);
        tellFailure(t('progressPhotosDeleteFailed'), t('editorTryAgain'));
      }
    },
  };
}

const askPose = () =>
  new Promise<Pose | undefined>((resolve) =>
    Alert.alert(t('progressPhotosPoseQuestion'), undefined, [
      ...poses.map((pose) => ({ text: t(poseNames[pose]), onPress: () => resolve(pose) })),
      { text: t('progressPhotosCancel'), style: 'cancel', onPress: () => resolve(undefined) },
    ]),
  );
