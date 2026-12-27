import { useState } from 'react';

import { UploadFailed } from '@/data/images';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';

/** Uploads a picture chosen for something about to be saved. */
export function useUpload() {
  const { images } = useSession();
  const [isUploading, setIsUploading] = useState(false);
  return {
    isUploading,
    /** Its address, or nothing when none was chosen. */
    async upload(uri: string | undefined, path: string): Promise<string | undefined> {
      if (!uri) return undefined;
      setIsUploading(true);
      try {
        return await images.upload(uri, path);
      } catch (cause) {
        throw new UploadFailed(`Could not upload ${path}`, { cause });
      } finally {
        setIsUploading(false);
      }
    },
  };
}

/** What to tell the user about a save that failed: a picture needs a connection, and nothing else does. */
export const failureAdvice = (error: unknown, otherwise: string) => (error instanceof UploadFailed ? t('progressPhotosFailedMessage') : otherwise);
