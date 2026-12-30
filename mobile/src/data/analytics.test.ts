import { type AnalyticsService, firebaseName, firebaseParameters, identify, recordError, startAnalytics, track, trackScreen } from './analytics';

const service = (): jest.Mocked<AnalyticsService> => ({ track: jest.fn(), trackScreen: jest.fn(), identify: jest.fn(), setProperties: jest.fn(), recordError: jest.fn(), forgetUser: jest.fn() });
afterEach(() => startAnalytics([]));

it('tells every service, though one fails', () => {
  const [broken, working] = [service(), service()];
  broken.track.mockImplementation(() => {
    throw new Error('down');
  });
  const warned = jest.spyOn(console, 'warn').mockImplementation(() => undefined);
  startAnalytics([broken, working]);
  track('Workout_Finished', { exercise_count: 5 });
  trackScreen('TodayView');
  recordError('Could not save', 'why');
  identify(undefined);
  expect(working.track).toHaveBeenCalledWith('Workout_Finished', { exercise_count: 5 });
  expect(working.trackScreen).toHaveBeenCalledWith('TodayView_Appear', {});
  expect(working.recordError).toHaveBeenCalledWith('Could not save', 'why');
  expect(working.identify).toHaveBeenCalledWith(undefined);
  expect(warned).toHaveBeenCalledTimes(1);
});

it('keeps to Firebase’s limits', () => {
  expect(firebaseName('A name with spaces that is far longer than forty characters')).toBe('A_name_with_spaces_that_is_far_longer_th');
  expect(firebaseParameters({ is_on: true, count: 2, text: 'x y'.repeat(50), none: undefined })).toEqual({ is_on: 1, count: 2, text: 'x_y'.repeat(50).slice(0, 100) });
  expect(Object.keys(firebaseParameters(Object.fromEntries(Array.from({ length: 30 }, (_, index) => [`key${index}`, index]))))).toHaveLength(25);
});
