import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { sampleMesocycle } from '@/sample/documents';
import { share as shareModel } from '@/models/social';
import { workoutTemplate } from '@/models/training';

import { accepting, declining, sending } from './sharing';

const now = new Date(2026, 11, 27, 9);
const ids = () => {
  let next = 0;
  return () => `id-${(next += 1)}`;
};
const me = { userId: 'me', firstName: 'Alice', lastName: 'Cooper', didCompleteOnboarding: true };

/** The sample push day, its first exercise one the sender made, and an alternative of its second. */
const plan = (() => {
  const day = sampleMesocycle(now).workoutTemplates[0]!;
  const [first, second, ...rest] = day.exercises;
  const custom = { ...first!, exercise: { ...first!.exercise, id: 'theirs', authorId: 'ann', isSystemExercise: false } };
  return { ...day, gymProfileId: 'their-gym', exercises: [custom, { ...second!, substituteExerciseIds: ['theirs', 'other'] }, ...rest] };
})();

it('sends each friend a share they can open from their notifications', async () => {
  const store = memoryStore({});
  await applyChanges(store, sending({ kind: 'template', payload: plan }, ['ann', 'bob'], { me, now, newId: ids() }));
  const sent = shareModel.decode((await store.readFromServer('shares/id-2'))!);
  expect(sent).toMatchObject({ id: 'id-2', fromUserId: 'me', toUserId: 'bob', kind: 'template', status: 'pending' });
  expect(await store.readFromServer('users/bob/notifications/share_id-2')).toMatchObject({ type: 'share', actor_name: 'Alice Cooper', comment_text: plan.name, share_id: 'id-2' });
});

const share = { id: 's', fromUserId: 'ann', toUserId: 'me', dateCreated: now, status: 'pending' as const };

it('keeps a copy of a workout, with the exercises only the sender has', async () => {
  const store = memoryStore({ 'shares/s': shareModel.encode({ ...share, kind: 'template', payload: plan }) });
  const changes = accepting({ ...share, kind: 'template', payload: plan }, [], { uid: 'me', now, newId: ids() });
  await applyChanges(store, changes);
  const kept = workoutTemplate.decode(changes[1]!.stored!);
  expect(kept).toMatchObject({ workoutId: 'id-2', authorId: 'me', name: plan.name });
  expect(kept.gymProfileId).toBeUndefined();
  expect(kept.exercises[0]!.exercise).toMatchObject({ id: 'id-1', authorId: 'me' });
  expect(kept.exercises[1]!.substituteExerciseIds).toEqual(['id-1', 'other']);
  expect(kept.exercises[1]!.exercise.id).toBe(plan.exercises[1]!.exercise.id);
  expect((await store.readFromServer('shares/s'))!.status).toBe('accepted');
});

it('copies an exercise used on two days once, and none the user has', () => {
  const block = { ...sampleMesocycle(now), workoutTemplates: [plan, { ...plan, workoutId: 'second' }] };
  const added = (library: Parameters<typeof accepting>[1]) => accepting({ ...share, kind: 'mesocycle', payload: block }, library, { uid: 'me', now, newId: ids() }).length;
  expect(added([])).toBe(3);
  expect(added([plan.exercises[0]!.exercise])).toBe(2);
});

it('declines without keeping anything', () => {
  expect(declining({ ...share, kind: 'template', payload: plan })).toEqual({ path: 'shares/s', stored: { status: 'dismissed' }, isUpdate: true });
});
