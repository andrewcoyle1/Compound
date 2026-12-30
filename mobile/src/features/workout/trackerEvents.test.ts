import { sampleWorkout } from '@/sample/workout';

import { type Action, finished, reduce } from './model';
import { finishedParameters, trackerEvent } from './trackerEvents';

const start = new Date(2026, 11, 26, 18);

it('names a change as the older apps do, and says nothing of typing', () => {
  const { tracker, surroundings, at } = sampleWorkout(start);
  const [exercise] = tracker.session.exercises;
  const setId = exercise!.sets[1]!.id;
  const told = (action: Action) => trackerEvent(action, reduce(tracker, action, surroundings, at));
  expect(told({ type: 'log', setId })).toEqual(['SetTrackerRow_SetCompleted', { exercise_id: exercise!.templateId, rest_duration_seconds: 150 }]);
  expect(told({ type: 'togglePause' })).toEqual(['WorkoutTracker_Workout_Paused']);
  expect(told({ type: 'undo' })).toEqual(['WorkoutTracker_Correction_Undo']);
  expect(told({ type: 'openKeypad', setId, field: 'reps' })).toBeUndefined();
  expect(told({ type: 'key', key: '5' })).toBeUndefined();
});

it('says how much of a workout there was', () => {
  const { tracker, surroundings, at } = sampleWorkout(start);
  const logged = reduce(tracker, { type: 'log', setId: tracker.session.exercises[0]!.sets[1]!.id }, surroundings, at);
  const session = finished(logged, surroundings, { ...at, now: new Date(2026, 11, 26, 18, 42) });
  expect(finishedParameters(session)).toEqual({ exercise_count: 5, completed_set_count: 1, duration_minutes: 42, from_template: true, from_plan: true });
});
