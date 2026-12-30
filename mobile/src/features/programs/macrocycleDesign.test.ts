import type { Macrocycle, Mesocycle } from '@/models/training';
import type { User } from '@/models/user';
import { removed } from '@/data/store';

import { moved } from '@/features/nutrition/createRecipe';
import { type MacrocycleDraft, adding, canSave, draftOf, isChanged, laidOut, startOf } from './macrocycleDesign';
import { type Program, deletingMacrocycle, savingMacrocycle, startingMacrocycle } from './writes';

const uid = 'me';
const now = new Date(2026, 11, 26, 19);
const before = new Date(2026, 11, 1);
const mesocycle = (id: string, numMicrocycles: number) => ({ id, name: id.toUpperCase(), numMicrocycles }) as Mesocycle;
const mesocycles = [mesocycle('build', 6), mesocycle('peak', 3), mesocycle('rest', 1)];
const skip = (mesocycleIndex: number) => ({ mesocycleIndex, cycleIndex: 2, position: 1, templateId: 'push', date: before });
/** Built, peaking, then building again, from the second microcycle of the peak. */
const running: Macrocycle = {
  id: 'macro', authorId: uid, name: 'Winter', mesocycleIds: ['build', 'peak', 'build'], status: 'active', mesocycleIndex: 1, mesocycleStartedAt: before, startMicrocycleIndex: 1,
  skips: [skip(0), skip(1)], iteration: 1, dateCreated: before, dateModified: before,
};
const program: Program = {
  profile: { userId: uid, submittedActiveMesocycleId: 'peak' } as User, sessions: [], mesocycles, macrocycles: [running, { ...running, id: 'done', status: 'completed' }], now,
  newId: () => 'new',
};
const opened = draftOf(running, mesocycles);
const move = (draft: MacrocycleDraft, from: number, to: number) => ({ ...draft, entries: moved(draft.entries, [from], to) });
const without = (draft: MacrocycleDraft, index: number) => ({ ...draft, entries: draft.entries.filter((_, i) => i !== index) });

describe('laying out a macrocycle', () => {
  it('names one after its first mesocycle, and needs both', () => {
    const empty = draftOf(undefined, mesocycles);
    expect(canSave(empty)).toBe(false);
    const one = adding(empty, mesocycles[0]!, 'a');
    expect(one).toMatchObject({ name: 'BUILD', entries: [{ key: 'a', mesocycleId: 'build' }] });
    expect(adding(one, mesocycles[1]!, 'b').name).toBe('BUILD');
    expect(canSave(one)).toBe(true);
    expect(canSave({ ...one, name: ' ' })).toBe(false);
    expect(laidOut({ ...one, name: ' Winter ' }, undefined, program)).toMatchObject({ id: 'new', authorId: uid, name: 'Winter', mesocycleIds: ['build'], status: 'notStarted', iteration: 1 });
  });

  it('leaves out a mesocycle deleted since', () => {
    expect(draftOf(running, mesocycles.slice(1)).entries).toEqual([{ key: 'opened-1', mesocycleId: 'peak', from: 1 }]);
  });

  it('has nothing to save when only the start was chosen, or it was moved back', () => {
    expect(isChanged({ ...opened, startKey: 'opened-2', startMicrocycle: 3 }, opened)).toBe(false);
    expect(isChanged(move(opened, 0, 2), opened)).toBe(true);
    expect(isChanged(move(move(opened, 0, 2), 1, 0), opened)).toBe(false);
  });

  it('keeps the start on its mesocycle as they move, within its microcycles', () => {
    const chosen = { ...opened, startKey: 'opened-0', startMicrocycle: 5 };
    expect(startOf(chosen, mesocycles)).toEqual({ index: 0, microcycles: 6, microcycle: 5 });
    expect(startOf(move(chosen, 0, 2), mesocycles)).toEqual({ index: 1, microcycles: 6, microcycle: 5 });
    expect(startOf(without({ ...chosen, startKey: 'opened-0' }, 0), mesocycles)).toEqual({ index: 0, microcycles: 3, microcycle: 2 });
  });
});

describe('changing one that is followed', () => {
  it('stays on the mesocycle being done, with what was skipped in it', () => {
    expect(laidOut(move(opened, 1, 0), running, program)).toMatchObject({
      mesocycleIds: ['peak', 'build', 'build'], mesocycleIndex: 0, mesocycleStartedAt: before, startMicrocycleIndex: 1, skips: [skip(1), skip(0)],
    });
  });

  it('stays on the second of two that are the same', () => {
    const again = { ...running, mesocycleIndex: 2 };
    expect(laidOut(adding(draftOf(again, mesocycles), mesocycles[2]!, 'x'), again, program)).toMatchObject({ mesocycleIndex: 2, mesocycleStartedAt: before });
  });

  it('starts the next afresh, and follows it, when the one being done is taken out', () => {
    const edited = laidOut(without(opened, 1), running, program);
    expect(edited).toMatchObject({ mesocycleIds: ['build', 'build'], mesocycleIndex: 1, mesocycleStartedAt: now, startMicrocycleIndex: undefined, skips: [skip(0)] });
    expect(savingMacrocycle(edited, program)).toMatchObject([
      { path: 'users/me/macrocycles/macro', stored: { mesocycle_index: 1, start_microcycle_index: removed } },
      { path: 'users/me', stored: { submitted_active_mesocycle_id: 'build' } },
    ]);
  });

  it('leaves the profile alone when the mesocycle followed is the same, or none is', () => {
    expect(savingMacrocycle(laidOut(move(opened, 1, 0), running, program), program)).toHaveLength(1);
    expect(savingMacrocycle(laidOut(without(opened, 1), { ...running, status: 'ended' }, program), program)).toHaveLength(1);
  });
});

it('starts from the point chosen, and ends the others', () => {
  const saved = { ...running, id: 'spring', status: 'ended' as const, iteration: 2 };
  const changes = startingMacrocycle(laidOut(opened, saved, program), { mesocycle: 2, microcycle: 4 }, program);
  expect(changes.map(({ path }) => path)).toEqual(['users/me/macrocycles/macro', 'users/me/macrocycles/done', 'users/me/macrocycles/spring', 'users/me']);
  expect(changes[0]!.stored).toMatchObject({ status: 'ended' });
  expect(changes[2]!.stored).toMatchObject({ status: 'active', iteration: 3, mesocycle_index: 2, start_microcycle_index: 4, skips: [], mesocycle_started_at: now });
  expect(changes[3]!.stored).toEqual({ submitted_active_mesocycle_id: 'build' });
  expect(startingMacrocycle({ ...saved, mesocycleIds: [] }, { mesocycle: 0, microcycle: 0 }, program)).toEqual([]);
});

it('deletes only itself', () => {
  expect(deletingMacrocycle(running, uid)).toEqual([{ path: 'users/me/macrocycles/macro' }]);
});
