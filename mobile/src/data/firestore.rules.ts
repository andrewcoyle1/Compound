/**
 * What the app reads and writes, through its own Firestore store and against firestore.rules. Needs the Firestore
 * emulator and the functions' packages (`npm ci` in functions/). From functions/:
 *
 *   firebase emulators:exec --only firestore --project demo-compound 'npm --prefix ../mobile run test:rules'
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { sampleUser } from '@/features/auth/auth';
import { claimUsername } from '@/features/account/username';
import { profileChange } from '@/features/account/profileChange';
import { creating, leaving } from '@/features/challenges/challenge';
import { answerRequest, markRead } from '@/features/notifications/inbox';
import { accepting, declining, sending } from '@/features/sharing/sharing';
import { myInvite } from '@/features/social/invite';
import { addComment, block, cancelRequest, deleteComment, fileReport, follow, likeComment, likeSession, nudge, unblock, unfollow } from '@/features/social/writes';
import { workoutTemplate, exercise } from '@/models/training';
import { share as shareModel } from '@/models/social';
import type { Stored } from '@/models/codec';
import { type User, user } from '@/models/user';
import { challengeId, friendId, sampleDocuments, shareId } from '@/sample/documents';

import { type Change, applyChanges } from './changes';
import { firestoreStore } from './firestoreStore';
import type { Source } from './live';
import { paths, sources } from './sources';

jest.mock('expo-sqlite/kv-store', () => ({}));
// The web SDK has the calls the native one has.
jest.mock('@react-native-firebase/firestore', () => jest.requireActual('../../../functions/node_modules/firebase/firestore'));

const { uid } = sampleUser;
const now = new Date();
const documents = sampleDocuments(now);
const them = friendId('Bob');
const profileOf = (id: string): User => user.decode(documents[`users/${id}`] as Stored);
const me = profileOf(uid);
const ownPaths = Object.keys(documents).filter((path) => path.startsWith(`users/${uid}`));
/** Only the functions and other people write these. */
const isOthers = (path: string) => /\/(strava_activities|coach_chats|notifications|follow_requests)\//.test(path);

/** Taken as the app takes it, before the profile has it. */
const reserved = me.username ? { [`usernames/${me.username}`]: { user_id: uid, date_created: now } } : {};

