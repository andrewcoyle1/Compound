/** The user's pictures on the server (`image_repository`). */
export interface Images {
  /** Stores the JPEG at `uri`, on the device, and answers the address it is read from. It needs the server, and fails without a connection. */
  upload(uri: string, path: string): Promise<string>;
  remove(path: string): Promise<void>;
}

/** For the sample build: a picture stays where it was picked. */
export const memoryImages = (): Images => ({ upload: (uri) => Promise.resolve(uri), remove: () => Promise.resolve() });

/** A picture that didn't reach the server, so what it belongs to wasn't saved. */
export class UploadFailed extends Error {}
