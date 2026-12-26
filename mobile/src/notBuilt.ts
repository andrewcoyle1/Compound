import { Alert } from 'react-native';

import { t } from '@/l10n';

/** For a button whose screen is still to be ported, so it never looks broken. */
export const notBuilt = () => Alert.alert(t('notBuiltTitle'), t('sampleNotBuilt'));
