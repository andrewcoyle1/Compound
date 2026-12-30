import type { Mesocycle } from '@/models/training';
import { sampleLogs } from '@/sample/logs';

import { buildPlan, choicesOf, planExpenditure, recommendedChoices, restingAbove } from './dietPlan';

const now = new Date(2026, 11, 26, 9);
const { logs } = sampleLogs(now);
const mesocycleOf = (days: number, rest = 0) =>
  ({ name: 'Push Pull Legs', workoutTemplates: Array.from({ length: days + rest }, (_, day) => ({ exercises: day < days ? [{}] : [] })) }) as unknown as Mesocycle;

test('recommendedChoices vary the calories from four training days', () => {
  expect(recommendedChoices()).toEqual({ diet: 'balanced', distribution: 'even', protein: 'moderate' });
  expect(recommendedChoices(mesocycleOf(3, 4)).distribution).toBe('even');
  expect(recommendedChoices(mesocycleOf(4)).distribution).toBe('varied');
});

test('planExpenditure trusts the logs, then the last plan, then the formula', () => {
  const plan = { ...logs.dietPlan!, tdeeEstimate: 2500 };
  const learned = { kcal: 2700, isProvisional: false };
  expect(planExpenditure({ latest: learned, priorKcal: 2400, plan, isFixed: false })).toBe(2700);
  expect(planExpenditure({ latest: learned, priorKcal: 2400, plan, isFixed: true })).toBe(2500);
  expect(planExpenditure({ latest: { kcal: 2410, isProvisional: true }, priorKcal: 2400, plan, isFixed: false })).toBe(2500);
  expect(planExpenditure({ priorKcal: 2400, isFixed: false })).toBe(2400);
});

describe('buildPlan', () => {
  const choices = { diet: 'lowCarb', distribution: 'varied', protein: 'high' } as const;
  const goal = { ...logs.goal!, status: 'active' as const, startingWeightKg: 90, targetWeightKg: 80, weeklyChangeKg: 0.5 };
  const average = ({ days }: ReturnType<typeof buildPlan>) => days.reduce((sum, { calories }) => sum + calories, 0) / 7;

  it('moves the calories by the active goal and keeps the answers', () => {
    const plan = buildPlan({ profile: logs.profile, choices, expenditureKcal: 2600.4, goal, mesocycle: mesocycleOf(4) }, now);
    expect(plan).toMatchObject({ planId: logs.uid, userId: logs.uid, createdAt: now, tdeeEstimate: 2600, trainingType: 'Push Pull Legs', calorieFloor: 'standard' });
    expect(choicesOf(plan)).toEqual(choices);
    expect(average(plan)).toBeCloseTo(2050, 0);
    expect(new Set(plan.days.map(({ calories }) => Math.round(calories))).size).toBe(2);
    expect(average(buildPlan({ profile: logs.profile, choices, expenditureKcal: 2600, goal: { ...goal, status: 'abandoned' } }, now))).toBeCloseTo(2600, 0);
  });
  it('warns when a day is under the resting rate', () => {
    const at = (targetKcal: number) => restingAbove(buildPlan({ profile: logs.profile, choices: { ...choices, distribution: 'even' }, expenditureKcal: 2600, targetKcal }, now), logs.profile, now);
    expect(at(2400)).toBeUndefined();
    expect(at(1500)).toBeGreaterThan(1500);
  });
});

test('an unknown stored answer reads as the usual one', () => {
  expect(choicesOf({ ...logs.dietPlan!, preferredDiet: 'carnivore', calorieDistribution: '', proteinIntake: 'none' })).toEqual({ diet: 'balanced', distribution: 'even', protein: 'moderate' });
});
