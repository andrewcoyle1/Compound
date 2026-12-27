import { ImageManipulator } from 'expo-image-manipulator';
import * as ImagePicker from 'expo-image-picker';

export type PhotoSource = 'camera' | 'library';
export type Photo = { /** On the device. */ uri: string; /** The JPEG itself. */ base64: string };
export type PickedPhoto = ({ status: 'picked' } & Photo) | { status: 'cancelled' } | { status: 'denied' } | { status: 'unavailable' };

/** The longest side sent and how hard it is compressed (`photo_picker.dart`): a camera's own picture can be more than a function accepts. */
const longestSide = 1600;
const quality = 0.8;

/** Takes or chooses a photo. The library needs no permission: the system shows it, and hands over only what is picked. */
export async function pickPhoto(from: PhotoSource): Promise<PickedPhoto> {
  try {
    if (from === 'camera' && !(await ImagePicker.requestCameraPermissionsAsync()).granted) return { status: 'denied' };
    const picked = await (from === 'camera' ? ImagePicker.launchCameraAsync() : ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'] }));
    const [asset] = picked.assets ?? [];
    if (!asset) return { status: 'cancelled' };
    const image = await ImageManipulator.manipulate(asset.uri, { maxWidth: longestSide, maxHeight: longestSide }).renderAsync();
    const { uri, base64 = '' } = await image.saveAsync({ compress: quality, base64: true });
    return { status: 'picked', uri, base64 };
  } catch {
    // A simulator has no camera, and says so by failing.
    return { status: 'unavailable' };
  }
}
