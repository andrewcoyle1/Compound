import { ImageManipulator } from 'expo-image-manipulator';
import * as ImagePicker from 'expo-image-picker';
import { Alert, Linking } from 'react-native';

import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

export type PhotoSource = 'camera' | 'library';
export type Photo = { /** On the device. */ uri: string; /** The JPEG itself. */ base64: string };
export type PickedPhoto = ({ status: 'picked' } & Photo) | { status: 'cancelled' } | { status: 'denied' } | { status: 'unavailable' } | { status: 'unreadable' };

/** The longest side kept and how hard it is compressed (`photo_picker.dart`). A square is cropped by the user, in the system's own cropper. */
const uses = {
  /** A camera's own picture can be more than a function accepts. */
  read: { longestSide: 1600, quality: 0.8, isSquare: false },
  progress: { longestSide: 1600, quality: 0.8, isSquare: false },
  square: { longestSide: 1280, quality: 0.7, isSquare: true },
  wide: { longestSide: 1280, quality: 0.7, isSquare: false },
};
export type PhotoUse = keyof typeof uses;

/** Takes or chooses a photo. The library needs no permission: the system shows it, and hands over only what is picked. */
export async function pickPhoto(from: PhotoSource, use: PhotoUse = 'read'): Promise<PickedPhoto> {
  const { longestSide, quality, isSquare } = uses[use];
  try {
    if (from === 'camera' && !(await ImagePicker.requestCameraPermissionsAsync()).granted) return { status: 'denied' };
    const picked = await (from === 'camera'
      ? ImagePicker.launchCameraAsync({ allowsEditing: isSquare })
      : ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], allowsEditing: isSquare }));
    const [asset] = picked.assets ?? [];
    if (!asset) return { status: 'cancelled' };
    // Saving it again also leaves out where it was taken.
    const image = await ImageManipulator.manipulate(asset.uri, { maxWidth: longestSide, maxHeight: longestSide }).renderAsync();
    const { uri, base64 = '' } = await image.saveAsync({ compress: quality, base64: true });
    return { status: 'picked', uri, base64 };
  } catch {
    // A simulator has no camera, and says so by failing.
    return { status: from === 'camera' ? 'unavailable' : 'unreadable' };
  }
}

/** A photo to keep, by where it is on the device. Says why when there is none, unless the user backed out. */
export async function photoToKeep(from: PhotoSource, use: PhotoUse): Promise<string | undefined> {
  const picked = await pickPhoto(from, use);
  switch (picked.status) {
    case 'picked':
      return picked.uri;
    case 'denied':
      Alert.alert(t('aiScanCameraOffTitle'), undefined, [
        { text: t('trackerCancel'), style: 'cancel' },
        { text: t('labelOpenSettings'), onPress: () => void Linking.openSettings() },
      ]);
      return undefined;
    case 'unavailable':
      tellFailure(t('aiScanCameraUnavailableTitle'));
      return undefined;
    case 'unreadable':
      tellFailure(t('onboardingPhotoLoadFailed'));
      return undefined;
    case 'cancelled':
      return undefined;
  }
}