describe('under firestore.rules', () => {
  const testing = () => jest.requireActual('../../../functions/node_modules/@firebase/rules-unit-testing');
  const { doc, setDoc, waitForPendingWrites } = jest.requireActual('../../../functions/node_modules/firebase/firestore');
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  let env: any;
  /** Someone's app, and what the server refused it. */
  function appOf(id: string) {
    const firestore = env.authenticatedContext(id).firestore();
    const refused: string[] = [];
    const store = firestoreStore(firestore, (context, error) => refused.push(`${context}: ${error}`));
    const settle = async () => {
      await waitForPendingWrites(firestore);
      await new Promise((resolve) => setTimeout(resolve, 20));
      return refused;
    };
    return { store, settle, make: async (changes: readonly Change[]) => { await applyChanges(store, changes); return settle(); } };
  }
  const seed = (given: Record<string, unknown>) =>
    env.withSecurityRulesDisabled((context: { firestore(): unknown }) => Promise.all(Object.entries(given).map(([path, stored]) => setDoc(doc(context.firestore(), path), stored))));

  beforeAll(async () => {
    Object.assign(globalThis, (globalThis as unknown as { ofNode: object }).ofNode);
    env = await testing().initializeTestEnvironment({ projectId: 'demo-compound', firestore: { rules: readFileSync(join(__dirname, '../../../firestore.rules'), 'utf8') } });
  });
  beforeEach(() => env.clearFirestore());
  afterAll(() => env.cleanup());

  const read = <T>(source: Source<T>, id = uid) =>
    new Promise<T>((resolve, reject) => {
      const stop = source.watch(appOf(id).store, (value) => { setTimeout(() => stop(), 0); resolve(value); }, reject, (context, error) => reject(new Error(`${context}: ${error}`)));
    });

  const everySource: Record<string, () => Source<unknown>> = {
    ...Object.fromEntries(
      (['profile', 'sessions', 'meals', 'measurements', 'progressPhotos', 'steps', 'foods', 'recipes', 'gyms', 'workouts', 'mesocycles', 'macrocycles', 'dayAnnotations', 'exercises', 'dietPlan', 'goal', 'analyticsSettings',
        'foodLogSettings', 'workoutSettings', 'exerciseSettings', 'privateSettings', 'coachChats', 'strategySettings', 'checkInRecord', 'loggingBreak', 'stravaActivities', 'followers', 'notifications', 'challenges', 'sentFollowRequests',
      ] as const).map((name) => [name, () => sources[name](uid) as Source<unknown>]),
    ),
    publicProfile: () => sources.publicProfile(them),
    following: () => sources.following(me),
    followingSessions: () => sources.followingSessions(me),
    sessionsBy: () => sources.sessionsBy(them),
    session: () => sources.session(them, `${them}-1`),
    comments: () => sources.comments(`${them}-1`, them),
    followRequests: () => sources.followRequests(me),
    challenge: () => sources.challenge(challengeId),
    challengeProgress: () => sources.challengeProgress([challengeId]),
    share: () => sources.share(shareId),
  };
  it('names every source', () => {
    const named = new Set([...Object.keys(everySource), 'people', 'coachChat']);
    expect(Object.keys(sources).filter((name) => !named.has(name))).toEqual([]);
  });
  it.each(Object.keys(everySource))('reads %s', async (name) => {
    await seed(documents);
    await expect(read(everySource[name]!())).resolves.not.toThrow();
  });

  it('writes each of the user’s own documents, new and again', async () => {
    const own = ownPaths.filter((path) => !isOthers(path)).map((path) => ({ path, stored: documents[path] as Stored }));
    await seed(reserved);
    const app = appOf(uid);
    expect(await app.make(own)).toEqual([]);
    expect(await app.make(own)).toEqual([]);
    expect(await app.make(own.filter(({ path }) => path !== `users/${uid}`).map(({ path }) => ({ path })))).toEqual([]);
  }, 60_000);

  it('makes an exercise, takes a username and makes an invite', async () => {
    await seed({ [`users/${uid}`]: documents[`users/${uid}`] });
    const app = appOf(uid);
    const own = { ...exercise.decode(exerciseFixture()), exerciseId: 'mine', authorId: uid };
    await app.make([{ path: `${paths.exercises}/mine`, stored: exercise.encode(own) }, profileChange(uid, { firstName: 'Al' })]);
    expect(await claimUsername(app.store, uid, 'alice_2')).toBe(true);
    await myInvite(app.store, uid, { now, newCode: () => 'ABCD2345' });
    expect(await app.settle()).toEqual([]);
  });

  const target = profileOf(them);
  const stranger = { ...profileOf(friendId('Grace')), isPrivate: true };
  const session = { id: `${them}-1`, authorId: them };
  const comment = { id: 'c', sessionId: session.id, sessionAuthorId: them, authorId: uid, authorName: 'Alice', authorImageUrl: null, text: 'Nice', dateCreated: now, parentId: null, mentionedUserIds: [friendId('Dana')], likedByUserIds: [] };
  const social: Record<string, () => Change[]> = {
    'follows and unfollows': () => [...follow(me, profileOf(friendId('Grace')), now), ...unfollow(me, friendId('Grace'))],
    'asks to follow, and takes it back': () => [...follow(me, stranger, now), ...cancelRequest(me, stranger.userId)],
    'blocks and unblocks': () => [...block(me, target.userId, false), ...unblock(me, target.userId)],
    nudges: () => nudge(me, them, now),
    'likes a workout': () => [...likeSession(me, { id: `${them}-2`, authorId: them }, true, now), ...likeSession(me, session, false, now).slice(0, 1)],
    comments: () => addComment(comment as Parameters<typeof addComment>[0], undefined),
    'likes a comment': () => [likeComment(me, 'sample-comment-2', true)],
    'deletes a comment': () => [deleteComment('sample-comment-3', now)],
    'reports someone': () => [fileReport({ id: 'r', reporterId: uid, targetType: 'user', targetId: them, targetAuthorId: them, reason: 'spam', dateCreated: now, status: 'open' } as unknown as Parameters<typeof fileReport>[0])],
    'starts a challenge': () => [creating({ title: 'Go', targetSessions: 4, days: 7, memberIds: [them] }, { uid, id: 'new', now })],
    'leaves a challenge': () => [leaving({ id: challengeId } as Parameters<typeof leaving>[0], uid)],
    'shares a workout': () => sending({ kind: 'template', payload: workoutTemplate.decode(documents[ownPaths.find((path) => path.includes('/workout_templates/'))!] as Stored) }, [friendId('Dana')], { me, now, newId: () => 'sent' }),
    'keeps what was shared': () => accepting(shareModel.decode(documents[paths.share(shareId)] as Stored), [], { uid, now, newId: ((next) => () => `copy-${next++}`)(0) }),
    'declines what was shared': () => [declining(shareModel.decode(documents[paths.share(shareId)] as Stored))],
    'answers a request': () => [answerRequest(uid, friendId('Henry'), true)],
    'marks notifications read': () => markRead(uid, ['sample-like-Bob']),
  };
  it.each(Object.keys(social))('%s', async (name) => {
    // The notice Bob was sent when the user followed them.
    await seed({ ...documents, [`${paths.notifications(them)}/follow_${uid}`]: { actor_id: uid } });
    expect(await appOf(uid).make(social[name]!())).toEqual([]);
  });
});

const exerciseFixture = () => {
  const { fromTagged } = jest.requireActual<typeof import('@/models/tagged')>('@/models/tagged');
  return fromTagged(JSON.parse(readFileSync(join(__dirname, '../../../contracts/firestore/exercise_model/full.json'), 'utf8'))) as Stored;
};
