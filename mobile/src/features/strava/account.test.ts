import { memoryDeviceStore } from '@/data/deviceStore';
import { memoryStore } from '@/data/memoryStore';
import { type StravaApi, StravaError, type StravaFailure, memoryStrava } from '@/data/strava';
import { type WorkoutSession, workoutSession } from '@/models/training';
import { sampleDocuments } from '@/sample/documents';
import { sampleUser } from '@/features/auth/auth';

import { stravaAccount } from './account';

jest.mock('expo-sqlite/kv-store', () => ({}));

const { uid } = sampleUser;
const now = new Date(2026, 11, 27, 12);
const alice = { id: 1, firstname: 'Alice' };
const pathOf = (id: string) => `users/${uid}/workout_sessions/${id}`;
const refusing = (failure: StravaFailure) => async () => Promise.reject(new StravaError(failure));
/** Two workouts that aren't on Strava yet. */
const [first, second] = Object.entries(sampleDocuments(now)).flatMap(([path, stored]) => (path.startsWith(pathOf('')) && stored.strava_activity_id === undefined ? path.split('/').at(-1)! : [])) as [string, string];

function made({ api = memoryStrava(alice) as ReturnType<typeof memoryStrava>, device = memoryDeviceStore(), override = {} as Partial<StravaApi> } = {}) {
  const store = memoryStore(sampleDocuments(now));
  const report = jest.fn();
  const wait = jest.fn(async () => undefined);
  const signedIn = { is: true };
  Object.assign(api, override);
  const account = stravaAccount({ api, store, device, uid, isSignedIn: () => signedIn.is, now: () => now, newId: () => 'N', wait, report });
  const stored = (id: string): WorkoutSession => workoutSession.decode(store.documents.get(pathOf(id))!);
  return { api, store, device, report, wait, signedIn, account, stored };
}

describe('the connection', () => {
  it('is remembered on the device, and asked about', async () => {
    const { account, device, api } = made();
    expect(account.state().athlete).toBeUndefined();
    await account.refresh();
    expect(account.state().athlete).toEqual(alice);
    expect(made({ device, api }).account.state().athlete).toEqual(alice);
  });
  it('stays as remembered while the server can’t be asked', async () => {
    const { device, account } = made();
    await account.refresh();
    const offline = made({ device, override: { connection: refusing('unavailable') } });
    await offline.account.refresh();
    expect(offline.account.state().athlete).toEqual(alice);
  });
  it('is given up with its queue, but not when the server couldn’t', async () => {
    const { account, api } = made({ override: { upload: refusing('busy') } });
    await account.refresh();
    await account.enqueue([first]);
    const { disconnect } = api;
    api.disconnect = refusing('unavailable');
    await expect(account.disconnect()).rejects.toThrow('unavailable');
    expect(account.state()).toMatchObject({ athlete: alice, pending: [first] });
    api.disconnect = disconnect;
    await account.disconnect();
    expect(account.state()).toMatchObject({ athlete: undefined, pending: [] });
  });
  it('tells whoever watches, and remembers the offer’s answer', () => {
    const { account, device } = made();
    const onChange = jest.fn();
    account.watch(onChange);
    account.answerOffer();
    account.answerOffer();
    expect(onChange).toHaveBeenCalledTimes(1);
    expect(made({ device }).account.state().hasAnswered).toBe(true);
  });
  it('is never asked about in a build without Strava', async () => {
    const connection = jest.fn();
    await made({ override: { isAvailable: false, connection } as unknown as Partial<StravaApi> }).account.refresh();
    expect(connection).not.toHaveBeenCalled();
  });
});

