import { type Auth, deleteUser, reauthenticateWithCredential, revokeToken } from '@react-native-firebase/auth';
import * as Apple from 'expo-apple-authentication';

import { firebaseAuth } from './firebaseAuth';

jest.mock('@react-native-firebase/auth', () => ({
  AppleAuthProvider: { credential: jest.fn(() => 'credential') }, GoogleAuthProvider: { credential: jest.fn() },
  deleteUser: jest.fn(), linkWithCredential: jest.fn(), onIdTokenChanged: jest.fn(), reauthenticateWithCredential: jest.fn(), revokeToken: jest.fn(),
  signInAnonymously: jest.fn(), signInWithCredential: jest.fn(), signOut: jest.fn(), updateProfile: jest.fn(),
}));
jest.mock('@react-native-google-signin/google-signin', () => ({ GoogleSignin: { configure: jest.fn(), signOut: jest.fn() }, isSuccessResponse: jest.fn() }));
jest.mock('expo-apple-authentication', () => ({ signInAsync: jest.fn(), AppleAuthenticationScope: {}, formatFullName: jest.fn(() => '') }));
jest.mock('expo-crypto', () => ({ randomUUID: () => 'nonce', digestStringAsync: async () => 'hash', CryptoDigestAlgorithm: {} }));

const user = { uid: 'me', isAnonymous: false, providerData: [{ providerId: 'apple.com' }] };
const auth = { currentUser: user } as unknown as Auth;
const called = (mock: unknown) => (mock as jest.Mock).mock.invocationCallOrder[0]!;

beforeEach(() => {
  jest.clearAllMocks();
  jest.mocked(Apple.signInAsync).mockResolvedValue({ identityToken: 'token', fullName: null, authorizationCode: 'code' } as never);
  jest.mocked(revokeToken).mockResolvedValue();
});

it('takes back the sign-in with Apple once the profile is gone, and then deletes the account', async () => {
  const deleteProfile = jest.fn(async () => undefined);
  expect(await firebaseAuth(auth).deleteAccount(deleteProfile)).toBe(true);
  expect(revokeToken).toHaveBeenCalledWith(auth, 'code');
  const order = [reauthenticateWithCredential, deleteProfile, revokeToken, deleteUser].map(called);
  expect(order).toEqual([...order].sort((a, b) => a - b));
});

it('deletes the account even when Apple refuses', async () => {
  const warn = jest.spyOn(console, 'error').mockImplementation(() => undefined);
  jest.mocked(revokeToken).mockRejectedValue(new Error('refused'));
  expect(await firebaseAuth(auth).deleteAccount(async () => undefined)).toBe(true);
  expect(deleteUser).toHaveBeenCalledWith(user);
  warn.mockRestore();
});

it('leaves everything be when the user backs out', async () => {
  jest.mocked(Apple.signInAsync).mockRejectedValue({ code: 'ERR_REQUEST_CANCELED' });
  const deleteProfile = jest.fn();
  expect(await firebaseAuth(auth).deleteAccount(deleteProfile)).toBe(false);
  expect(deleteProfile).not.toHaveBeenCalled();
  expect(deleteUser).not.toHaveBeenCalled();
});
