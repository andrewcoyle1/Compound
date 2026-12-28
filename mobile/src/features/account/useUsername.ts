import * as Haptics from 'expo-haptics';
import { useEffect, useState } from 'react';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { reportError } from '@/data/store';
import { t } from '@/l10n';

import { serverPatience, within } from './account';
import { type UsernameProblem, claimUsername, isUsernameFree, storedUsername, usernameProblem } from './username';

/** `failed` is a check with no answer, so nothing is known either way. */
export type UsernameStatus = UsernameProblem | 'idle' | 'current' | 'checking' | 'available' | 'taken' | 'failed';

/** How long typing pauses before the server is asked, in milliseconds. */
const pause = 300;

/** The username being typed, whether it can be had, and saving it. */
export function useUsername(onSaved: () => void) {
  const { uid, profile, store } = useUserData();
  const [opened] = useState(profile.username ?? '');
  const [username, setUsername] = useState(opened);
  /** What the server said, and of which username. */
  const [answer, setAnswer] = useState<{ of: string; status: 'available' | 'taken' | 'failed' }>();
  const [isSaving, setIsSaving] = useState(false);

  const known = username === '' ? 'idle' : username === profile.username ? 'current' : usernameProblem(username);
  const status: UsernameStatus = known ?? (answer?.of === username ? answer.status : 'checking');

  useEffect(() => {
    if (status !== 'checking') return;
    let isCurrent = true;
    const timer = setTimeout(() => {
      within(serverPatience, isUsernameFree(store, uid, username)).then(
        (isFree) => isCurrent && setAnswer({ of: username, status: isFree ? 'available' : 'taken' }),
        (error: unknown) => {
          if (!isCurrent) return;
          reportError('Could not check a username', error);
          setAnswer({ of: username, status: 'failed' });
        },
      );
    }, pause);
    return () => {
      isCurrent = false;
      clearTimeout(timer);
    };
  }, [status, username, store, uid]);

  const save = async () => {
    if (isSaving) return;
    setIsSaving(true);
    try {
      if (await within(serverPatience, claimUsername(store, uid, username))) {
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
        track('EditUsernameView_Save_Success');
        onSaved();
      } else {
        setAnswer({ of: username, status: 'taken' });
      }
    } catch (error) {
      reportError('Could not save the username', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      Alert.alert(t('usernameSaveFailedTitle'), t('usernameSaveFailedMessage'));
    } finally {
      setIsSaving(false);
    }
  };

  return { opened, status, isSaving, type: (typed: string) => setUsername(storedUsername(typed)), save };
}
