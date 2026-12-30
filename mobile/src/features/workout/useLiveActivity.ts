import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';

import { statusOf, useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { links } from '@/features/notifications/links';
import { t } from '@/l10n';

import { activeWorkout } from './activeWorkout';
import { keptWorkout } from './keptWorkout';
import { activityState } from './liveActivity';
import { type Action, type Surroundings, type Tracker, problemWith } from './model';
import { useFinishWorkout } from './useFinishWorkout';

const failed = (error: unknown) => reportError('Could not show the Live Activity', error);

/**
 * Keeps the Live Activity showing the workout under way, and does what its buttons ask. Answers whether it is
 * showing, and `restIsOver`, to call as a rest runs out: the activity then says so.
 */
export function useLiveActivity(tracker: Tracker | undefined, surroundings: Surroundings, dispatch: (action: Action) => void) {
  const { uid } = useUserData();
  const { companion } = useSession();
  const { finish } = useFinishWorkout(surroundings);
  const [isShowing, setIsShowing] = useState(false);
  const latest = useRef({ surroundings, finish });
  latest.current = { surroundings, finish };
  /** What was last sent, and for which workout. */
  const sent = useRef<{ sessionId: string; state: string } | undefined>(undefined);
  const alerts = useRef(false);

  const isWanted = surroundings.settings.showOnLockScreen ?? true;
  const show = useCallback(
    async (tracker: Tracker) => {
      const { id: sessionId, name: workoutName } = tracker.session;
      const state = activityState(tracker, latest.current.surroundings, new Date());
      const text = JSON.stringify(state);
      const isAlert = alerts.current;
      alerts.current = false;
      if (!isAlert && sent.current?.sessionId === sessionId && sent.current.state === text) return;
      sent.current = { sessionId, state: text };
      setIsShowing(await companion.showActivity({ sessionId, workoutName, state }, isAlert ? { title: t('notifRestOverTitle'), body: state.currentExerciseName ?? '' } : undefined));
    },
    [companion],
  );
  const takeDown = useCallback(() => {
    if (!sent.current) return;
    const { sessionId } = sent.current;
    sent.current = undefined;
    setIsShowing(false);
    // One that was finished stays a while with its summary, which finishing it shows.
    if (!keptWorkout.finished(uid).some(({ session }) => session.id === sessionId)) companion.endActivity().catch(failed);
  }, [companion, uid]);

  useEffect(() => {
    if (tracker && isWanted) show(tracker).catch(failed);
    else takeDown();
  }, [tracker, surroundings, isWanted, show, takeDown]);
  // Signed out, or the account deleted.
  useEffect(() => takeDown, [takeDown]);

  // A tap can be what opened the app. It is answered once what logging and finishing read is here.
  const settings = useLive(sources.workoutSettings(uid));
  const own = useLive(sources.exercises(uid));
  const sessions = useLive(sources.sessions(uid));
  const mesocycles = useLive(sources.mesocycles(uid));
  const macrocycles = useLive(sources.macrocycles(uid));
  const privateSettings = useLive(sources.privateSettings(uid));
  const isRead = statusOf(settings, own, sessions, mesocycles, macrocycles, privateSettings) !== 'loading';
  useEffect(() => {
    if (!isRead) return;
    /** Does it and waits for the activity to show it, which is what gives the button back. */
    const doing = (make: (given: Record<string, unknown>, tracker: Tracker) => Action | undefined) => async (given: Record<string, unknown>) => {
      const current = activeWorkout.read(uid);
      const action = current && make(given, current);
      if (!action) return;
      dispatch(action);
      const next = activeWorkout.read(uid);
      if (next) await show(next);
    };
    const isResting = ({ restEndsAt }: Tracker) => restEndsAt !== undefined && restEndsAt > Date.now();
    return companion.answer({
      completeSet: doing(({ setId }, current) => {
        const isLogged = current.session.exercises.some(({ sets }) => sets.some(({ id, completedAt }) => id === setId && completedAt));
        return isLogged || problemWith(current, String(setId), latest.current.surroundings) ? undefined : { type: 'log', setId: String(setId) };
      }),
      correctReps: doing(({ setId, delta }, current) => (isResting(current) ? { type: 'correctReps', setId: String(setId), delta: Number(delta) } : undefined)),
      addRest: doing((_, current) => (isResting(current) ? { type: 'addRest' } : undefined)),
      skipRest: doing(() => ({ type: 'skipRest' })),
      completeWorkout: async () => {
        const sessionId = await latest.current.finish();
        // The app opens next on what the workout came to.
        if (sessionId) links.hold({ to: 'session', sessionId, authorId: uid, opensComments: false });
      },
    });
  }, [isRead, companion, uid, dispatch, show]);

  /** In front, the tracker makes its own sound. */
  const restIsOver = useCallback((hasSound: boolean) => void (alerts.current = hasSound && AppState.currentState !== 'active'), []);
  return { isShowing, restIsOver };
}
