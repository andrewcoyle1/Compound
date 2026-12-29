import { buildChecklist } from '@/features/today/checklist';
import { dayOf, dueCheckIn, isOnBreak } from '@/features/today/day';
import { momentsBehind, momentsOf, opensOn } from '@/features/today/moments';
import { personalRecords } from '@/features/workout/stats';

import { sampleLogs } from './logs';
import { type Scenario, scenarioDocuments } from './scenario';

jest.mock('expo-sqlite/kv-store', () => ({}));
jest.mock('expo-router', () => ({ router: {} }));
jest.mock('@/features/sharing/useShareCard', () => ({ shareCard: jest.fn() }));

/** What Today shows in a scenario at an hour of 26 Dec 2026. */
function shown(scenario: Scenario, hour: number, minute = 0) {
  const now = new Date(2026, 11, 26, hour, minute);
  const { logs, workout, checkIn } = sampleLogs(now, scenarioDocuments(scenario, now));
  const items = buildChecklist(dayOf(logs, workout, now));
  const isComplete = items.every(({ isDone }) => isDone);
  const moments = momentsOf({ logs, workout, items, checkInWeek: dueCheckIn(checkIn, now), isOnBreak: isOnBreak(checkIn.pause, now), starter: [] }, now);
  return { logs, moments, isComplete, behind: momentsBehind(moments), opens: opensOn(moments, { isUnderWay: false, isComplete, isNew: false }, now)?.kind, kinds: moments.map(({ kind }) => kind) };
}

it('opens each scenario on the moment it is there to show', () => {
  expect(shown('today', 16, 42)).toMatchObject({ kinds: ['weighIn', 'meals', 'meals', 'meals', 'workout', 'nextMeal', 'steps'], behind: 4, opens: 'workout', isComplete: false });
  expect(shown('todayRest', 10, 30)).toMatchObject({ opens: 'nextMeal' });
  expect(shown('todayRest', 10, 30).kinds).toContain('rest');
  expect(shown('todayBreak', 16, 42).kinds).toContain('break');
  expect(shown('checkIn', 9).opens).toBe('checkIn');
});

it('has a day with everything done, and a record in it', () => {
  const { logs, isComplete, opens, kinds } = shown('todayDone', 21);
  expect({ isComplete, opens, kinds }).toEqual({ isComplete: true, opens: 'workout', kinds: ['weighIn', 'meals', 'meals', 'meals', 'workout', 'meals', 'steps'] });
  const done = logs.sessions.find(({ id }) => id === 'sample-session-today')!;
  expect(personalRecords(done, logs.sessions).length).toBeGreaterThan(0);
});
