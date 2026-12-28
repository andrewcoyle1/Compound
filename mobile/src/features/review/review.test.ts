import { daysInARow, shouldAsk } from './review';

const now = new Date(2026, 11, 27);
const daysAgo = (days: number) => new Date(2026, 11, 27 - days);

it('asks at the workout that reaches the week’s goal, not the next', () => {
  const after = (sessionsThisWeek: number, weeklyGoal = 3) => shouldAsk({ after: 'workout', sessionsThisWeek, weeklyGoal }, { lastAskedAt: undefined, now });
  expect([after(2), after(3), after(4), after(0, 0)]).toEqual([false, true, false, false]);
});
it('asks on the seventh day of logging food', () => {
  const after = (daysInARow: number) => shouldAsk({ after: 'food', daysInARow }, { lastAskedAt: undefined, now });
  expect([after(6), after(7), after(8)]).toEqual([false, true, false]);
});
it('waits 120 days between requests', () => {
  const after = (days: number) => shouldAsk({ after: 'food', daysInARow: 7 }, { lastAskedAt: daysAgo(days), now });
  expect([after(100), after(121)]).toEqual([false, true]);
});
it('counts the days in a row that end today', () => {
  expect(daysInARow(['2026-12-27', '2026-12-27', '2026-12-26', '2026-12-24'], '2026-12-27')).toBe(2);
  expect(daysInARow(['2026-12-26'], '2026-12-27')).toBe(0);
});
