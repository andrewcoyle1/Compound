import type { Mesocycle, WorkoutSession, WorkoutTemplateExercise } from '@/models/training';

import { microcycle } from './microcycle';
import type { MesocycleRun } from './schedule';
import { workoutDays, workoutsOn } from './trainingCalendar';

const at = (day: number, hour = 9) => new Date(2026, 11, day, hour);
const dates = { dateCreated: at(1), dateModified: at(1) };
const plan = (workoutId: string, isRest = false) => ({ workoutId, authorId: 'me', name: workoutId, exercises: isRest ? [] : [{} as WorkoutTemplateExercise], ...dates });
const mesocycle: Mesocycle = {
  id: 'block', authorId: 'me', name: 'Block', icon: 'dumbbell', colour: '#FF9500', numMicrocycles: 3, deload: 'end', periodisation: true, ...dates,
  workoutTemplates: [plan('push'), plan('rest', true), plan('pull')],
};
const run = (change: Partial<MesocycleRun> = {}): MesocycleRun => ({ mesocycle, startedAt: at(1), skips: [], firstMicrocycleIndex: 0, ...change });
const done = (id: string, workoutTemplateId: string, date: Date, change: Partial<WorkoutSession> = {}): WorkoutSession => ({
  id, workoutTemplateId, mesocycleId: 'block', name: workoutTemplateId, authorId: 'me', exercises: [], likedByUserIds: [], isRestDay: false, dateCreated: date,
  dateModified: date, endedAt: date, ...change,
});

describe('microcycle', () => {
  it('follows the one the user is on, with the next workout as today’s', () => {
    const view = microcycle(run(), [done('a', 'push', at(2))], at(3));
    expect(view).toMatchObject({ shown: 0, current: 0, count: 3, timing: 'current', isDeload: false, phase: 'hypertrophy' });
    expect(view.days.map(({ isToday }) => isToday)).toEqual([false, false, true]);
    expect(view.days.map(({ canSkip }) => canSkip)).toEqual([false, false, true]);
    expect(view.days.map(({ canTickRest }) => canTickRest)).toEqual([false, true, false]);
  });

  it('keeps the workout done today as today’s', () => {
    const view = microcycle(run(), [done('a', 'push', at(3))], at(3, 20));
    expect(view.days.map(({ isToday }) => isToday)).toEqual([true, false, false]);
  });

  it('shows another without letting its days change', () => {
    const view = microcycle(run(), [], at(3), 2);
    expect(view).toMatchObject({ shown: 2, timing: 'future', isDeload: true, phase: 'power' });
    expect(view.days.some(({ isToday, canSkip, canTickRest }) => isToday || canSkip || canTickRest)).toBe(false);
    expect(microcycle(run(), [], at(3), 9).shown).toBe(2);
  });

  it('offers nothing on a day skipped', () => {
    const skips = [{ mesocycleIndex: 0, cycleIndex: 0, position: 0, templateId: 'push', date: at(2) }];
    expect(microcycle(run({ skips }), [], at(3)).days[0]).toMatchObject({ canSkip: false, isToday: false, slot: { status: 'skipped' } });
  });
});

describe('the training calendar', () => {
  const sessions = [
    done('late', 'pull', at(2, 18)), done('early', 'push', at(2, 7), { mesocycleId: 'gone' }), done('rest', 'rest', at(3), { isRestDay: true }),
    done('open', 'push', at(4), { endedAt: undefined }), done('deleted', 'push', at(5), { deletedAt: at(6) }),
  ];

  it('marks each day with its workouts’ colors, oldest first', () => {
    expect(workoutDays(sessions, [mesocycle])).toEqual([{ day: '2026-12-02', colors: [undefined, '#FF9500'] }]);
  });

  it('lists a day’s workouts, oldest first', () => {
    expect(workoutsOn(sessions, '2026-12-02').map(({ id }) => id)).toEqual(['early', 'late']);
    expect(workoutsOn(sessions, '2026-12-03')).toEqual([]);
  });
});
