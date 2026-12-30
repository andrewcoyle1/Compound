import type { CoachEvent, CoachFailure } from '@/data/coach';
import { dayKeyOf } from '@/day';
import type { CoachBlock, CoachChat, CoachMessage } from '@/models/social';

/** An answer under way. `replaces` is the one it is asked in place of. */
type Answering = { run: number; questionId: string; text: string; blocks: CoachBlock[]; tool?: string; replaces?: string };

/** What this screen adds to the saved chat (`CoachCubit` in the Flutter app). */
export type Conversation = {
  /** The day it is about, which is the chat's id. */
  chatId: string;
  /** What has been said here, until the saved chat has it. */
  turns: CoachMessage[];
  /** Answers another was asked in place of, until the saved chat drops them. */
  hidden: string[];
  /** The saved chat as it was when the question was asked: the server saves both sides just before it answers, and both would show. */
  held?: readonly CoachMessage[];
  answering?: Answering;
  /** The questions with no answer, and why. */
  unanswered: Record<string, CoachFailure | 'stopped'>;
  /** What the server refused for, which the screen then asks for. */
  gate?: 'consent' | 'premium';
  /** A question to put back in the field. A new object each time. */
  returned?: { text: string };
  hasAsked: boolean;
  /** The day turned while the chat was open. */
  hasNewDay: boolean;
  /** How many times asking for another answer has failed. */
  failedRetakes: number;
};

export const opened = (chatId: string): Conversation => ({ chatId, turns: [], hidden: [], unanswered: {}, hasAsked: false, hasNewDay: false, failedRetakes: 0 });

export type ConversationAction =
  | { type: 'asked'; run: number; question: CoachMessage; saved: readonly CoachMessage[]; /** The unanswered question this is, asked again as the newest. */ retries?: string }
  | { type: 'askedAgain'; run: number; question: CoachMessage; answerId: string; saved: readonly CoachMessage[] }
  | { type: 'answered'; run: number; event: CoachEvent; now: Date }
  | { type: 'failed'; run: number; failure: CoachFailure; today: string }
  | { type: 'stopped' }
  | { type: 'gatePassed' };

/** The chat on screen. The server saves a question under an id of its own, so once it has the answer, the question before it is there too. */
export function messagesOf({ turns, hidden, held }: Pick<Conversation, 'turns' | 'hidden' | 'held'>, saved: readonly CoachMessage[]): CoachMessage[] {
  const shown = (held ?? saved).filter(({ id }) => !hidden.includes(id));
  const ids = new Set((held ?? saved).map(({ id }) => id));
  const unsaved: CoachMessage[] = [];
  for (const turn of turns) {
    if (hidden.includes(turn.id)) continue;
    if (!ids.has(turn.id)) unsaved.push(turn);
    else if (unsaved.at(-1)?.role === 'user') unsaved.pop();
  }
  return [...shown, ...unsaved];
}

const without = <T>(map: Record<string, T>, key: string) => Object.fromEntries(Object.entries(map).filter(([one]) => one !== key));

/** The answer let go of, with the one it would have replaced back in its place. */
const ended = (state: Conversation): Conversation => ({
  ...state, answering: undefined, held: undefined, hidden: state.hidden.filter((id) => id !== state.answering?.replaces),
});

export function reduceConversation(state: Conversation, action: ConversationAction): Conversation {
  const { answering } = state;
  // What comes after Stop, or from a screen that has moved on.
  if ('event' in action || action.type === 'failed') {
    if (answering?.run !== action.run) return state;
  }
  switch (action.type) {
    case 'asked': {
      const { run, question, saved, retries } = action;
      return {
        ...state,
        turns: [...state.turns.filter(({ id }) => id !== retries), question],
        unanswered: retries ? without(state.unanswered, retries) : state.unanswered,
        held: saved, hasAsked: true, hasNewDay: false,
        answering: { run, questionId: question.id, text: '', blocks: [] },
      };
    }
    case 'askedAgain': {
      const { run, question, answerId, saved } = action;
      return { ...state, held: saved, hidden: [...state.hidden, answerId], answering: { run, questionId: question.id, text: '', blocks: [], replaces: answerId } };
    }
    case 'answered': {
      const { event, now } = action;
      const { blocks, text } = answering!;
      switch (event.type) {
        case 'reading':
          return { ...state, answering: { ...answering!, tool: event.tool } };
        // Something to show means what it was reading is read.
        case 'text':
          return { ...state, answering: { ...answering!, tool: undefined, text: text + event.text } };
        case 'block':
          return { ...state, answering: { ...answering!, tool: undefined, blocks: [...blocks, event.block] } };
        case 'finished':
          return {
            ...state,
            answering: undefined,
            held: undefined,
            turns: [...state.turns, { id: event.messageId, role: 'assistant', text: event.text, createdAt: now, ...(event.blocks.length > 0 ? { blocks: event.blocks } : {}) }],
          };
      }
      break;
    }
    case 'failed': {
      const { failure, today } = action;
      const { questionId, replaces } = answering!;
      const question = [...state.turns, ...(state.held ?? [])].find(({ id }) => id === questionId)!;
      if (failure === 'pastDay') return { ...opened(today), hasNewDay: true, returned: { text: question.text } };
      const rest = ended(state);
      const isGate = failure === 'consent' || failure === 'premium';
      if (replaces) return isGate ? { ...rest, gate: failure } : { ...rest, failedRetakes: rest.failedRetakes + 1 };
      if (isGate) return { ...rest, gate: failure, turns: rest.turns.filter(({ id }) => id !== questionId), returned: { text: question.text } };
      return { ...rest, unanswered: { ...rest.unanswered, [questionId]: failure } };
    }
    case 'stopped': {
      if (!answering) return state;
      const rest = ended(state);
      return answering.replaces ? rest : { ...rest, unanswered: { ...rest.unanswered, [answering.questionId]: 'stopped' } };
    }
    case 'gatePassed':
      return { ...state, gate: undefined };
  }
}

/** Whether the last answer can be asked for again: it is the newest message, with its question right before it. */
export const canAskAgain = (messages: readonly CoachMessage[]) => messages.at(-1)?.role === 'assistant' && messages.at(-2)?.role === 'user';

/** The least messages left for the day that is worth saying. */
export const fewLeft = 10;

/** The day a chat is from. One saved before there was one chat a day has only when it began. */
export const dayOfChat = ({ day, createdAt }: CoachChat) => day ?? dayKeyOf(createdAt);

/** Chats by their day, newest first. A day's own chat comes before any older one from it. */
export function chatsByDay(chats: readonly CoachChat[]): { day: string; chats: CoachChat[] }[] {
  const days = new Map<string, CoachChat[]>();
  for (const chat of chats) days.set(dayOfChat(chat), [...(days.get(dayOfChat(chat)) ?? []), chat]);
  const order = (a: CoachChat, b: CoachChat) => Number(b.day !== undefined) - Number(a.day !== undefined) || b.updatedAt.getTime() - a.updatedAt.getTime();
  return [...days].sort(([a], [b]) => (a < b ? 1 : -1)).map(([day, chats]) => ({ day, chats: chats.sort(order) }));
}
