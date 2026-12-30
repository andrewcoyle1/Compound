import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { units } from '@/features/body/logBody';
import { weightGoal } from '@/models/user';

import { type Aim, goalChanges, goalSet, monthsIn, nearestTarget, ratesFor, startingTarget, targetsOffered, timelineOf } from './goalSetup';

const { kilograms, pounds } = units;
const now = new Date(2026, 11, 26, 9);
const ends = (targets: number[]) => [targets[0], targets.at(-1)];

describe('targetsOffered', () => {
  const body = { weightKg: 84.3, heightCm: 180 };

  it('offers only the objective’s side of today’s weight, down to a healthy BMI', () => {
    expect(ends(targetsOffered('loseWeight', body, kilograms))).toEqual([60, 84]);
    expect(ends(targetsOffered('gainWeight', body, kilograms))).toEqual([85, 300]);
    expect(ends(targetsOffered('loseWeight', body, pounds))).toEqual([133, 185]);
    expect(ends(targetsOffered('gainWeight', body, pounds))).toEqual([186, 661]);
  });
  it('never offers today’s own weight', () => {
    expect(targetsOffered('loseWeight', { weightKg: 84 }, kilograms).at(-1)).toBe(83);
    expect(targetsOffered('gainWeight', { weightKg: 84 }, kilograms)[0]).toBe(85);
  });
  it('offers nothing to lose at a BMI of 18.5 or less, and stops at 30 kg without a height', () => {
    expect(targetsOffered('loseWeight', { weightKg: 55, heightCm: 180 }, kilograms)).toEqual([]);
    expect(targetsOffered('loseWeight', { weightKg: 55 }, kilograms)[0]).toBe(30);
  });
  it('opens on the nearest one', () => {
    expect(nearestTarget([80, 81, 82], 84.3, kilograms)).toBe(82);
    // 180 lb, as an edited goal has it stored. Flutter would open it on 179.
    expect(nearestTarget(targetsOffered('loseWeight', body, pounds), 180 / 2.20462, pounds)).toBe(180);
    expect(nearestTarget([], 80, kilograms)).toBeUndefined();
  });
});

describe('ratesFor', () => {
  it('takes its ends and its start from body weight', () => {
    // BMI 26, then 23.1, for the slower start of a lean person.
    expect(ratesFor('loseWeight', { weightKg: 84.3, heightCm: 180 })).toMatchObject({ minimum: 0.25, maximum: 0.8, initial: 0.65 });
    expect(ratesFor('loseWeight', { weightKg: 75, heightCm: 180 })).toMatchObject({ minimum: 0.2, maximum: 0.75, initial: 0.4 });
    expect(ratesFor('gainWeight', { weightKg: 80, heightCm: 180 })).toMatchObject({ minimum: 0.1, maximum: 0.8, initial: 0.2 });
  });
  it('never goes over 1.5 kg a week', () => {
    expect(ratesFor('loseWeight', { weightKg: 200, heightCm: 180 }).maximum).toBe(1.5);
  });
  it('keeps a rate on a step between the ends', () => {
    const { snapped } = ratesFor('loseWeight', { weightKg: 84.3, heightCm: 180 });
    expect([0.1, 0.43, 0.45, 3].map(snapped)).toEqual([0.25, 0.45, 0.45, 0.8]);
  });
  it('names the pace', () => {
    const paces = (direction: 'loseWeight' | 'gainWeight', weightKg: number, rates: number[]) => rates.map(ratesFor(direction, { weightKg, heightCm: 180 }).paceOf);
    expect(paces('loseWeight', 80, [0.35, 0.4, 0.6, 0.65])).toEqual(['conservative', 'standard', 'standard', 'aggressive']);
    expect(paces('loseWeight', 100, [0.45, 0.5, 1])).toEqual(['conservative', 'standard', 'standard']);
    expect(paces('gainWeight', 80, [0.15, 0.2, 0.4, 0.45])).toEqual(['conservative', 'standard', 'standard', 'aggressive']);
  });
});

test('startingTarget caps a deficit at a quarter and stops at the floor', () => {
  const lose = (rateKg: number): Aim => ({ objective: 'loseWeight', targetKg: 70, rateKg });
  expect(startingTarget(lose(0.5), 2600, 'male')).toEqual({ kcal: 2050, isCapped: false });
  expect(startingTarget(lose(1), 2600, 'male')).toEqual({ kcal: 1950, isCapped: true });
  expect(startingTarget(lose(0.5), 1700, 'female').kcal).toBe(1275);
  expect(startingTarget(lose(0.5), 1500, 'female').kcal).toBe(1200);
  expect(startingTarget({ objective: 'gainWeight', targetKg: 90, rateKg: 0.2 }, 2600, 'male').kcal).toBe(2820);
  expect(startingTarget({ objective: 'maintain', targetKg: 80, rateKg: 0 }, 2600, 'male')).toEqual({ kcal: 2600, isCapped: false });
});

