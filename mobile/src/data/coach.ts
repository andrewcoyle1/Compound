import type { Stored } from '@/models/codec';
import { type CoachBlock, coachBlock } from '@/models/social';

import { refusalOf } from './callables';

/** What a question is asked from, so the server starts from the right data and the chat offers the right questions. */
export const coachContextKinds = [
  'today', 'weight_trend', 'exercise', 'session', 'check_in', 'nutrition_day', 'weekly_review', 'mesocycle', 'expenditure', 'muscle_group',
] as const;
export type CoachContextKind = (typeof coachContextKinds)[number];
/** `id` is the exercise, workout, block or muscle it is about, and `date` the day. `title` names it on screen, and isn't sent. */
export type CoachContext = { kind: CoachContextKind; id?: string; date?: string; title?: string };

/** `isAgain` asks the chat's last question once more, for an answer that replaces its last. */
export type CoachQuestion = { chatId: string; message: string; context: CoachContext; isAgain?: boolean };

/** An answer as it arrives. `finished` comes last, with the whole of it, which may have come with no `text` before. */
export type CoachEvent =
  /** It has started to read something, or with `show_block` to draw. */
  | { type: 'reading'; tool: string }
  | { type: 'text'; text: string }
  | { type: 'block'; block: CoachBlock }
  | { type: 'finished'; messageId: string; text: string; remaining: number; blocks: CoachBlock[] };

export type CoachFailure =
  /** The user hasn't agreed to share their data with it, or no longer does. */
  | 'consent'
  | 'premium'
  /** The day's messages are used up. */
  | 'dailyLimit'
  /** Too many in a minute. */
  | 'tooManyAtOnce'
  /** The chat's day has ended. */
  | 'pastDay'
  | 'unavailable'
  | 'failed';

export class CoachRefused extends Error {
  constructor(readonly failure: CoachFailure) {
    super(`The coach didn't answer: ${failure}`);
  }
}

/** The AI coach. It answers in one chat a day, under the day's key, which the server saves. */
export interface Coach {
  /** Streams the answer; fails with `CoachRefused`. */
  ask(question: CoachQuestion): AsyncIterable<CoachEvent>;
}

/** The `coachChat` function: its answer as it is written, or whole. */
export type CoachFunction = {
  stream: (request: object) => Promise<{ stream: AsyncIterable<unknown>; data: Promise<unknown> }>;
  call: (request: object) => Promise<unknown>;
};

function failureOf(error: unknown): CoachFailure {
  const reason = (error as { details?: { reason?: unknown } | null } | undefined)?.details?.reason;
  switch (refusalOf(error)) {
    case 'failed-precondition':
      return reason === 'consent' ? 'consent' : reason === 'past_day' ? 'pastDay' : 'failed';
    case 'permission-denied':
      return reason === 'premium' ? 'premium' : 'failed';
    case 'resource-exhausted':
      return reason === 'burst' ? 'tooManyAtOnce' : 'dailyLimit';
    case undefined:
    case 'unavailable':
    case 'deadline-exceeded':
    case 'internal':
    case 'unknown':
    case 'cancelled':
      return 'unavailable';
    default:
      return 'failed';
  }
}

/** One that can't be read is left out: the answer's text still stands. */
function blockOf(sent: unknown): CoachBlock | undefined {
  try {
    const block = sent as Stored;
    // A chunk spells the date `asOf`, and the saved chat `as_of`.
    return coachBlock.decode({ ...block, as_of: block.as_of ?? block.asOf });
  } catch {
    return undefined;
  }
}
const isBlock = (block: CoachBlock | undefined) => block !== undefined;

function finished(answer: unknown, streamed: CoachBlock[]): CoachEvent {
  const { messageId, text, remainingToday, blocks } = (answer ?? {}) as Record<string, unknown>;
  if (typeof messageId !== 'string' || typeof text !== 'string' || typeof remainingToday !== 'number') throw new Error('coachChat answered something unreadable');
  const whole = Array.isArray(blocks) ? blocks.map(blockOf).filter(isBlock) : [];
  return { type: 'finished', messageId, text, remaining: remainingToday, blocks: whole.length > streamed.length ? whole : streamed };
}

/**
 * `Coach` on the function. When the stream breaks with no reason before anything came, it asks once more for
 * the whole answer: a refusal that arrives before the stream is read loses its reason. Once something has come the answer may be saved already, and asking again would save it twice.
 */
export const coachOn = ({ stream, call }: CoachFunction): Coach => ({
  async *ask({ chatId, message, context: { kind, id, date }, isAgain }) {
    const request = {
      chatId, message, context: { kind, ...(id ? { id } : {}), ...(date ? { date } : {}) },
      /** Which set of blocks this app can draw. */
      ui: 1,
      ...(isAgain ? { regenerate: true } : {}),
    };
    const blocks: CoachBlock[] = [];
    let isAnswering = false;
    try {
      const answer = await stream(request);
      // A refusal also reaches the loop below, which is where it is handled.
      answer.data.catch(() => undefined);
      for await (const chunk of answer.stream) {
        const { text, status, block } = (chunk ?? {}) as { text?: unknown; status?: { tool?: unknown }; block?: unknown };
        isAnswering = true;
        if (typeof text === 'string' && text) yield { type: 'text', text };
        if (typeof status?.tool === 'string') yield { type: 'reading', tool: status.tool };
        const shown = block ? blockOf(block) : undefined;
        if (shown) {
          blocks.push(shown);
          yield { type: 'block', block: shown };
        }
      }
      yield finished(await answer.data, blocks);
      return;
    } catch (error) {
      const refusal = refusalOf(error);
      if (isAnswering || (refusal && refusal !== 'unknown')) throw new CoachRefused(failureOf(error));
    }
    try {
      yield finished(await call(request), []);
    } catch (error) {
      throw new CoachRefused(failureOf(error));
    }
  },
});
