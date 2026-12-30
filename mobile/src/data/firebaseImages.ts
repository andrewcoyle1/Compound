import { type FirebaseStorage, deleteObject, getDownloadURL, putFile, ref, setMaxUploadRetryTime } from '@react-native-firebase/storage';

import { isOffline } from './connection';
import type { Images } from './images';

/** How long a failing upload keeps trying, in milliseconds. Storage's own ten minutes would hold its spinner that long. */
const patience = 15_000;

/** `Images` on Firebase Storage. */
export const firebaseImages = (storage: FirebaseStorage): Images => ({
  async upload(uri, path) {
    if (await isOffline()) throw new Error('There is no connection to upload a picture over');
    await setMaxUploadRetryTime(storage, patience);
    const reference = ref(storage, path);
    await putFile(reference, uri, { contentType: 'image/jpeg' });
    return getDownloadURL(reference);
  },
  remove: (path) => deleteObject(ref(storage, path)),
});
