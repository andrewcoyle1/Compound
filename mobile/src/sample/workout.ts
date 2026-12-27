import { paths } from '@/data/sources';
import { sampleUser } from '@/features/auth/auth';
import { exerciseLibrary } from '@/features/library/exercises';
import { workout as workoutSettings } from '@/features/settings/documents';
import { defaultUnits } from '@/features/workout/load';
import { type At, type Surroundings, type Tracker, begun } from '@/features/workout/model';
import { type Planning, plannedSession } from '@/features/workout/plan';
import type { Model } from '@/models/codec';
import * as training from '@/models/training';
import { user } from '@/models/user';

import { sampleDocuments } from './documents';

const { uid } = sampleUser;

/** What the sample user trains with, and today's pull day started at `now`, for tests and the tracker's scenarios. */
export function sampleWorkout(now: Date, settings: Partial<training.WorkoutSettings> = {}): { tracker: Tracker; surroundings: Surroundings; planning: Planning; at: At } {
  const documents = sampleDocuments(now);
  const read = <T>(collection: string, model: Model<any, T>) =>
    Object.entries(documents).flatMap(([path, stored]) => (path.slice(0, path.lastIndexOf('/')) === collection ? [model.decode(stored)] : []));
  const plan = read(paths.mesocycles(uid), training.mesocycle)[0]?.workoutTemplates.find(({ workoutId }) => workoutId === 'sample-pull');
  if (!plan) throw new Error('The sample mesocycle has no pull day');

  const library = exerciseLibrary([]);
  const units = defaultUnits(user.decode(documents[`users/${uid}`]!));
  const planning: Planning = {
    library, sessions: read(paths.sessions(uid), training.workoutSession), gyms: [], unitsFor: () => units,
    settings: { ...workoutSettings.defaults, authorId: uid, ...settings },
  };
  let made = 0;
  const at: At = { now, newId: () => `sample-new-${++made}` };
  const surroundings: Surroundings = { uid, settings: planning.settings, library: new Map(library.map((one) => [one.id, one])), unitsFor: planning.unitsFor, restOverrides: {} };
  const session = plannedSession(plan, planning, { uid, ...at }, { mesocycleId: 'sample-mesocycle', microcycle: 3, isDeload: false });
  return { tracker: begun(session, surroundings), surroundings, planning, at };
}

/** The catalogue has no timed exercise, so this is one a user would make. */
export function samplePlank(library: Surroundings['library']): training.Exercise {
  const plank = [...library.values()].find(({ name }) => name === 'Long-Lever Plank');
  if (!plank) throw new Error('The catalogue has no plank');
  return { ...plank, id: 'sample-plank', name: 'Plank', trackableMetrics: ['duration'] };
}
