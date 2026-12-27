import { router } from 'expo-router';
import { useEffect, useRef } from 'react';
import { AppState } from 'react-native';

import { useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { useTracker } from '@/features/workout/activeWorkout';

import { type TabName, links, placeOf, places } from './links';
import { habitKinds, habitReminders, isOn } from './reminders';

const tabPaths = { today: '/', training: '/training', nutrition: '/nutrition', progress: '/progress', social: '/social' } as const satisfies Record<TabName, string>;

/** Keeps the device's reminders as the settings ask, and follows links into the app. It draws nothing. */
export function NotificationKeeper() {
  useReminders();
  useLinks();
  return null;
}

/** The come-back reminders count from the last time the app was open, so each return moves them on. */
function useReminders() {
  const { uid } = useUserData();
  const { notifier } = useSession();
  const live = useLive(sources.privateSettings(uid));
  const settings = live.status === 'ready' ? live.value : undefined;
  const latest = useRef(settings);
  latest.current = settings;
  // One at a time, or a withdrawal could come after the next one's reminder.
  const working = useRef<Promise<void>>(Promise.resolve());
  const wanted = live.status === 'ready' ? `${isOn(settings, 'pushComeBackReminders')},${isOn(settings, 'pushMealReminders')}` : undefined;

  useEffect(() => {
    if (wanted === undefined) return;
    const renew = async () => {
      for (const kind of habitKinds) await notifier.withdraw(kind);
      if ((await notifier.permission()) !== 'allowed') return;
      for (const reminder of habitReminders(latest.current, new Date())) await notifier.set(reminder);
    };
    const queue = () => {
      working.current = working.current.then(renew).catch((error: unknown) => reportError('Could not set the reminders', error));
    };
    queue();
    const watching = AppState.addEventListener('change', (state) => state === 'active' && queue());
    return () => watching.remove();
  }, [wanted, notifier]);
}

function useLinks() {
  const { uid } = useUserData();
  const logMeal = useLogMeal();
  const isTraining = useTracker() !== undefined;
  const latest = useRef({ uid, logMeal, isTraining });
  latest.current = { uid, logMeal, isTraining };

  useEffect(() => {
    const follow = () => {
      const link = links.take();
      if (!link) return;
      const { uid, logMeal, isTraining } = latest.current;
      if (link.to === 'workout' && isTraining) return router.navigate('/workout');
      const place = placeOf(link, uid);
      // The workout and the meal logger are over the tabs, and go first.
      if (router.canDismiss()) router.dismissAll();
      router.navigate(tabPaths[place.tab]);
      places.ask(place);
      if (link.to === 'logMeal') logMeal(new Date());
    };
    follow();
    return links.watch(follow);
  }, []);
}
