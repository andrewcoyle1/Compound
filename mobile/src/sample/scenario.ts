import { Settings } from 'react-native';

import { type Workout, reduce, startWorkout } from '@/features/workout/model';

import { pullDay } from './workout';

export type Scenario = 'today' | 'workout' | 'rest' | 'keypad' | 'minimized' | 'methodInfo' | 'signIn' | 'checkIn' | 'newAccount';

const scenarios: readonly Scenario[] = ['workout', 'rest', 'keypad', 'minimized', 'methodInfo', 'signIn', 'checkIn', 'newAccount'];

/**
 * The state to open in, for screenshots: `xcrun simctl launch <udid> <bundle id> -scenario rest`.
 * Launch arguments reach the app as user defaults.
 */
export function launchScenario(): Scenario {
  const name: unknown = Settings.get('scenario');
  return scenarios.find((scenario) => scenario === name) ?? 'today';
}

export function scenarioWorkout(scenario: Scenario, now: number): Workout | undefined {
  if (!['workout', 'rest', 'keypad', 'minimized'].includes(scenario)) return undefined;
  const fresh = startWorkout(pullDay, now - 11 * 60 * 1000);
  if (scenario === 'workout') return fresh;
  const logged = (['t-bar-row-1', 't-bar-row-2'] as const).reduce(
    (workout, setId) => reduce(workout, { type: 'log', setId, now: now - 30 * 1000 }),
    reduce(fresh, { type: 'dismissNote' }),
  );
  if (scenario === 'keypad') {
    return reduce(reduce(logged, { type: 'skipRest' }), { type: 'openKeypad', setId: 't-bar-row-3', field: 'weight' });
  }
  return logged;
}
