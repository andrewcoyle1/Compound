/** Progress photos (`progress_photos_cubit.dart`). */
import type { Images } from '@/data/images';
import { paths } from '@/data/sources';
import { type DocumentStore, reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { type WeightUnit, date as dateOf, weight } from '@/format';
import { t } from '@/l10n';
import { type BodyMeasurement, type ProgressPhoto, progressPhoto } from '@/models/user';

export type Pose = ProgressPhoto['pose'];
export const poses = ['front', 'side', 'back'] as const satisfies readonly Pose[];
export const poseNames = { front: 'progressPhotoPoseFront', side: 'progressPhotoPoseSide', back: 'progressPhotoPoseBack' } as const;

export type PhotoDay = { day: string; photos: ProgressPhoto[] };

/** Photos, newest first, under the day each was taken. */
export function photoDays(photos: readonly ProgressPhoto[]): PhotoDay[] {
  const days: PhotoDay[] = [];
  for (const photo of photos) {
    const day = dayKeyOf(photo.date);
    const last = days.at(-1);
    if (last?.day === day) last.photos.push(photo);
    else days.push({ day, photos: [photo] });
  }
  return days;
}

/** What is picked once `id` is tapped. Two at most, so a third takes the place of the first. */
export const picking = (picked: readonly string[], id: string): string[] => (picked.includes(id) ? picked.filter((one) => one !== id) : [...picked, id].slice(-2));

/** The two picked photos, older first. */
export function comparison(photos: readonly ProgressPhoto[], picked: readonly string[]): [before: ProgressPhoto, after: ProgressPhoto] | undefined {
  const [after, before] = photos.filter(({ id }) => picked.includes(id));
  return after && before ? [before, after] : undefined;
}

/** When a photo was taken, and what the user weighed. */
export const caption = ({ date, weightKg }: ProgressPhoto, unit: WeightUnit) =>
  weightKg === undefined ? dateOf(date) : t('progressPhotoCaption', { date: dateOf(date), weight: weight(weightKg, unit) });

/** The weight last logged by `now`, of measurements oldest first. */
export const weightAt = (measurements: readonly BodyMeasurement[], now: Date) => measurements.findLast(({ date, weightKg }) => weightKg !== undefined && date <= now)?.weightKg;

type Taken = { uri: string; id: string; uid: string; now: Date; pose: Pose; weightKg?: number };

/** Uploads a photo, then saves it. The picture goes again when the photo couldn't be saved, as nothing would show it. */
export async function addPhoto(store: DocumentStore, images: Images, { uri, id, uid, now, pose, weightKg }: Taken): Promise<void> {
  // The rules allow no other name (`firestore.rules`).
  const storagePath = `${paths.progressPhotos(uid)}/${id}.jpg`;
  const imageUrl = await images.upload(uri, storagePath);
  try {
    await store.merge(`${paths.progressPhotos(uid)}/${id}`, progressPhoto.encode({ id, authorId: uid, date: now, pose, storagePath, imageUrl, weightKg }));
  } catch (error) {
    await images.remove(storagePath).catch((failure: unknown) => reportError('Could not remove the picture of an unsaved photo', failure));
    throw error;
  }
}

/** Deletes a photo from the device at once. Its picture on the server goes after it, and may not without a connection. */
export async function deletePhoto(store: DocumentStore, images: Images, { id, authorId, storagePath }: ProgressPhoto): Promise<void> {
  await store.delete(`${paths.progressPhotos(authorId)}/${id}`);
  void images.remove(storagePath).catch((error: unknown) => reportError('Could not remove the picture of a deleted photo', error));
}
