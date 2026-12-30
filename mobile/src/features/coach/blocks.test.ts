import stored from '@contracts/firestore/coach_chat/with-blocks.json';

import type { CoachBlock } from '@/models/social';

import { drawingOf } from './blocks';

const surface = (component: object, value: object = {}, surfaceId = 's'): CoachBlock => ({
  surfaceId: 's', kind: 'test', asOf: '2026-12-27', fallback: 'In words',
  messages: [
    { version: 'v0.9', createSurface: { surfaceId: 's', catalogId: 'compound.coach.v1' } },
    { version: 'v0.9', updateComponents: { surfaceId, components: [{ id: 'root', ...component }] } },
    { version: 'v0.9', updateDataModel: { surfaceId: 's', path: '/', value } },
  ],
});

it('reads every block of the contract', () => {
  const blocks = stored.messages.flatMap((message) => ('blocks' in message ? message.blocks! : []));
  expect(blocks.length).toBeGreaterThan(0);
  const drawings = blocks.map(({ as_of: asOf, ...block }) => drawingOf({ ...block, asOf } as unknown as CoachBlock));
  expect(drawings).not.toContain(undefined);
  expect(drawings[0]).toMatchObject({ kind: 'trend', metric: 'weight', unit: 'kg' });
  expect(drawings[0]).toHaveProperty('points.0', { day: '2026-09-29', value: 80.5 });
});

it('reads values in place as well as from the data', () => {
  expect(drawingOf(surface({ component: 'FollowUps', questions: ['Why?'] }))).toEqual({ kind: 'followUps', questions: ['Why?'] });
  expect(drawingOf(surface({ component: 'TargetBars', day: 'today', rows: { path: '/a~1b/0' } }, { 'a/b': [[{ nutrient: 'fat', value: null, target: 70, unit: 'g' }]] }))).toEqual({
    kind: 'targets', day: undefined, rows: [{ nutrient: 'fat', value: undefined, target: 70, unit: 'g' }],
  });
});

it('takes an empty trend for none', () => {
  expect(drawingOf(surface({ component: 'TrendChart', metric: 'steps', points: [], trend: [], unit: 'steps' }))).toHaveProperty('trend', undefined);
});

it('names the exercise of an estimated 1RM', () => {
  expect(drawingOf(surface({ component: 'StatRow', stats: [{ key: 'exercise_e1rm:bench:flat', value: 101, unit: 'kg', exerciseName: 'Bench' }] }))).toEqual({
    kind: 'stats', stats: [{ key: 'exercise_e1rm', value: 101, unit: 'kg', exerciseName: 'Bench' }],
  });
  expect(drawingOf(surface({ component: 'StatRow', stats: [{ key: 'exercise_e1rm', value: 101, unit: 'kg' }] }))).toBeUndefined();
});

it.each([
  ['an unknown component', surface({ component: 'Hologram' })],
  ['an action with nothing to open', surface({ component: 'Actions', actions: [{ kind: 'open_exercise' }] })],
  ['an unknown action', surface({ component: 'Actions', actions: [{ kind: 'delete_everything' }] })],
  ['missing data', surface({ component: 'FollowUps', questions: { path: '/questions' } })],
  ['messages for another surface', surface({ component: 'FollowUps', questions: [] }, {}, 'other')],
  ['no messages', { ...surface({}), messages: [] }],
])('leaves %s to its words', (_, block) => {
  expect(drawingOf(block)).toBeUndefined();
});
