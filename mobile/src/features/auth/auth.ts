export type SignInMethod = 'apple' | 'google' | 'anonymous';

export type AuthUser = {
  uid: string;
  isAnonymous: boolean;
  email?: string;
  displayName?: string;
  providers: ('apple' | 'google')[];
};

/** Who is signed in (`auth_repository` in the Flutter app). */
export interface Auth {
  currentUser(): AuthUser | undefined;
  /** Calls `onChange` when someone signs in or out, or their account changes. */
  watch(onChange: (user: AuthUser | undefined) => void): () => void;
  /**
   * Signs in; an anonymous user's account is linked, so they keep what they logged. Resolves to
   * false when the user backs out.
   */
  signIn(method: SignInMethod): Promise<boolean>;
  signOut(): Promise<void>;
}

export const sampleUser: AuthUser = { uid: 'mock_user_123', isAnonymous: false, email: 'alice@example.com', displayName: 'Alice Cooper', providers: ['apple'] };

/** Accounts in memory, for tests and the sample build. */
export function memoryAuth(user?: AuthUser): Auth {
  let current = user;
  const watchers = new Set<(user: AuthUser | undefined) => void>();
  const change = (next: AuthUser | undefined) => {
    current = next;
    watchers.forEach((notify) => notify(current));
  };
  return {
    currentUser: () => current,
    watch(onChange) {
      watchers.add(onChange);
      onChange(current);
      return () => watchers.delete(onChange);
    },
    async signIn(method) {
      if (method === 'anonymous') change({ uid: 'in-memory-anonymous', isAnonymous: true, providers: [] });
      else change({ ...sampleUser, uid: current?.isAnonymous ? current.uid : sampleUser.uid, providers: [method] });
      return true;
    },
    signOut: async () => change(undefined),
  };
}
