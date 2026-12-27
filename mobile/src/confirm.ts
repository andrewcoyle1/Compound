import { Alert } from 'react-native';

import { t } from '@/l10n';

/** Asks before something that can't be undone, and answers whether to go on. `action` names it. */
export const confirmed = (title: string, message: string | undefined, action: string) =>
  new Promise<boolean>((resolve) =>
    Alert.alert(title, message, [
      { text: t('trackerCancel'), style: 'cancel', onPress: () => resolve(false) },
      { text: action, style: 'destructive', onPress: () => resolve(true) },
    ]),
  );
