import { type Source, liveData } from '@/data/live';
import { memoryStore } from '@/data/memoryStore';
import { sources } from '@/data/sources';
import { sampleUser } from '@/features/auth/auth';
import { todaysWorkout } from '@/features/programs/todaysWorkout';
import type { Logs } from '@/features/today/day';

import { sampleDocuments } from './documents';

/** The sample account read through the same sources as the screens, for tests. */
export function sampleLogs(now: Date, documents = sampleDocuments(now)) {
  const { uid } = sampleUser;
  const live = liveData(memoryStore(documents), (context, error) => {
    throw new Error(`${context}: ${String(error)}`);
  });
  const read = <T>(source: Source<T>): T => {
    live.subscribe(source, () => undefined);
    const found = live.read(source);
    if (found.status !== 'ready') throw new Error(`${source.key} is ${found.status}`);
    return found.value;
  };
  const profile = read(sources.profile(uid))!;
  const logs: Logs = {
    uid,
    profile,
    sessions: read(sources.sessions(uid)),
    meals: read(sources.meals(uid)),
    measurements: read(sources.measurements(uid)),
    steps: read(sources.steps(uid)),
    dietPlan: read(sources.dietPlan(uid)),
    goal: read(sources.goal(uid, profile.submittedCurrentGoalId)),
    analyticsSettings: read(sources.analyticsSettings(uid)),
  };
  const programs = {
    sessions: logs.sessions,
    mesocycles: read(sources.mesocycles(uid)),
    macrocycles: read(sources.macrocycles(uid)),
    activeMesocycleId: profile.submittedActiveMesocycleId,
  };
  return {
    logs,
    workout: todaysWorkout(programs, now),
    checkIn: { settings: read(sources.strategySettings(uid)), record: read(sources.checkInRecord(uid)), pause: read(sources.loggingBreak(uid)), dietPlan: logs.dietPlan },
    friends: read(sources.following(profile)),
    friendSessions: read(sources.followingSessions(profile)),
  };
}
