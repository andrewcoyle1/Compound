import type { SessionComment } from '@/models/social';
import type { User } from '@/models/user';

import { insertMention, mentionSuggestions, mentionables, mentionedIds, textParts, threaded, visibleComments } from './thread';

const comment = (id: string, minute: number, more: Partial<SessionComment> = {}): SessionComment => ({
  id, sessionId: 's', sessionAuthorId: 'ann', authorId: 'ann', authorName: 'Ann Lee', authorImageUrl: null, text: id, dateCreated: new Date(2026, 11, 26, 9, minute), parentId: null, mentionedUserIds: [],
  likedByUserIds: [], ...more,
});
const person = (userId: string, submittedFirstName: string, more: Partial<User> = {}): User => ({ userId, didCompleteOnboarding: true, submittedFirstName, ...more });
const me = person('me', 'Me', { blockedUserIds: ['troll'] });

it('puts replies under what they answer, oldest first', () => {
  const thread = threaded([comment('c', 3, { parentId: 'a' }), comment('b', 2), comment('a', 1), comment('orphan', 4, { parentId: 'gone' })]);
  expect(thread.map(({ comment: { id }, isReply }) => [id, isReply])).toEqual([['a', false], ['c', true], ['b', false], ['orphan', false]]);
});

it('hides blocked people and moderated comments, with their replies', () => {
  const comments = [comment('a', 1, { authorId: 'troll' }), comment('b', 2, { parentId: 'a' }), comment('c', 3, { hidden: true }), comment('d', 4, { hidden: true, authorId: 'me' }), comment('e', 5)];
  expect(visibleComments(comments, me).map(({ id }) => id)).toEqual(['d', 'e']);
});

describe('mentions', () => {
  const known = mentionables([me, person('sam', 'Sam', { submittedLastName: 'Fox' }), person('samantha', 'Samantha', { username: 'sam.b' })], [comment('a', 1), comment('b', 2, { authorId: 'sam', authorName: 'Old Name' })]);

  it('knows everyone once, a profile’s name first', () => {
    expect(known.map(({ id, handle }) => [id, handle])).toEqual([['me', 'Me'], ['sam', 'Sam'], ['samantha', 'sam.b'], ['ann', 'Ann']]);
  });

  it('suggests by name or username while one is typed, never the user', () => {
    const ids = (draft: string) => mentionSuggestions(draft, known, 'me').map(({ id }) => id);
    expect([ids('hi @sam'), ids('hi @samf'), ids('@m'), ids('mail@sam'), ids('hi @sam ')]).toEqual([['sam', 'samantha'], ['sam'], [], [], []]);
    expect(insertMention('hi @sa', known[2]!)).toBe('hi @sam.b ');
  });

  it('records only who is still named, not a longer name that starts the same', () => {
    expect(mentionedIds('Nice @sam.b.', known)).toEqual(['samantha']);
    expect(mentionedIds('@Sam, @Samuel', known)).toEqual(['sam']);
    expect(mentionedIds('@Samuel', known)).toEqual([]);
  });

  it('picks mentions out of the text', () => {
    expect(textParts(comment('a', 1, { text: 'Go @Sam, go @Ann', mentionedUserIds: ['sam'] }), known)).toEqual([
      { text: 'Go ', isMention: false }, { text: '@Sam', isMention: true }, { text: ', go @Ann', isMention: false },
    ]);
  });
});
