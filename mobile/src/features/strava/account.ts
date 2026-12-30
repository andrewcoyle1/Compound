import { systemExercises } from '@/features/library/exercises';
import { sessionPath } from '@/features/workout/finish';
import type { DeviceStore } from '@/data/deviceStore';
import { paths } from '@/data/sources';
import { type DocumentStore, type ReportError, type Stop, decodeEach } from '@/data/store';
import { type StravaApi, type StravaAthlete, StravaError, type StravaToken, type StravaUpload } from '@/data/strava';
import { profilePath } from '@/features/auth/session';
import { type WorkoutSession, exercise, workoutSession } from '@/models/training';
import { user } from '@/models/user';

import { type StravaContext, describe, strengthFile } from './upload';

/** What the device keeps for an account. */
export type StravaState = {
  /** As last known, so that a launch needn't wait for the server. */
  athlete?: StravaAthlete;
  /** The ids of the workouts to send, or to send again once changed, oldest first. */
  pending: readonly string[];
  /** Whether the offer to connect was answered. */
  hasAnswered: boolean;
};

type Given = {
  api: StravaApi;
  store: DocumentStore;
  device: DeviceStore;
  uid: string;
  /** Whether `uid` is still who is signed in. The server gives a token for whoever is, so nothing goes out after. */
  isSignedIn: () => boolean;
  now: () => Date;
  newId: () => string;
  wait: (milliseconds: number) => Promise<void>;
  report: ReportError;
};
export type StravaAccount = ReturnType<typeof stravaAccount>;

/** Strava makes most activities within two seconds, and asks to be polled once a second at most. */
const [pollEvery, mostPolls] = [1000, 10];

/**
 * One account's Strava (`strava_repository.dart`). Workouts wait in a queue on the device until Strava has them.
 * Its limits are for the whole app, so a long history goes up over several returns to the app.
 */
