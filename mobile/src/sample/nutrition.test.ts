import { planDayTarget } from '@maths';

import { addDays, dayKeyOf } from '@/day';
import { dayFigure, mealToRepeat, mealsOnDay, totalsOf } from '@/features/nutrition/mealDay';

import { sampleLogs } from './logs';
import { type Scenario, scenarioDocuments } from './scenario';

jest.mock('expo-sqlite/kv-store', () => ({}));
jest.mock('expo-router', () => ({ router: {} }));
jest.mock('@/features/sharing/useShareCard', () => ({ shareCard: jest.fn() }));

/** What the Nutrition tab shows in a scenario, `daysAgo` before 26 Dec 2026 at an hour. */
function shown(scenario: Scenario, hour: number, minute = 0, daysAgo = 0) {
  const now = new Date(2026, 11, 26, hour, minute);
  const { meals, dietPlan } = sampleLogs(now, scenarioDocuments(scenario, now)).logs;
  const day = addDays(dayKeyOf(now), -daysAgo);
  const onDay = mealsOnDay(meals, day);
  return { cards: onDay.length, again: mealToRepeat(meals, now)?.name, figure: dayFigure(totalsOf(onDay), dietPlan && planDayTarget(dietPlan.days, day)).kind };
}

it('opens each scenario on the state it is there to show', () => {
  expect(shown('nutrition', 16, 42)).toEqual({ cards: 3, again: 'dinner', figure: 'left' });
  expect(shown('nutritionMorning', 7)).toEqual({ cards: 0, again: 'breakfast', figure: 'toEat' });
  expect(shown('nutritionOver', 16, 42, 1)).toMatchObject({ cards: 5, figure: 'over' });
  expect(shown('nutritionNew', 9)).toEqual({ cards: 1, again: 'lunch', figure: 'eaten' });
});
