import { requireNativeModule } from 'expo';

/** Plays the sound at the end of a rest. It doesn't stop the user's music. */
export const playChime = (): Promise<void> => requireNativeModule<{ playChime: () => Promise<void> }>('CompoundViews').playChime();
