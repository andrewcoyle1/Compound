import { memoryDeviceStore } from '@/data/deviceStore';
import { liveData, documentSource, whenRead } from '@/data/live';
import { memoryStore } from '@/data/memoryStore';
import { workoutSettings } from '@/models/training';
import { sampleUser } from '@/features/auth/auth';
import { sampleWorkout } from '@/sample/workout';

import { activeWorkout, activeWorkouts } from './activeWorkout';
import { sessionPath } from './finish';
import { keptWorkout, keptWorkouts } from './keptWorkout';
import { settleFinished } from './useFinishWorkout';

jest.mock('expo-sqlite/kv-store', () => {
  const values = new Map<string, string>();
  return {
    getItemSync: (key: string) => values.get(key) ?? null,
    setItemSync: (key: string, value: string) => void values.set(key, value),
    removeItemSync: (key: string) => values.delete(key),
  };
});
jest.mock('react-native/Libraries/Alert/Alert', () => ({ __esModule: true, default: { alert: jest.fn() } }));

const { uid } = sampleUser;
const { tracker } = sampleWorkout(new Date(2026, 11, 26, 18));

describe('the workout under way', () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  it('is kept at once when a set is logged, soon after a key, and as the app leaves the screen', () => {
    const device = memoryDeviceStore();
    const workouts = activeWorkouts(keptWorkouts(device));
    const kept = () => activeWorkouts(keptWorkouts(device)).read(uid)?.lastSeen;
    workouts.set(uid, { ...tracker, lastSeen: 1 });
    expect(kept()).toBe(1);

    workouts.set(uid, { ...tracker, lastSeen: 2 }, false);
    expect([kept(), workouts.read(uid)?.lastSeen]).toEqual([1, 2]);
    jest.advanceTimersByTime(300);
    expect(kept()).toBe(2);

    workouts.set(uid, { ...tracker, lastSeen: 3 }, false);
    workouts.flush();
    expect(kept()).toBe(3);
  });

  it('is gone once it ends, even with a change still waiting', () => {
    const device = memoryDeviceStore();
    const workouts = activeWorkouts(keptWorkouts(device));
    workouts.set(uid, tracker, false);
    workouts.set(uid, undefined);
    jest.runAllTimers();
    expect(activeWorkouts(keptWorkouts(device)).read(uid)).toBeUndefined();
  });
});

describe('a finished workout', () => {
  beforeEach(() => {
    activeWorkout.set(uid, undefined);
    keptWorkout.addFinished(uid, tracker);
  });
  afterEach(() => keptWorkout.removeFinished(uid, tracker.session.id));

  it('leaves the device once the server has it', async () => {
    await settleFinished(uid, tracker, memoryStore({ [sessionPath(tracker.session)]: {} }));
    expect(keptWorkout.finished(uid)).toEqual([]);
    expect(activeWorkout.read(uid)).toBeUndefined();
  });

  it('is offered again when the server refused it', async () => {
    await settleFinished(uid, tracker, memoryStore({}));
    expect(activeWorkout.read(uid)).toMatchObject({ wasRefused: true, session: { id: tracker.session.id } });
    expect(keptWorkout.finished(uid)).toEqual([]);
  });

  it('waits when another workout is under way', async () => {
    const other = { ...tracker, session: { ...tracker.session, id: 'other' } };
    activeWorkout.set(uid, other);
    await settleFinished(uid, tracker, memoryStore({}));
    expect(activeWorkout.read(uid)).toBe(other);
    expect(keptWorkout.finished(uid)).toHaveLength(1);
  });
});

it('reads what a tap needs before it goes on', async () => {
  const live = liveData(memoryStore({}));
  await expect(whenRead(live, documentSource('users/me/workout_settings/workout_settings', workoutSettings))).resolves.toBeUndefined();
});
