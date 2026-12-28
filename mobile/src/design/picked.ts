import * as Haptics from 'expo-haptics';

/** `onPress` with the tick of the system's own pickers, for choices drawn as buttons. */
export const picked = (onPress: () => void) => () => {
  void Haptics.selectionAsync();
  onPress();
};
