import { type CoachEvent, type CoachFunction, CoachRefused, coachOn } from './coach';

const question = { chatId: '2026-12-27', message: 'How?', context: { kind: 'exercise', id: 'bench', title: 'Bench' } } as const;
const answer = { chatId: '2026-12-27', messageId: 'a', text: 'Well.', remainingToday: 12 };
const block = { surfaceId: 's', kind: 'stat_row', asOf: '2026-12-27', fallback: 'Words', messages: [] };
const refusal = (code: string, reason?: string) => Object.assign(new Error(code), { code, details: reason ? { reason } : null });

const streaming = (chunks: unknown[], end: { data?: unknown; error?: unknown } = { data: answer }): CoachFunction['stream'] => async () => {
  const data = end.error ? Promise.reject(end.error) : Promise.resolve(end.data);
  data.catch(() => undefined);
  return {
    data,
    stream: (async function* () {
      yield* chunks;
      if (end.error) throw end.error;
    })(),
  };
};

async function heard(call: CoachFunction, asked: Parameters<ReturnType<typeof coachOn>['ask']>[0] = question) {
  const events: CoachEvent[] = [];
  try {
    for await (const event of coachOn(call).ask(asked)) events.push(event);
  } catch (error) {
    return { events, failure: (error as CoachRefused).failure };
  }
  return { events };
}

it('sends what the question is about, but not its title', async () => {
  const stream = jest.fn(streaming([]));
  await heard({ stream, call: jest.fn() });
  expect(stream).toHaveBeenCalledWith({ chatId: '2026-12-27', message: 'How?', context: { kind: 'exercise', id: 'bench' }, ui: 1 });
  await heard({ stream, call: jest.fn() }, { ...question, isAgain: true });
  expect(stream).toHaveBeenLastCalledWith(expect.objectContaining({ regenerate: true }));
});

it('streams the answer, leaving out a block it can’t read', async () => {
  const { events } = await heard({
    stream: streaming([{ text: '', status: { tool: 'get_steps' } }, { text: 'Well.' }, { text: '', block }, { text: '', block: { kind: 'odd' } }]),
    call: jest.fn(),
  });
  const drawn = { surfaceId: 's', kind: 'stat_row', asOf: '2026-12-27', fallback: 'Words', messages: [] };
  expect(events).toEqual([
    { type: 'reading', tool: 'get_steps' }, { type: 'text', text: 'Well.' }, { type: 'block', block: drawn },
    { type: 'finished', messageId: 'a', text: 'Well.', remaining: 12, blocks: [drawn] },
  ]);
});

it('asks once more, whole, when the stream breaks with no reason before anything came', async () => {
  const { asOf, ...rest } = block;
  const call = jest.fn(async () => ({ ...answer, blocks: [{ ...rest, as_of: asOf }] }));
  const { events } = await heard({ stream: streaming([], { error: refusal('unknown') }), call });
  expect(call).toHaveBeenCalledTimes(1);
  expect(events).toEqual([expect.objectContaining({ type: 'finished', blocks: [expect.objectContaining({ asOf })] })]);
});

it('never asks twice once an answer has begun', async () => {
  const call = jest.fn();
  expect(await heard({ stream: streaming([{ text: 'We' }], { error: refusal('unknown') }), call })).toMatchObject({ failure: 'unavailable' });
  expect(call).not.toHaveBeenCalled();
});

it.each([
  ['failed-precondition', 'consent', 'consent'],
  ['failed-precondition', 'past_day', 'pastDay'],
  ['failed-precondition', undefined, 'failed'],
  ['permission-denied', 'premium', 'premium'],
  ['resource-exhausted', 'burst', 'tooManyAtOnce'],
  ['resource-exhausted', undefined, 'dailyLimit'],
  ['deadline-exceeded', undefined, 'unavailable'],
  ['invalid-argument', undefined, 'failed'],
])('takes %s (%s) as %s', async (code, reason, failure) => {
  const call = jest.fn();
  expect(await heard({ stream: streaming([], { error: refusal(code, reason) }), call })).toEqual({ events: [], failure });
  expect(call).not.toHaveBeenCalled();
});
