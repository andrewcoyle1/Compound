import * as Haptics from 'expo-haptics';
import { Alert } from 'react-native';

/** Says that something the user did didn't work, with the haptic for it. */
export function tellFailure(title: string, message?: string) {
  void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
  Alert.alert(title, message);
}