export function stravaAccount({ api, store, device, uid, isSignedIn, now, newId, wait, report }: Given) {
  const key = `strava_${uid}`;
  let state = read();
  const listeners = new Set<() => void>();
  let token: StravaToken | undefined;
  let isSending = false;
  /** What this run of the queue has taken up. One queued again meanwhile leaves it, and is sent once more. */
  const taken = new Set<string>();

  function read(): StravaState {
    const none: StravaState = { pending: [], hasAnswered: false };
    try {
      return { ...none, ...(JSON.parse(device.get(key) ?? '{}') as Partial<StravaState>) };
    } catch {
      return none;
    }
  }
  function set(change: Partial<StravaState>) {
    const next = { ...state, ...change };
    if (JSON.stringify(next) === JSON.stringify(state)) return;
    state = next;
    device.set(key, JSON.stringify(state));
    listeners.forEach((tell) => tell());
  }

  // Tokens

  async function currentToken(): Promise<string> {
    if (!isSignedIn()) throw new StravaError('unavailable');
    if (!token || token.expiresAt <= now().getTime() / 1000 + 60) token = await api.token();
    if (!isSignedIn()) throw new StravaError('unavailable');
    return token.accessToken;
  }
  /** A token Strava refuses is replaced once. Refused again, the user has taken their permission back. */
  async function withToken<T>(ask: (accessToken: string) => Promise<T>): Promise<T> {
    const failure = (error: unknown) => (error instanceof StravaError ? error.failure : undefined);
    try {
      try {
        return await ask(await currentToken());
      } catch (error) {
        if (failure(error) !== 'revoked') throw error;
        token = undefined;
        return await ask(await currentToken());
      }
    } catch (error) {
      if (failure(error) !== 'revoked' && failure(error) !== 'notConnected') throw error;
      token = undefined;
      set({ athlete: undefined });
      throw new StravaError('notConnected', error);
    }
  }

  // Sending

  async function readContext(): Promise<StravaContext> {
    const [own, stored] = await Promise.all([store.readAll({ collection: paths.exercises, where: [['author_id', '==', uid]] }), store.readFromServer(profilePath(uid))]);
    const profile = stored && user.decode(stored);
    return {
      library: [...decodeEach(own, exercise, (value) => value, report), ...systemExercises()],
      weightUnit: profile?.submittedWeightUnitPreference ?? 'kilograms',
      distanceUnit: profile?.submittedDistanceUnitPreference ?? 'kilometers',
    };
  }

  /** The id of the activity Strava makes of it, or undefined while it is still at it. */
  async function deliver(upload: StravaUpload): Promise<number | undefined> {
    let status = await withToken((accessToken) => api.upload(upload, accessToken));
    for (let poll = 0; ; poll++) {
      // A duplicate is the first upload having worked.
      const duplicate = /duplicate of activity (\d+)/.exec(status.error ?? '')?.[1];
      const id = status.activityId ?? (duplicate ? Number(duplicate) : undefined);
      if (id !== undefined) return id;
      if (status.error) throw new StravaError('processingFailed', new Error(status.error));
      if (poll === mostPolls) return undefined;
      await wait(pollEvery);
      const uploadId = status.id;
      status = await withToken((accessToken) => api.uploadStatus(uploadId, accessToken));
    }
  }

  const uploadOf = (session: WorkoutSession, context: StravaContext, externalId: string): StravaUpload | undefined => {
    const file = strengthFile(session, context.library);
    return file && { name: session.name, description: describe(session, context), externalId, file };
  };

  /** Whether it is done with, rather than to be tried again later. */
  async function send(id: string, context: () => Promise<StravaContext>): Promise<boolean> {
    const path = sessionPath({ authorId: uid, id });
    // It goes up only once it is saved: one the server refused, or the user deleted, would be on Strava alone.
    const stored = (await store.settled(path)) ? await store.readFromServer(path) : undefined;
    const [session] = decodeEach(stored ? [{ path, data: stored }] : [], workoutSession, (value) => value, report);
    if (!session || session.deletedAt) return true;
    const { stravaActivityId } = session;
    if (stravaActivityId !== undefined) {
      const details = { name: session.name, description: describe(session, await context()) };
      await withToken((accessToken) => api.updateActivity(stravaActivityId, details, accessToken));
      return true;
    }
    const upload = uploadOf(session, await context(), `compound-${id}`);
    if (!upload) return true;
    const activityId = await deliver(upload);
    if (activityId === undefined) return false;
    await store.update(path, { [workoutSession.keys.stravaActivityId]: activityId });
    return true;
  }

  /** Sends the queue in order. It stops at a failure the rest would meet too, and drops what Strava will never take. */
  async function sync(): Promise<void> {
    if (isSending) return;
    isSending = true;
    taken.clear();
    let reading: Promise<StravaContext> | undefined;
    const context = () => (reading ??= readContext());
    try {
      while (state.athlete && isSignedIn()) {
        const id = state.pending.find((one) => !taken.has(one));
        if (id === undefined) return;
        taken.add(id);
        let isDone: boolean;
        try {
          isDone = await send(id, context);
        } catch (error) {
          const failure = error instanceof StravaError ? error.failure : 'unavailable';
          report('Could not send a workout to Strava', error);
          if (failure !== 'refused' && failure !== 'processingFailed') return;
          isDone = true;
        }
        if (isDone && taken.has(id)) set({ pending: state.pending.filter((one) => one !== id) });
      }
    } finally {
      isSending = false;
    }
  }

  return {
    state: () => state,
    watch(onChange: () => void): Stop {
      listeners.add(onChange);
      return () => void listeners.delete(onChange);
    },
    sync,
    /** Asks the server who is connected, as that can change on another phone or at Strava, then sends the queue. */
    async refresh() {
      if (!api.isAvailable) return;
      try {
        const athlete = await api.connection();
        if (isSignedIn()) set({ athlete });
      } catch (error) {
        report('Could not ask about Strava', error);
      }
      await sync();
    },
    /** Queues workouts to send, or to send again once changed. Nothing without a connection. */
    async enqueue(ids: readonly string[]) {
      if (!state.athlete || ids.length === 0) return;
      ids.forEach((id) => taken.delete(id));
      set({ pending: [...new Set([...state.pending, ...ids])] });
      await sync();
    },
    /** Throws a `StravaError`. */
    async connect() {
      const connected = await api.connect();
      token = connected.token;
      set({ athlete: connected.athlete });
    },
    /** Throws, and stays connected, when the server couldn't. */
    async disconnect() {
      await api.disconnect();
      token = undefined;
      set({ athlete: undefined, pending: [] });
    },
    answerOffer: () => set({ hasAnswered: true }),
    /** Makes a real activity of one set, which the user can delete. Throws a `StravaError`. */
    async uploadTest() {
      const end = now();
      const start = new Date(end.getTime() - 30 * 60_000);
      const session = {
        id: 'test', name: 'Compound Test Upload', dateCreated: start, endedAt: end, notes: 'Test upload from Compound — safe to delete.',
        exercises: [{ templateId: 'system-barbell-bench-press', name: 'Barbell Bench Press', sets: [{ reps: 10, weightKg: 60, completedAt: end }] }],
      } as unknown as WorkoutSession;
      await deliver(uploadOf(session, { library: [], weightUnit: 'kilograms', distanceUnit: 'kilometers' }, `compound-test-${newId()}`)!);
    },
  };
}
