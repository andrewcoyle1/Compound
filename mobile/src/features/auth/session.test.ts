import { memoryStore } from '@/data/memoryStore';
import type { DocumentStore } from '@/data/store';

import { memoryAuth, sampleUser } from './auth';
import { type Session, followSession, profilePath } from './session';

const now = new Date('2026-12-26T09:41:00Z');
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function follow(auth = memoryAuth(), store: DocumentStore = memoryStore()) {
  const seen: Session[] = [];
  const report = jest.fn();
  const session = followSession({ auth, store, appVersion: '2.0.0', now: () => now, onChange: (next) => seen.push(next), report });
  return { ...session, seen, report, last: () => seen[seen.length - 1] };
}

it('makes a profile for a new account, as the Flutter app writes it', async () => {
  const auth = memoryAuth();
  const store = memoryStore();
  const { last } = follow(auth, store);
  expect(last()).toEqual({ status: 'signedOut' });
  await auth.signIn('apple');
  await flush();
  expect(store.documents.get(profilePath(sampleUser.uid))).toEqual({
    user_id: sampleUser.uid,
    email: sampleUser.email,
    is_anonymous: false,
    auth_providers: ['apple'],
    display_name: 'Alice Cooper',
    creation_date: now,
    creation_version: '2.0.0',
    last_sign_in_date: now,
    did_complete_onboarding: false,
  });
  expect(last()).toMatchObject({ status: 'ready', profile: { displayName: 'Alice Cooper' } });
});

it('reads an existing profile without writing to it', async () => {
  const stored = { user_id: sampleUser.uid, did_complete_onboarding: true, weekly_session_goal: 3 };
  const store = memoryStore({ [profilePath(sampleUser.uid)]: stored });
  const { seen } = follow(memoryAuth(sampleUser), store);
  await flush();
  expect(seen.map((session) => session.status)).toEqual(['loading', 'ready']);
  expect(store.documents.get(profilePath(sampleUser.uid))).toBe(stored);
});

it('never writes over a profile it cannot read', async () => {
  const stored = { user_id: sampleUser.uid };
  const store = memoryStore({ [profilePath(sampleUser.uid)]: stored });
  const { last } = follow(memoryAuth(sampleUser), store);
  await flush();
  expect(last()?.status).toBe('failed');
  expect(store.documents.get(profilePath(sampleUser.uid))).toBe(stored);
});

it('fails when the server cannot be asked, and tries again when told to', async () => {
  const store = memoryStore();
  const online = store.readFromServer;
  store.readFromServer = () => Promise.reject(new Error('unavailable'));
  const { last, retry, report } = follow(memoryAuth(sampleUser), store);
  await flush();
  expect(last()?.status).toBe('failed');
  expect(report).toHaveBeenCalledTimes(1);
  store.readFromServer = online;
  retry();
  await flush();
  expect(last()?.status).toBe('ready');
});

it('keeps the profile when an anonymous account is linked', async () => {
  const auth = memoryAuth();
  const { seen, last } = follow(auth);
  await auth.signIn('anonymous');
  await flush();
  const before = seen.length;
  await auth.signIn('google');
  expect(seen.slice(before).map((session) => session.status)).toEqual(['ready']);
  expect(last()).toMatchObject({ user: { uid: 'in-memory-anonymous', isAnonymous: false } });
});

it('makes no profile for someone who signed out before the server answered', async () => {
  const auth = memoryAuth(sampleUser);
  const store = memoryStore();
  let answer = (_: undefined) => {};
  store.readFromServer = () => new Promise((resolve) => { answer = resolve; });
  const { last } = follow(auth, store);
  await auth.signOut();
  answer(undefined);
  await flush();
  expect(last()).toEqual({ status: 'signedOut' });
  expect(store.documents.size).toBe(0);
});
