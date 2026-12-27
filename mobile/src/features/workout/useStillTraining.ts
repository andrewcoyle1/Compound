import { useEffect, useRef } from 'react';
import { Alert, AppState } from 'react-native';

import * as format from '@/format';
import { t } from '@/l10n';

import { type Tracker, stillTraining } from './model';

const checkEvery = 60 * 1000;

/** With nothing logged for an hour, asks whether the workout goes on, or ended with its last set. */
export function useStillTraining(tracker: Tracker | undefined, { onKeepGoing, onFinish }: { onKeepGoing: () => void; onFinish: (lastSetAt: Date) => void }) {
  const latest = useRef({ tracker, onKeepGoing, onFinish });
  latest.current = { tracker, onKeepGoing, onFinish };
  const isAsking = useRef(false);

  useEffect(() => {
    const check = () => {
      const current = latest.current.tracker;
      const lastSetAt = current && stillTraining(current, Date.now());
      if (!lastSetAt || isAsking.current || AppState.currentState !== 'active') return;
      isAsking.current = true;
      const answer = (then: () => void) => () => {
        isAsking.current = false;
        then();
      };
      Alert.alert(t('notifIdleTitle'), t('notifIdleBody'), [
        { text: t('trackerKeepGoing'), style: 'cancel', onPress: answer(() => latest.current.onKeepGoing()) },
        { text: t('trackerFinishAt', { time: format.time(lastSetAt) }), onPress: answer(() => latest.current.onFinish(lastSetAt)) },
      ]);
    };
    check();
    const timer = setInterval(check, checkEvery);
    const watching = AppState.addEventListener('change', (state) => state === 'active' && check());
    return () => {
      clearInterval(timer);
      watching.remove();
    };
  }, []);
}
