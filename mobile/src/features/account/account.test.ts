import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import type { AuthUser } from '@/features/auth/auth';
import type { User } from '@/models/user';

import { accountSaved, deleteProfile, within } from './account';
import { centimetersIn, feetAndInches, heightText } from './height';
import { openingForm, profileSaved } from './profileForm';
import { claimUsername, isUsernameFree, storedUsername, usernameProblem } from './username';

const profile: User = { userId: 'me', didCompleteOnboarding: true, firstName: 'Samuel', submittedLastName: 'Reed', submittedGender: 'male', submittedHeightCentimeters: 180 };

describe('profileSaved', () => {
  const opened = openingForm(profile);
  it('opens on the given names, else the sign-in\'s', () => {
    expect(opened).toMatchObject({ submittedFirstName: 'Samuel', submittedLastName: 'Reed' });
  });
  it('writes only what changed', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me', weekly_session_goal: 4 } });
    await applyChanges(store, [profileSaved('me', opened, { ...opened, submittedFirstName: ' Sam ', submittedExerciseFrequency: '3-4' })!]);
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me', weekly_session_goal: 4, submitted_first_name: 'Sam', submitted_exercise_frequency: '3-4' });
  });
  it('clears an answer set back to not specified', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me', submitted_gender: 'male' } });
    await applyChanges(store, [profileSaved('me', opened, { ...opened, submittedGender: undefined })!]);
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me' });
  });
  it('writes a new picture by its address, and clears one taken away', () => {
    expect(profileSaved('me', opened, { ...opened, submittedProfileImage: 'https://new' })?.stored).toEqual({ submitted_profile_image: 'https://new' });
    const pictured = { ...opened, submittedProfileImage: 'https://old' };
    expect(profileSaved('me', pictured, { ...pictured, submittedProfileImage: undefined })?.stored).toEqual({ submitted_profile_image: removed });
  });
  it('is nothing when nothing changed but spaces', () => {
    expect(profileSaved('me', opened, { ...opened, submittedFirstName: 'Samuel ' })).toBeUndefined();
  });
});

describe('usernames', () => {
  it('are stored in lower case without the @', () => expect(storedUsername(' @Sam.Reed ')).toBe('sam.reed'));
  it.each([['sam', undefined], ['sa', 'tooShort'], ['a'.repeat(21), 'tooLong'], ['.sam', 'edgeDot'], ['sam.', 'edgeDot'], ['sam reed', 'characters'], ['sám', 'characters']])('%s', (name, problem) =>
    expect(usernameProblem(name)).toBe(problem),
  );

  it('are reserved, then put on the profile', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me' } });
    await expect(isUsernameFree(store, 'me', 'sam')).resolves.toBe(true);
    await expect(claimUsername(store, 'me', 'sam')).resolves.toBe(true);
    expect(store.documents.get('usernames/sam')).toEqual({ user_id: 'me', date_created: expect.any(Date) });
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me', username: 'sam' });
  });
  it('are never taken from someone else', async () => {
    const taken = { user_id: 'them' };
    const store = memoryStore({ 'users/me': { user_id: 'me' }, 'usernames/sam': taken });
    await expect(isUsernameFree(store, 'me', 'sam')).resolves.toBe(false);
    await expect(claimUsername(store, 'me', 'sam')).resolves.toBe(false);
    expect(store.documents.get('usernames/sam')).toBe(taken);
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me' });
  });
  it('go to whoever the server heard first', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me' } });
    store.settled = async (path) => {
      store.documents.set(path, { user_id: 'them' });
      return true;
    };
    await expect(claimUsername(store, 'me', 'sam')).resolves.toBe(false);
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me' });
  });
  it('use a reservation left by an attempt that failed', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me' }, 'usernames/sam': { user_id: 'me' } });
    await expect(claimUsername(store, 'me', 'sam')).resolves.toBe(true);
    expect(store.documents.get('users/me')).toMatchObject({ username: 'sam' });
  });
});

describe('the account', () => {
  const before: AuthUser = { uid: 'me', isAnonymous: true, providers: [] };
  it('is told of its sign-in', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me', is_anonymous: true } });
    await applyChanges(store, [accountSaved(before, { uid: 'me', isAnonymous: false, email: 'sam@example.com', providers: ['apple'] })!]);
    expect(store.documents.get('users/me')).toEqual({ user_id: 'me', is_anonymous: false, email: 'sam@example.com', auth_providers: ['apple'] });
  });
  it('is left alone when the sign-in opened another', () => {
    expect(accountSaved(before, { uid: 'other', isAnonymous: false, providers: ['google'] })).toBeUndefined();
  });
  it('is not deleted when the server keeps the profile', async () => {
    const store = memoryStore({ 'users/me': { user_id: 'me' } });
    await deleteProfile(store, 'me');
    expect(store.documents.size).toBe(0);
    store.settled = async () => true;
    await expect(deleteProfile(store, 'me')).rejects.toThrow('kept');
  });
  it('gives up without a connection', async () => {
    await expect(within(5, new Promise(() => undefined))).rejects.toThrow('No answer');
    await expect(within(1000, Promise.resolve(1))).resolves.toBe(1);
  });
});

test('feet and inches never show 12 inches', () => {
  expect(feetAndInches(182.8)).toEqual({ feet: 6, inches: 0 });
  expect(centimetersIn({ feet: 5, inches: 9 })).toBe(175);
  for (let inches = 36; inches < 108; inches++) {
    const height = { feet: Math.floor(inches / 12), inches: inches % 12 };
    expect(feetAndInches(centimetersIn(height))).toEqual(height);
  }
  expect(heightText(175.3, 'inches')).toBe('5 ft 9 in');
  expect(heightText(175.3, 'centimeters')).toBe('175 cm');
});