test('timelineOf counts whole weeks, and months once there are two', () => {
  expect(timelineOf({ objective: 'loseWeight', targetKg: 78, rateKg: 0.5 }, 84.3)).toEqual({ weeks: 13, stepKcal: 150 });
  expect(timelineOf({ objective: 'loseWeight', targetKg: 80, rateKg: 0.4 }, 82)).toMatchObject({ weeks: 5 });
  expect(timelineOf({ objective: 'maintain', targetKg: 84, rateKg: 0 }, 84)).toEqual({ weeks: 0, stepKcal: 0 });
  expect([1, 8, 9, 13, 52].map(monthsIn)).toEqual([undefined, undefined, 2, 3, 12]);
});

describe('saving', () => {
  const uid = 'me';
  const previous = weightGoal.decode({
    goal_id: 'old', user_id: uid, objective: { loseWeight: {} }, starting_weight_kg: 90, target_weight_kg: 78, weekly_change_kg: 0.5, created_at: new Date(2026, 9, 1), status: 'active',
  });
  const set = (aim: Aim, isEditing: boolean, from = previous) => goalSet({ id: 'new', uid, now, currentKg: 84, aim, previous: from, isEditing });
  const saved = async (goal: typeof previous) => {
    const store = memoryStore({ 'users/me': { user_id: uid, submitted_current_goal_id: 'old' }, 'users/me/goals/old': weightGoal.encode(previous) });
    await applyChanges(store, goalChanges(uid, goal, previous));
    const at = (id: string) => store.documents.get(`users/me/goals/${id}`);
    return { old: weightGoal.decode(at('old')!), new: at('new') && weightGoal.decode(at('new')!), profile: store.documents.get('users/me')! };
  };

  it('begins a new goal today and gives up the running one', async () => {
    const goal = set({ objective: 'gainWeight', targetKg: 88, rateKg: 0.2 }, false);
    expect(goal).toEqual({ goalId: 'new', userId: uid, objective: 'gainWeight', startingWeightKg: 84, targetWeightKg: 88, weeklyChangeKg: 0.2, createdAt: now, status: 'active' });
    const after = await saved(goal);
    expect(after.old).toEqual({ ...previous, status: 'abandoned' });
    expect(after.new).toEqual({ ...goal, completedAt: undefined });
    expect(after.profile['submitted_current_goal_id']).toBe('new');
  });

  it('edits only what the goal aims for, as updates', async () => {
    const goal = set({ objective: 'maintain', targetKg: 84, rateKg: 0 }, true);
    const changes = goalChanges(uid, goal, previous);
    // A merge would leave `loseWeight` beside `maintain` in Firestore, and no app could read the goal.
    expect(changes).toEqual([{ path: 'users/me/goals/old', stored: { objective: { maintain: {} }, target_weight_kg: 84, weekly_change_kg: 0 }, isUpdate: true }]);
    const after = await saved(goal);
    expect(after.old).toEqual({ ...previous, objective: 'maintain', targetWeightKg: 84, weeklyChangeKg: 0 });
    expect(after.new).toBeUndefined();
  });

  it('begins again when an edit turns the goal round its starting weight', () => {
    expect(set({ objective: 'loseWeight', targetKg: 80, rateKg: 0.4 }, true).goalId).toBe('old');
    // From 90 kg, a target of 88 reads as losing, though it is 4 kg up from today.
    expect(set({ objective: 'gainWeight', targetKg: 88, rateKg: 0.2 }, true)).toMatchObject({ goalId: 'new', startingWeightKg: 84 });
    expect(set({ objective: 'gainWeight', targetKg: 95, rateKg: 0.2 }, true).goalId).toBe('old');
  });

  it('leaves a finished goal as it is', () => {
    const finished = { ...previous, status: 'completed' as const };
    const goal = set({ objective: 'loseWeight', targetKg: 80, rateKg: 0.4 }, true, finished);
    expect(goal.goalId).toBe('new');
    expect(goalChanges(uid, goal, finished).map(({ path }) => path)).toEqual(['users/me/goals/new', 'users/me']);
  });
});
