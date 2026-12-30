import { requireOptionalNativeModule } from 'expo';

import { reportError } from './store';

/** What the app is asked from outside it: by a button on the Live Activity, or by Siri and Shortcuts (targets/app). */
export type Question =
  | 'completeSet' | 'correctReps' | 'addRest' | 'skipRest' | 'completeWorkout'
  | 'quickAction'
  | 'workouts' | 'startWorkout' | 'logWeight' | 'workoutsThisWeek' | 'todaysWorkout' | 'browseRecipes';
export type Answers = Partial<Record<Question, (given: Record<string, unknown>) => Promise<object | void>>>;

/** An answer that is a no, in words Siri says. */
export class Refusal extends Error {}

/** `state` has the names `WorkoutActivityAttributes.ContentState` has, its dates in seconds since 1970. */
export type Activity = { sessionId: string; workoutName: string; state: object };
export type ActivitySummary = { durationSeconds?: number; completedSetsCount: number; volumeKg?: number; weightUnit: 'kilograms' | 'pounds' };

/** One of the actions a long press on the app's icon offers. Choosing it asks `quickAction` with its `type`. */
export type QuickAction = { type: string; title: string; symbol: string };

/** The parts of the app that are outside it: the Live Activity, the Home Screen widgets, the icon's quick actions and Siri. */
export interface Companion {
  /** Starts the workout's activity or updates it, and answers whether it is showing. An alert lights the screen up. */
  showActivity(activity: Activity, alert?: { title: string; body: string }): Promise<boolean>;
  /** Takes it down: at once, or with a summary after showing that for a while. */
  endActivity(summary?: ActivitySummary): Promise<void>;
  /** What the widgets show (`WidgetSnapshot.swift`), or nothing once nobody is signed in. */
  writeWidgets(snapshot: object | undefined): Promise<void>;
  /** What a long press on the app's icon offers, in this order. */
  offerQuickActions(actions: QuickAction[]): Promise<void>;
  /** Answers these until stopped. A question asked before anyone answers it waits a little. */
  answer(answers: Answers): () => void;
}

type NativeCompanion = {
  showActivity(sessionId: string, workoutName: string, state: string, title: string | null, body: string | null): Promise<boolean>;
  endActivity(summary: string | null): Promise<void>;
  writeWidgets(snapshot: string | null): Promise<void>;
  setQuickActions(actions: QuickAction[]): Promise<void>;
  answers(names: string[]): Promise<void>;
  answer(id: string, json: string | null, refusal: string | null): Promise<void>;
  addListener(event: 'onAsk', listener: (asked: { id: string; name: string; arguments: string }) => void): { remove(): void };
};

export function companionOver(native: NativeCompanion): Companion {
  // One at a time, or an older state could land after a newer one.
  let last: Promise<unknown> = Promise.resolve();
  const inTurn = <T>(work: () => Promise<T>): Promise<T> => {
    const next = last.then(work);
    last = next.catch(() => undefined);
    return next;
  };

  const answering: Answers[] = [];
  const answerTo = (name: string) => answering.findLast((answers) => Object.hasOwn(answers, name))?.[name as Question];
  const failed = (error: unknown) => reportError('Could not answer from outside the app', error);
  const tell = () => void native.answers([...new Set(answering.flatMap((answers) => Object.keys(answers)))]).catch(failed);
  let listening: { remove(): void } | undefined;

  return {
    showActivity: ({ sessionId, workoutName, state }, alert) =>
      inTurn(() => native.showActivity(sessionId, workoutName, JSON.stringify(state), alert?.title ?? null, alert?.body ?? null)),
    endActivity: (summary) => inTurn(() => native.endActivity(summary ? JSON.stringify(summary) : null)),
    writeWidgets: (snapshot) => native.writeWidgets(snapshot ? JSON.stringify(snapshot) : null),
    offerQuickActions: (actions) => native.setQuickActions(actions),
    answer(answers) {
      listening ??= native.addListener('onAsk', ({ id, name, arguments: given }) => {
        const answer = async () => {
          const found = answerTo(name);
          if (!found) throw new Refusal('');
          return found(JSON.parse(given) as Record<string, unknown>);
        };
        answer()
          .then((result) => native.answer(id, result ? JSON.stringify(result) : null, null))
          .catch((error: unknown) => {
            if (!(error instanceof Refusal)) failed(error);
            return native.answer(id, null, error instanceof Refusal ? error.message : '');
          })
          .catch(failed);
      });
      answering.push(answers);
      tell();
      return () => {
        answering.splice(answering.indexOf(answers), 1);
        tell();
      };
    },
  };
}

/** Shows nothing and is asked nothing. */
export const noCompanion: Companion = {
  showActivity: async () => false,
  endActivity: async () => undefined,
  writeWidgets: async () => undefined,
  offerQuickActions: async () => undefined,
  answer: () => () => undefined,
};

/** This phone's. Only an iPhone or iPad has one. */
export function deviceCompanion(): Companion {
  const native = requireOptionalNativeModule<NativeCompanion>('CompoundCompanion');
  return native ? companionOver(native) : noCompanion;
}
