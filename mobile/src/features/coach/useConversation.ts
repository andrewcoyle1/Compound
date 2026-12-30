import { useCallback, useEffect, useReducer, useRef } from 'react';
import { AccessibilityInfo } from 'react-native';

import { track } from '@/data/analytics';
import { type CoachContext, CoachRefused } from '@/data/coach';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { dayKeyOf } from '@/day';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import type { CoachMessage } from '@/models/social';

import { canAskAgain, fewLeft, messagesOf, opened, reduceConversation } from './conversation';
import { plainText } from './markdown';

/** What was left of a user's messages after their last answer. It is of its day only. */
let lastLeft: { uid: string; day: string; count: number } | undefined;

const none: readonly CoachMessage[] = [];

/** Today's chat, or an earlier one, which can only be read. */
export function useConversation(context: CoachContext, chatId?: string) {
  const { uid } = useUserData();
  const { coach } = useSession();
  const [state, dispatch] = useReducer(reduceConversation, chatId ?? dayKeyOf(new Date()), opened);
  const live = useLive(sources.coachChat(uid, state.chatId));
  const chat = valueOf(live);
  const saved = chat?.messages ?? none;
  const messages = messagesOf(state, saved);
  const today = dayKeyOf(new Date());
  // Decided on opening: a chat left open past midnight finds out from the server, which knows the user's day.
  const isReadOnly = useRef(chatId !== undefined && chatId !== today).current;
  const run = useRef(0);
  const gatePassed = useCallback(() => dispatch({ type: 'gatePassed' }), []);

  const answer = async (question: CoachMessage, isAgain: boolean) => {
    const current = run.current;
    track('CoachView_Send_Start', { context: context.kind, regenerate: isAgain });
    const failed = (error?: unknown) => {
      const failure = error instanceof CoachRefused ? error.failure : 'unavailable';
      if (failure === 'dailyLimit') lastLeft = { uid, day: dayKeyOf(new Date()), count: 0 };
      dispatch({ type: 'failed', run: current, failure, today: dayKeyOf(new Date()) });
    };
    try {
      for await (const event of coach.ask({ chatId: state.chatId, message: question.text, context, isAgain })) {
        if (event.type === 'finished') {
          lastLeft = { uid, day: dayKeyOf(new Date()), count: event.remaining };
          if (run.current === current) AccessibilityInfo.announceForAccessibility(t('coachCoachSaid', { text: plainText(event.text) }));
        }
        dispatch({ type: 'answered', run: current, event, now: new Date() });
        if (run.current !== current) return;
      }
      track('CoachView_Send_Success');
      // Ignored after an answer.
      failed();
    } catch (error) {
      reportError('The coach did not answer', error);
      failed(error);
    }
  };

  const ask = (text: string, retries?: string) => {
    const message = text.trim();
    if (!message || state.answering || isReadOnly) return false;
    const question: CoachMessage = { id: newId(), role: 'user', text: message, createdAt: new Date() };
    run.current += 1;
    dispatch({ type: 'asked', run: run.current, question, saved, retries });
    void answer(question, false);
    return true;
  };
  const stop = () => {
    track('CoachView_Stop_Press', { context: context.kind });
    run.current += 1;
    dispatch({ type: 'stopped' });
  };
  // A closed screen lets go of its answer, which the saved chat will have.
  useEffect(
    () => () => {
      run.current += 1;
    },
    [],
  );

  const showsAskAgain = !isReadOnly && !state.answering && canAskAgain(messages);
  return {
    ...state,
    chat, messages, isReadOnly,
    status: live.status,
    /** Once few enough are left to say so. */
    messagesLeft: lastLeft && lastLeft.uid === uid && lastLeft.day === today && lastLeft.count <= fewLeft ? lastLeft.count : undefined,
    /** Whether it was asked: one at a time. */
    ask,
    retry: (question: CoachMessage) => ask(question.text, question.id),
    /** Asks for another answer in place of the last; undefined when there is none to replace. */
    askAgain: showsAskAgain
      ? () => {
          const [question, replaced] = messages.slice(-2) as [CoachMessage, CoachMessage];
          run.current += 1;
          dispatch({ type: 'askedAgain', run: run.current, question, answerId: replaced.id, saved });
          void answer(question, true);
        }
      : undefined,
    stop,
    gatePassed,
  };
}
