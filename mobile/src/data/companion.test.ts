import { Refusal, companionOver } from './companion';

function fakeNative() {
  let ask: ((asked: { id: string; name: string; arguments: string }) => void) | undefined;
  const calls: unknown[][] = [];
  const native = {
    showActivity: jest.fn(async (...given: unknown[]) => (calls.push(['show', ...given]), true)),
    endActivity: jest.fn(async (summary: string | null) => void calls.push(['end', summary])),
    writeWidgets: jest.fn(async (snapshot: string | null) => void calls.push(['widgets', snapshot])),
    setQuickActions: jest.fn(async (actions: object[]) => void calls.push(['quickActions', actions])),
    answers: jest.fn(async (names: string[]) => void calls.push(['answers', names])),
    answer: jest.fn(async (...given: unknown[]) => void calls.push(['answer', ...given])),
    addListener: jest.fn((_: 'onAsk', listener: NonNullable<typeof ask>) => {
      ask = listener;
      return { remove: () => undefined };
    }),
  };
  return { native, calls, ask: (name: string, given: object = {}) => ask?.({ id: '1', name, arguments: JSON.stringify(given) }) };
}
const settled = () => new Promise((resolve) => setImmediate(resolve));

describe('the parts of the app outside it', () => {
  it('sends the activity its states in order, a slow one before the next', async () => {
    const { native, calls } = fakeNative();
    let release = () => undefined as void;
    native.showActivity.mockImplementationOnce(() => new Promise((resolve) => (release = () => { calls.push(['show', 'first']); resolve(true); })));
    const companion = companionOver(native);
    const first = companion.showActivity({ sessionId: 's', workoutName: 'Pull', state: { a: 1 } });
    const ending = companion.endActivity({ completedSetsCount: 3, weightUnit: 'kilograms' });
    await settled();
    expect(calls).toEqual([]);
    release();
    expect(await first).toBe(true);
    await ending;
    expect(calls).toEqual([['show', 'first'], ['end', '{"completedSetsCount":3,"weightUnit":"kilograms"}']]);
  });

  it('answers what it is asked, says no in words, and leaves a failure without any', async () => {
    const { native, calls, ask } = fakeNative();
    const failures = jest.spyOn(console, 'error').mockImplementation(() => undefined);
    const companion = companionOver(native);
    const stop = companion.answer({
      workoutsThisWeek: async () => ({ count: 2 }),
      logWeight: async () => { throw new Refusal('Too heavy'); },
      startWorkout: async () => { throw new Error('broken'); },
    });
    const stopMore = companion.answer({ skipRest: async () => undefined });
    expect(calls.splice(0)).toEqual([['answers', ['workoutsThisWeek', 'logWeight', 'startWorkout']], ['answers', ['workoutsThisWeek', 'logWeight', 'startWorkout', 'skipRest']]]);
    for (const name of ['workoutsThisWeek', 'logWeight', 'startWorkout', 'skipRest']) {
      ask(name);
      await settled();
    }
    expect(calls.splice(0)).toEqual([['answer', '1', '{"count":2}', null], ['answer', '1', null, 'Too heavy'], ['answer', '1', null, ''], ['answer', '1', null, null]]);
    stop();
    expect(calls).toEqual([['answers', ['skipRest']]]);
    stopMore();
    failures.mockRestore();
  });
});
