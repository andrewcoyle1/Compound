/** Inviting a friend by a code of their own (`social_rules.dart`, `invite_cubit.dart`). */
import { type InviteAcceptance, refusalOf } from '@/data/callables';
import type { DocumentStore } from '@/data/store';
import { t } from '@/l10n';
import { invite } from '@/models/social';

/** Without the letters and digits that look alike. The server accepts no others. */
const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const codeLength = 8;
/** How many times an invite can be used, as the server wants it. */
const maxUses = 50;

/** A code from random bytes. Those past the last whole run of the alphabet are passed over, so each letter is as likely. */
export function newInviteCode(randomBytes: (count: number) => Uint8Array): string {
  let code = '';
  while (code.length < codeLength) {
    for (const byte of randomBytes(codeLength)) {
      if (byte < 256 - (256 % alphabet.length) && code.length < codeLength) code += alphabet[byte % alphabet.length];
    }
  }
  return code;
}

/** The code in what was typed or pasted, which may be the whole link, in any case and with spaces or dashes. */
export function inviteCode(typed: string): string | undefined {
  const code = typed.trim().replace(/^compound:\/\/join\//i, '').toUpperCase().replace(/[\s-]/g, '');
  return code.length === codeLength && [...code].every((letter) => alphabet.includes(letter)) ? code : undefined;
}

export const inviteLink = (code: string) => `compound://join/${code}`;

/** The user's one invite, made the first time. Fails offline: only the server knows whether a code is free. */
export async function myInvite(store: DocumentStore, uid: string, { now, newCode }: { now: Date; newCode: () => string }): Promise<string> {
  const [existing] = await store.readAll({ collection: 'invites', where: [[invite.keys.inviterId, '==', uid]], limit: 1 });
  if (existing) return invite.decode(existing.data).code;
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = newCode();
    if (await store.readFromServer(`invites/${code}`)) continue;
    await store.merge(`invites/${code}`, invite.encode({ code, inviterId: uid, dateCreated: now, uses: 0, maxUses }));
    return code;
  }
  throw new Error('No free invite code');
}

/** What to tell the user once they have joined `name`. */
export function acceptedText({ youFollow, theyFollow }: InviteAcceptance, name: string): string {
  if (youFollow === 'following') return theyFollow === 'following' ? t('inviteBothFollowing') : t('inviteYouFollowTheyRequested', { name });
  return theyFollow === 'following' ? t('inviteTheyFollowYouRequested', { name }) : t('inviteBothRequested');
}

const refusals = {
  'invalid-argument': 'inviteInvalidCode',
  'not-found': 'inviteNotFound',
  'failed-precondition': 'inviteOwn',
  'resource-exhausted': 'inviteExhausted',
  'permission-denied': 'inviteUnavailable',
} as const;

export function refusedText(error: unknown): string {
  const refusal = refusalOf(error);
  return t(refusal && refusal in refusals ? refusals[refusal as keyof typeof refusals] : 'socialTryAgain');
}
