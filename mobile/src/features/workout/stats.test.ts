import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';

import { activeSeconds, personalRecords, recordText, sessionFigures, sessionSetCount, sessionVolumeKg, volumeKg } from './stats';

const at = (day: number, hour = 9, minute = 0) => new Date(2026, 11, day, hour, minute);
const set = (fields: Partial<WorkoutSet>): WorkoutSet =>
  ({ id: 'x', authorId: 'me', index: 0, isWarmup: false, dateCreated: at(1), completedAt: at(1), side: 'both', ...fields }) as WorkoutSet;
const session = (day: number, sets: WorkoutSet[], exercise: Partial<WorkoutExercise> = {}, fields: Partial<WorkoutSession> = {}) =>
  ({
    id: `${day}`, authorId: 'me', name: 'Push', dateCreated: at(day), dateModified: at(day), endedAt: at(day, 10), isRestDay: false, likedByUserIds: [],
    exercises: [{ id: 'e', templateId: 'bench', name: 'Bench Press', trackingMode: 'weightReps', index: 0, sets, ...exercise }],
    ...fields,
  }) as unknown as WorkoutSession;
const oneSided = (fields: Partial<WorkoutSet>) => set({ side: undefined, ...fields });

it('counts both dumbbells, leaves out the machine’s base, and gives assistance no volume', () => {
  expect(volumeKg(oneSided({ weightKg: 100, reps: 5 }))).toBe(500);
  expect(volumeKg(oneSided({ weightKg: 20, reps: 10, loadCount: 2 }))).toBe(400);
  expect(volumeKg(oneSided({ weightKg: 70, machineBaseKg: 20, reps: 10 }))).toBe(500);
  expect(volumeKg(oneSided({ weightKg: -20, reps: 10 }))).toBe(0);
});

it('counts only working sets that were done, and time without the pauses', () => {
  const sets = [oneSided({ weightKg: 100, reps: 5 }), oneSided({ weightKg: 40, reps: 10, isWarmup: true }), oneSided({ weightKg: 100, reps: 5, completedAt: undefined })];
  const one = session(1, sets, {}, { pausedSeconds: 600 });
  expect([sessionSetCount(one), sessionVolumeKg(one), activeSeconds(one)]).toEqual([1, 500, 3000]);
  expect(sessionFigures(one)).toBe('50:00 · 1 set · 500 kg');
  expect(activeSeconds({ ...one, endedAt: undefined })).toBeUndefined();
});

describe('personalRecords', () => {
  const before = session(1, [oneSided({ weightKg: 100, reps: 5 })]);
  const records = (sets: WorkoutSet[], history = [before]) => personalRecords(session(8, sets), history).map((record) => recordText(record, 'kilometers'));

  it('takes more weight, or more reps at the same weight', () => {
    expect(records([oneSided({ weightKg: 102.5, reps: 3 })])).toEqual(['102.5 kg × 3']);
    expect(records([oneSided({ weightKg: 100, reps: 6 })])).toEqual(['100 kg × 6']);
    expect(records([oneSided({ weightKg: 100, reps: 5 })])).toEqual([]);
  });
  it('is none for a first-ever lift, or against work that doesn’t count', () => {
    const heavier = [oneSided({ weightKg: 110, reps: 5 })];
    expect(records(heavier, [])).toEqual([]);
    expect(records(heavier, [{ ...before, deletedAt: at(2) }, { ...before, authorId: 'someone' }, { ...before, id: 'later', dateCreated: at(9) }])).toEqual([]);
  });
});
