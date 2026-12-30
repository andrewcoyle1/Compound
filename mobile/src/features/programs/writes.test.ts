import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import { prebuiltMesocycles } from '@/features/library/prebuilt';
import { type Macrocycle, type Mesocycle, type WorkoutSession, type WorkoutTemplate, macrocycle as macrocycleModel, mesocycle as mesocycleModel } from '@/models/training';
import type { User } from '@/models/user';

import { type Slot, progress, runFor } from './schedule';
import { type Program, activating, deletingMesocycle, freeName, repeating, savingCopy, skipping, startingPrebuilt, tickingRest } from './writes';

const uid = 'me';
const now = new Date(2026, 11, 26, 19);
const day = (days: number) => new Date(2026, 11, 26 + days, 9);
const dates = { dateCreated: day(-9), dateModified: day(-9) };
const [exercise] = prebuiltMesocycles()[0]!.workoutTemplates.flatMap(({ exercises }) => exercises);
const plan = (workoutId: string, isRest = false): WorkoutTemplate => ({ workoutId, authorId: uid, name: workoutId, exercises: isRest ? [] : [exercise!], ...dates });
const block: Mesocycle = {
  id: 'block', authorId: uid, name: 'Block', icon: 'dumbbell', colour: '#FF9500', numMicrocycles: 1, deload: 'none', periodisation: false, ...dates,
  workoutTemplates: [plan('push'), plan('rest', true), plan('pull')],
};
const running: Macrocycle = {
  id: 'macro', authorId: uid, name: 'Macro', mesocycleIds: ['block', 'next'], status: 'active', mesocycleIndex: 0, mesocycleStartedAt: day(-9), startMicrocycleIndex: 0,
  skips: [], iteration: 1, ...dates,
};
const session = (id: string, workoutTemplateId: string, date: Date, isRestDay = false): WorkoutSession => ({
  id, authorId: uid, name: workoutTemplateId, workoutTemplateId, mesocycleId: 'block', dateCreated: date, dateModified: date, endedAt: date, exercises: [], isRestDay,
  likedByUserIds: [],
});
const program = (over: Partial<Program> = {}): Program => {
  let made = 0;
  return {
    profile: { userId: uid, submittedActiveMesocycleId: 'block' } as User, sessions: [], mesocycles: [block], macrocycles: [running], now, newId: () => `new-${++made}`, ...over,
  };
};
const slotOf = (position: number, over: Partial<Slot> = {}): Slot => ({ cycleIndex: 0, position, dayPlan: block.workoutTemplates[position]!, status: 'open', ...over });

describe('starting a mesocycle that comes with the app', () => {
  const [prebuilt] = prebuiltMesocycles();
  const changes = startingPrebuilt(prebuilt!, program({ macrocycles: [running, { ...running, id: 'old', status: 'ended' }] }));

  it('follows the user’s own copy and ends what was followed', () => {
    expect(changes.map(({ path }) => path)).toEqual(['users/me/mesocycles/new-1', 'users/me/macrocycles/macro', expect.stringMatching(/^users\/me\/macrocycles\/new-/), 'users/me']);
    expect(changes[1]?.stored).toMatchObject({ status: 'ended', date_modified: now });
    expect(changes[2]?.stored).toMatchObject({ status: 'active', mesocycle_ids: ['new-1'], mesocycle_started_at: now, mesocycle_index: 0, iteration: 1 });
    expect(changes[3]?.stored).toEqual({ submitted_active_mesocycle_id: 'new-1' });
  });

  it('shares no id with the original', () => {
    const copy = mesocycleModel.decode(changes[0]!.stored!);
    expect(copy).toMatchObject({ authorId: uid, name: prebuilt!.name, numMicrocycles: prebuilt!.numMicrocycles });
    const ids = ({ workoutTemplates }: Mesocycle) => workoutTemplates.flatMap(({ workoutId, exercises }) => [workoutId, ...exercises.map(({ id }) => id)]);
    const originals = new Set(ids(prebuilt!));
    expect(ids(copy)).toHaveLength(new Set(ids(copy)).size);
    expect(ids(copy).some((id) => originals.has(id))).toBe(false);
    expect(copy.workoutTemplates.map(({ exercises }) => exercises.map((one) => one.exercise.id))).toEqual(
      prebuilt!.workoutTemplates.map(({ exercises }) => exercises.map((one) => one.exercise.id)),
    );
  });
});

