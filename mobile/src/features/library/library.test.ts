import { gymProfile } from '@/models/gym';
import type { Exercise } from '@/models/training';
import { sampleLogs } from '@/sample/logs';

import { equipmentName } from './equipment';
import { exerciseLibrary, systemExercises } from './exercises';
import { canPerform, isFiltering, matches, noFilters } from './filters';
import { heaviest, oneRepMaxRecords, performances } from './performances';

const find = (id: string) => systemExercises().find((exercise) => exercise.id === id)!;
const bench = find('system-barbell-bench-press');
const mine: Exercise = { ...bench, id: 'mine', name: 'a press', isSystemExercise: false };

it('puts the user’s copy in place of the app’s, by name', () => {
  const library = exerciseLibrary([mine, { ...bench, name: 'My Bench' }]);
  expect(library).toHaveLength(systemExercises().length + 1);
  expect(library.find(({ id }) => id === bench.id)?.name).toBe('My Bench');
  expect(library.findIndex(({ id }) => id === 'mine')).toBeLessThan(library.findIndex(({ name }) => name === 'My Bench'));
});

it('names all the equipment the app’s exercises use', () => {
  const refs = systemExercises().flatMap(({ equipmentVariations }) => equipmentVariations.flatMap((one) => [...one.resistanceEquipment, ...one.supportEquipment]));
  expect(refs.filter((ref) => !equipmentName(ref, []))).toEqual([]);
  expect(equipmentName({ kind: 'cableMachine', id: 'gone' }, [])).toBeUndefined();
});

it('filters by every choice at once', () => {
  expect(isFiltering(noFilters)).toBe(false);
  expect(matches(noFilters, bench)).toBe(true);
  expect(matches({ ...noFilters, types: ['compoundUpper'], resistance: ['loadableBar'] }, bench)).toBe(true);
  expect(matches({ ...noFilters, types: ['compoundUpper'], resistance: ['cableMachine'] }, bench)).toBe(false);
  expect(matches({ ...noFilters, stability: bench.stability + 1 }, bench)).toBe(false);
  expect([matches({ ...noFilters, library: 'mine' }, bench), matches({ ...noFilters, library: 'mine' }, mine)]).toEqual([false, true]);
});

it('takes a gym that has everything one variation needs', () => {
  const empty = gymProfile.decode({ id: 'g', author_id: 'me', loadable_bars: [], support_equipment: [] });
  expect(canPerform(bench, empty)).toBe(false);
  expect(canPerform({ ...bench, equipmentVariations: [] }, empty)).toBe(true);
  const on = <T extends { isActive: boolean }>(items: T[]) => items.map((one) => ({ ...one, isActive: true }));
  expect(canPerform(bench, { ...empty, loadableBars: on(empty.loadableBars), supportEquipment: on(empty.supportEquipment) })).toBe(true);
});

it('reads an exercise’s history, newest first, with its records', () => {
  const now = new Date(2026, 11, 26, 18, 30);
  const { sessions } = sampleLogs(now).logs;
  const all = performances(sessions, 'system-barbell-squat');
  expect(all[0]).toMatchObject({ workoutName: 'Leg Day A', sets: 3, reps: 17, heaviestKg: 110, repsAtHeaviest: 6 });
  expect(all[0]!.volumeKg).toBe(110 * 17);
  expect(heaviest(all)?.heaviestKg).toBe(110);
  const records = oneRepMaxRecords(all);
  expect(records.at(-1)).toBe(all.at(-1));
  expect(records.map(({ oneRepMaxKg }) => oneRepMaxKg)).toEqual([...new Set(records.map(({ oneRepMaxKg }) => oneRepMaxKg))].sort((a, b) => b - a));
  expect(performances(sessions.map((one) => ({ ...one, deletedAt: now })), 'system-barbell-squat')).toEqual([]);
});