describe('the queue', () => {
  it('sends a workout and keeps the activity’s id', async () => {
    const { account, api, stored } = made();
    await account.refresh();
    await account.enqueue([first]);
    expect(api.uploads).toMatchObject([{ externalId: `compound-${first}`, name: stored(first).name, description: expect.stringContaining(' kg × ') }]);
    expect(stored(first).stravaActivityId).toBe(1001);
    expect(account.state().pending).toEqual([]);
  });
  it('is nothing without a connection', async () => {
    const { account } = made();
    await account.enqueue([first]);
    expect(account.state().pending).toEqual([]);
  });
  it('sends an edit to the activity that is there', async () => {
    const { account, api, store } = made();
    await account.refresh();
    await store.update(pathOf(first), { strava_activity_id: 21, name: 'Renamed' });
    await account.enqueue([first]);
    expect(api.uploads).toEqual([]);
    expect(api.updates).toMatchObject([{ id: 21, name: 'Renamed' }]);
  });
  it('drops a workout that was deleted while it waited', async () => {
    const { account, api, store } = made({ override: {} });
    await account.refresh();
    await store.delete(pathOf(first));
    await account.enqueue([first]);
    expect([api.uploads, account.state().pending]).toEqual([[], []]);
  });
  it.each(['busy', 'unavailable'] as const)('stops at %s and keeps the rest', async (failure) => {
    const upload = jest.fn(refusing(failure));
    const { account } = made({ override: { upload } });
    await account.refresh();
    await account.enqueue([first, second]);
    expect(upload).toHaveBeenCalledTimes(1);
    expect(account.state().pending).toEqual([first, second]);
  });
  it('drops what Strava will never take, and goes on', async () => {
    const upload = jest.fn(refusing('refused'));
    const { account, report } = made({ override: { upload } });
    await account.refresh();
    await account.enqueue([first, second]);
    expect(upload).toHaveBeenCalledTimes(2);
    expect(account.state().pending).toEqual([]);
    expect(report).toHaveBeenCalledTimes(2);
  });
  it('sends what is queued during a run, a workout changed meanwhile again', async () => {
    const { account, api } = made();
    await account.refresh();
    const { upload } = api;
    api.upload = async (given) => {
      if (given.externalId.endsWith(first)) void account.enqueue([first, second]);
      return upload(given);
    };
    await account.enqueue([first]);
    expect(api.uploads.map(({ externalId }) => externalId)).toEqual([`compound-${first}`, `compound-${second}`]);
    expect(api.updates).toHaveLength(1);
    expect(account.state().pending).toEqual([]);
  });
  it('sends nothing once the user has signed out', async () => {
    const { account, api, signedIn } = made();
    await account.refresh();
    signedIn.is = false;
    await account.enqueue([first]);
    expect(api.uploads).toEqual([]);
    expect(account.state().pending).toEqual([first]);
  });
});

describe('an upload', () => {
  it('is polled until there is an activity', async () => {
    const uploadStatus = jest.fn().mockResolvedValueOnce({ id: 5 }).mockResolvedValue({ id: 5, activityId: 77 });
    const { account, wait, stored } = made({ override: { upload: async () => ({ id: 5 }), uploadStatus } });
    await account.refresh();
    await account.enqueue([first]);
    expect(wait).toHaveBeenCalledTimes(2);
    expect(stored(first).stravaActivityId).toBe(77);
  });
  it('waits for the next run when Strava is still at it', async () => {
    const { account, wait } = made({ override: { upload: async () => ({ id: 5 }), uploadStatus: async () => ({ id: 5 }) } });
    await account.refresh();
    await account.enqueue([first]);
    expect(wait).toHaveBeenCalledTimes(10);
    expect(account.state().pending).toEqual([first]);
  });
  it('that is a duplicate is the activity it names', async () => {
    const { account, stored } = made({ override: { upload: async () => ({ id: 5, error: 'compound-1 duplicate of activity 21234316' }) } });
    await account.refresh();
    await account.enqueue([first]);
    expect(stored(first).stravaActivityId).toBe(21234316);
  });
});

describe('a token', () => {
  it('is used until a minute before it runs out', async () => {
    const token = jest.fn(async () => ({ accessToken: 'T', expiresAt: now.getTime() / 1000 + 61 }));
    const { account } = made({ override: { token } });
    await account.refresh();
    await account.enqueue([first, second]);
    expect(token).toHaveBeenCalledTimes(1);
  });
  it('is replaced once when Strava refuses it, and refused twice means disconnected', async () => {
    const token = jest.fn(async () => ({ accessToken: 'T', expiresAt: Number.MAX_SAFE_INTEGER }));
    const { account } = made({ override: { token, upload: refusing('revoked') } });
    await account.refresh();
    await account.enqueue([first]);
    expect(token).toHaveBeenCalledTimes(2);
    expect(account.state()).toMatchObject({ athlete: undefined, pending: [first] });
  });
});

it('uploads a test of one set', async () => {
  const { account, api } = made();
  await account.uploadTest();
  expect(api.uploads).toMatchObject([{ externalId: 'compound-test-N', description: 'Test upload from Compound — safe to delete.\n\nBarbell Bench Press: 60 kg × 10' }]);
});
