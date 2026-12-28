import { memoryCallables } from '@/data/callables';
import { memoryStore } from '@/data/memoryStore';

import { acceptedText, inviteCode, myInvite, newInviteCode, refusedText } from './invite';

const now = new Date(2026, 11, 27);

it('draws codes the server takes, passing over bytes that would favor some letters', () => {
  const bytes = [255, 0, 31, 30, 1, 2, 3, 4, 5, 6];
  let at = 0;
  const code = newInviteCode((count) => Uint8Array.from({ length: count }, () => bytes[at++ % bytes.length]!));
  expect(code).toBe('AA9BCDEF');
  expect(code).toMatch(/^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{8}$/);
});

it('finds the code in what was typed or pasted', () => {
  expect([inviteCode(' push-2345 '), inviteCode('compound://join/PUSH2345'), inviteCode('PUSH234'), inviteCode('PUSH2340')]).toEqual(['PUSH2345', 'PUSH2345', undefined, undefined]);
});

it('makes one invite and keeps to it, without taking a code in use', async () => {
  const store = memoryStore({ 'invites/TAKEN234': { code: 'TAKEN234', inviter_id: 'ann', date_created: now, uses: 0, max_uses: 50 } });
  const codes = ['TAKEN234', 'FREE2345', 'NEVER234'];
  const made = { now, newCode: () => codes.shift()! };
  expect([await myInvite(store, 'me', made), await myInvite(store, 'me', made)]).toEqual(['FREE2345', 'FREE2345']);
  expect(await store.readFromServer('invites/FREE2345')).toEqual({ code: 'FREE2345', inviter_id: 'me', date_created: now, uses: 0, max_uses: 50 });
  expect((await store.readFromServer('invites/TAKEN234'))!.inviter_id).toBe('ann');
});

it('says what came of it', async () => {
  expect(acceptedText({ inviterId: 'ann', youFollow: 'following', theyFollow: 'requested' }, 'Ann')).toBe("You're following Ann. They've asked to follow you.");
  const failure = await memoryCallables(memoryStore({}), 'me').acceptInvite('PUSH2345').catch(refusedText);
  expect(failure).toBe("That invite code doesn't exist.");
  expect(refusedText(new Error('offline'))).toBe('Please try again.');
});
