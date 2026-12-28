import type { CoachEvent } from '@/data/coach';
import type { CoachChat, CoachMessage } from '@/models/social';

import { type Conversation, type ConversationAction, canAskAgain, chatsByDay, messagesOf, opened, reduceConversation } from './conversation';

const now = new Date(2026, 11, 27, 9);
const today = '2026-12-27';
const said = (id: string, role: CoachMessage['role'], text = id): CoachMessage => ({ id, role, text, createdAt: now });
const before = [said('q1', 'user'), said('a1', 'assistant')];
const finished: CoachEvent = { type: 'finished', messageId: 'a2', text: 'Answer', remaining: 40, blocks: [] };

const play = (actions: ConversationAction[], from: Conversation = opened(today)) => actions.reduce(reduceConversation, from);
const asked = (id = 'q2', run = 1, retries?: string): ConversationAction => ({ type: 'asked', run, question: said(id, 'user', 'How?'), saved: before, retries });
const answered = (event: CoachEvent, run = 1): ConversationAction => ({ type: 'answered', run, event, now });
const failed = (failure: Extract<ConversationAction, { type: 'failed' }>['failure'], run = 1): ConversationAction => ({ type: 'failed', run, failure, today });
const ids = (state: Conversation, saved: readonly CoachMessage[] = before) => messagesOf(state, saved).map(({ id }) => id);

it('shows the question at once, then the answer as it is written', () => {
  const state = play([asked(), answered({ type: 'reading', tool: 'get_steps' })]);
  expect(ids(state)).toEqual(['q1', 'a1', 'q2']);
  expect(state.answering).toMatchObject({ tool: 'get_steps', text: '' });
  const writing = play([answered({ type: 'text', text: 'You ' }), answered({ type: 'text', text: 'walked.' })], state);
  expect(writing.answering).toMatchObject({ text: 'You walked.' });
  expect(writing.answering?.tool).toBeUndefined();
});

it('shows an exchange once, whenever the saved chat comes to have it', () => {
  const saved = [...before, said('server-q', 'user', 'How?'), said('a2', 'assistant')];
  const asking = play([asked()]);
  // Saved just before it is answered.
  expect(ids(asking, saved)).toEqual(['q1', 'a1', 'q2']);
  const done = play([answered(finished)], asking);
  expect(ids(done)).toEqual(['q1', 'a1', 'q2', 'a2']);
  expect(ids(done, saved)).toEqual(['q1', 'a1', 'server-q', 'a2']);
});

it('keeps a question that failed or was stopped, and asks it again as the newest', () => {
  expect(play([asked(), failed('unavailable')]).unanswered).toEqual({ q2: 'unavailable' });
  const stopped = play([asked(), { type: 'stopped' }]);
  expect(stopped.unanswered).toEqual({ q2: 'stopped' });
  // What still arrives goes nowhere.
  expect(play([answered(finished), failed('failed')], stopped)).toBe(stopped);
  const retried = play([asked('q3', 2, 'q2')], stopped);
  expect(ids(retried)).toEqual(['q1', 'a1', 'q3']);
  expect(retried.unanswered).toEqual({});
});

it('puts a refused question back in the field and asks for what is missing', () => {
  const state = play([asked(), failed('consent')]);
  expect(state).toMatchObject({ gate: 'consent', returned: { text: 'How?' }, unanswered: {} });
  expect(ids(state)).toEqual(['q1', 'a1']);
  expect(play([{ type: 'gatePassed' }], state).gate).toBeUndefined();
});

it('moves to the new day when the chat is a day old', () => {
  const state = reduceConversation(play([asked()], opened('2026-12-26')), failed('pastDay'));
  expect(state).toMatchObject({ chatId: today, hasNewDay: true, returned: { text: 'How?' }, turns: [] });
});

describe('another answer', () => {
  const again: ConversationAction = { type: 'askedAgain', run: 1, question: before[0]!, answerId: 'a1', saved: before };

  it('takes the place of the old one', () => {
    const state = play([again]);
    expect(ids(state)).toEqual(['q1']);
    const done = play([answered(finished)], state);
    expect(ids(done)).toEqual(['q1', 'a2']);
    expect(ids(done, [said('server-q', 'user'), said('a2', 'assistant')])).toEqual(['server-q', 'a2']);
  });

  it('leaves the old one when it fails or is stopped', () => {
    const state = play([again, failed('unavailable')]);
    expect(ids(state)).toEqual(['q1', 'a1']);
    expect(state).toMatchObject({ failedRetakes: 1, unanswered: {} });
    expect(ids(play([again, { type: 'stopped' }]))).toEqual(['q1', 'a1']);
    const refused = play([again, failed('premium')]);
    expect(refused).toMatchObject({ gate: 'premium', failedRetakes: 0 });
    expect(refused.returned).toBeUndefined();
  });

  it('is only for the newest answer', () => {
    expect(canAskAgain(before)).toBe(true);
    expect(canAskAgain([...before, said('q2', 'user')])).toBe(false);
    expect(canAskAgain([said('a1', 'assistant')])).toBe(false);
  });
});

it('lists chats by day, a day’s own first', () => {
  const chat = (id: string, at: Date, day?: string): CoachChat => ({ id, title: id, createdAt: at, updatedAt: at, messages: [], day });
  const list = chatsByDay([
    chat('older', new Date(2026, 11, 20, 9)), chat('early', new Date(2026, 11, 26, 8)), chat('late', new Date(2026, 11, 26, 20)), chat('2026-12-26', new Date(2026, 11, 26, 7), '2026-12-26'),
  ]);
  expect(list.map(({ day, chats }) => [day, chats.map(({ id }) => id)])).toEqual([['2026-12-26', ['2026-12-26', 'late', 'early']], ['2026-12-20', ['older']]]);
});
