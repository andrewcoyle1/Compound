import {
  AppleAuthProvider, type Auth as FirebaseAuth, type AuthCredential, GoogleAuthProvider, type User, deleteUser, linkWithCredential, onIdTokenChanged,
  reauthenticateWithCredential, revokeToken, signInAnonymously, signInWithCredential, signOut, updateProfile,
} from '@react-native-firebase/auth';
import { GoogleSignin, isSuccessResponse } from '@react-native-google-signin/google-signin';
import * as Apple from 'expo-apple-authentication';
import * as Crypto from 'expo-crypto';

import { reportError } from '@/data/store';

import type { Auth, AuthUser } from './auth';

type Request = { credential: AuthCredential; displayName?: string; /** Apple's, for taking its sign-in back. */ authorizationCode?: string };

/** Asks Apple for a credential, or nothing when the user backs out. */
async function requestApple(): Promise<Request | undefined> {
  const nonce = Crypto.randomUUID();
  try {
    const { identityToken, fullName, authorizationCode } = await Apple.signInAsync({
      requestedScopes: [Apple.AppleAuthenticationScope.FULL_NAME, Apple.AppleAuthenticationScope.EMAIL],
      nonce: await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, nonce),
    });
    if (!identityToken) throw new Error('Apple sent no identity token');
    // Apple gives the name only the first time, and Firebase does not read it from the token.
    const displayName = fullName ? Apple.formatFullName(fullName).trim() : '';
    return { credential: AppleAuthProvider.credential(identityToken, nonce), displayName: displayName || undefined, authorizationCode: authorizationCode ?? undefined };
  } catch (error) {
    if (code(error) === 'ERR_REQUEST_CANCELED') return undefined;
    throw error;
  }
}

async function requestGoogle(): Promise<Request | undefined> {
  const response = await GoogleSignin.signIn();
  if (!isSuccessResponse(response)) return undefined;
  if (!response.data.idToken) throw new Error('Google sent no ID token');
  return { credential: GoogleAuthProvider.credential(response.data.idToken) };
}

const code = (error: unknown) => (typeof error === 'object' && error !== null && 'code' in error ? error.code : undefined);
const providerNames: Record<string, AuthUser['providers'][number]> = { 'apple.com': 'apple', 'google.com': 'google' };

const toAuthUser = (user: User): AuthUser => ({
  uid: user.uid,
  isAnonymous: user.isAnonymous,
  email: user.email ?? undefined,
  displayName: user.displayName ?? undefined,
  providers: user.providerData.flatMap(({ providerId }) => providerNames[providerId] ?? []),
});

export function firebaseAuth(auth: FirebaseAuth): Auth {
  // Reads the client id from GoogleService-Info.plist.
  GoogleSignin.configure();

  return {
    currentUser: () => (auth.currentUser ? toAuthUser(auth.currentUser) : undefined),
    watch: (onChange) => onIdTokenChanged(auth, (user) => onChange(user ? toAuthUser(user) : undefined)),
    async signIn(method, mayLeave) {
      if (method === 'anonymous') {
        await signInAnonymously(auth);
        return true;
      }
      const request = method === 'apple' ? requestApple : requestGoogle;
      let found = await request();
      if (!found) return false;
      let signedIn;
      if (auth.currentUser?.isAnonymous) {
        try {
          signedIn = await linkWithCredential(auth.currentUser, found.credential);
        } catch (error) {
          if (code(error) !== 'auth/credential-already-in-use') throw error;
          if (mayLeave && !(await mayLeave())) return false;
          // That account exists already, so sign in to it. Apple's token works only once: ask again.
          if (method === 'apple') found = await request();
          if (!found) return false;
        }
      }
      signedIn ??= await signInWithCredential(auth, found.credential);
      if (found.displayName && !signedIn.user.displayName) await updateProfile(signedIn.user, { displayName: found.displayName });
      return true;
    },
    async signOut() {
      await signOut(auth);
      await GoogleSignin.signOut();
    },
    async deleteAccount(beforeDelete) {
      const user = auth.currentUser;
      if (!user) throw new Error('No one is signed in');
      const { providers } = toAuthUser(user);
      let found: Request | undefined;
      if (providers.length > 0) {
        found = await (providers.includes('apple') ? requestApple : requestGoogle)();
        if (!found) return false;
        // Firebase asks for a recent sign-in, and refuses one to another account.
        await reauthenticateWithCredential(user, found.credential);
      }
      await beforeDelete();
      // Apple asks apps to take back its sign-in with the account. Without it the account still goes.
      if (found?.authorizationCode) await revokeToken(auth, found.authorizationCode).catch((error: unknown) => reportError('Could not take back the sign-in with Apple', error));
      await deleteUser(user);
      await GoogleSignin.signOut();
      return true;
    },
  };
}
