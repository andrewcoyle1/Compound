import type { WorkoutSet } from '@/models/training';

import { rulesSet, storedSet } from './rules';

const now = new Date('2026-12-30T10:00:00Z');
const set: WorkoutSet = { id: 'a', authorId: 'me', index: 1, reps: 10, level: 7, isWarmup: false, dateCreated: now };

test("a set's level, which the rules don't have, is kept on the way back", () => {
  expect(storedSet(rulesSet(set), set, now).level).toBe(7);
  expect(storedSet(rulesSet(set), undefined, now).level).toBeUndefined();
});