describe('skipping', () => {
  it('records the slot in the macrocycle', () => {
    const [change, ...rest] = skipping(slotOf(0), block, program());
    expect(rest).toEqual([]);
    const saved = macrocycleModel.decode(change!.stored!);
    expect(saved.skips).toEqual([{ mesocycleIndex: 0, cycleIndex: 0, position: 0, templateId: 'push', date: now }]);
    expect(progress(runFor(block, saved, []), [], now).next?.position).toBe(2);
  });

  it('moves on after the last workout', () => {
    const changes = skipping(slotOf(2), block, program({ sessions: [session('done', 'push', day(-1))] }));
    expect(changes).toMatchObject([
      { path: 'users/me/macrocycles/macro', stored: { mesocycle_index: 1, start_microcycle_index: removed, skips: [{ position: 2 }] } },
      { path: 'users/me', stored: { submitted_active_mesocycle_id: 'next' } },
    ]);
  });

  it('gives a mesocycle no macrocycle follows one of its own', () => {
    const other = { ...running, mesocycleIds: ['elsewhere'] };
    const [ended, made] = skipping(slotOf(0), block, program({ macrocycles: [other] }));
    expect(ended).toMatchObject({ path: 'users/me/macrocycles/macro', stored: { status: 'ended' } });
    expect(made).toMatchObject({ path: 'users/me/macrocycles/new-1', stored: { mesocycle_ids: ['block'], status: 'active', skips: [{ position: 0 }] } });
  });
});

describe('a rest day', () => {
  it('is ticked as taken now, moving one put down for later', () => {
    expect(tickingRest(slotOf(1), 'block', program())).toMatchObject([
      { path: 'users/me/workout_sessions/new-1', stored: { is_rest_day: true, workout_template_id: 'rest', mesocycle_id: 'block', ended_at: now } },
    ]);
    const later = program({ sessions: [session('later', 'rest', day(1), true)] });
    expect(tickingRest(slotOf(1), 'block', later)).toMatchObject([{ path: 'users/me/workout_sessions/later', stored: { date_created: now } }]);
  });

  it('is unticked by deleting its session', () => {
    expect(tickingRest(slotOf(1, { status: 'done', completedSessionId: 'taken' }), 'block', program())).toEqual([{ path: 'users/me/workout_sessions/taken' }]);
  });
});

it('repeats a macrocycle from its first mesocycle', () => {
  const finished: Macrocycle = { ...running, status: 'completed', mesocycleIndex: 1, skips: [{ mesocycleIndex: 0, cycleIndex: 0, position: 0, templateId: 'push', date: day(-2) }] };
  expect(repeating(finished, program())).toMatchObject([
    { stored: { status: 'active', iteration: 2, mesocycle_index: 0, mesocycle_started_at: now, skips: [], start_microcycle_index: removed } },
    { path: 'users/me', stored: { submitted_active_mesocycle_id: 'block' } },
  ]);
  expect(repeating({ ...finished, mesocycleIds: [] }, program())).toEqual([]);
});

it('deletes a mesocycle', async () => {
  const store = memoryStore({ 'users/me/mesocycles/block': mesocycleModel.encode(block) });
  await applyChanges(store, deletingMesocycle(block, uid));
  await expect(store.readFromServer('users/me/mesocycles/block')).resolves.toBeUndefined();
});

it('copies a day under a name no workout has', () => {
  const copyName = (name: string) => `${name} (copy)`;
  expect(freeName('Push', [], copyName)).toBe('Push');
  expect(freeName('Push', [plan('push'), plan('PUSH (copy)')], copyName)).toBe('Push (copy) (copy)');
  expect(savingCopy(plan('push'), 'Push', { uid, now, newId: () => 'copy' })).toMatchObject([
    { path: 'users/me/workout_templates/copy', stored: { workout_id: 'copy', name: 'Push', author_id: uid, date_created: now } },
  ]);
});

describe('activating a mesocycle', () => {
  const stored = async (over: Partial<Program>, laidOut = block) => {
    const store = memoryStore();
    await applyChanges(store, activating(laidOut, program(over)));
    return store.documents;
  };

  test('saves it, ends the macrocycle followed and starts one of its own', async () => {
    const documents = await stored({}, { ...block, id: 'other', name: ' Other ' });
    expect(mesocycleModel.decode(documents.get('users/me/mesocycles/other')!)).toMatchObject({ name: 'Other', dateModified: now });
    expect(macrocycleModel.decode(documents.get('users/me/macrocycles/macro')!).status).toBe('ended');
    expect(macrocycleModel.decode(documents.get('users/me/macrocycles/new-1')!)).toMatchObject({ name: 'Other', mesocycleIds: ['other'], status: 'active', mesocycleStartedAt: now });
    expect([...documents.values()]).toContainEqual({ submitted_active_mesocycle_id: 'other' });
  });

  test('keeps the progress of the one under way', async () => {
    const documents = await stored({});
    expect([...documents.keys()].some((path) => path.includes('macrocycles'))).toBe(false);
  });
});
