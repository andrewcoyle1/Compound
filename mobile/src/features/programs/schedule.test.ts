/** The schedule against the cases the Swift app recorded, which the Dart is held to as well. */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { type Mesocycle, type WorkoutSession, type WorkoutTemplateExercise } from '@/models/training';

import { type Slot, isDeload, legacyRun, microcycleCount, phase, progress, scheduledToday, slotId } from './schedule';

type Input = {
  cycles: number;
  deload: Mesocycle['deload'];
  periodisation: boolean;
  days: { id: string; name: string; rest: boolean }[];
  sessions: {
    id: string; name: string; templateId?: string | null; mesocycleId?: string | null; createdAt: number; endedAt?: number | null; deleted: boolean; rest: boolean;
  }[];
  skips: { cycleIndex: number; position: number; templateId: string }[];
  startedAt?: number | null;
  firstMicrocycleIndex: number;
  now: number;
};
const { schedules } = JSON.parse(readFileSync(join(__dirname, '../../../../contracts/fixtures/program-parity.json'), 'utf8')) as {
  schedules: { input: Input; expected: unknown }[];
};

const at = new Date(Date.UTC(2026, 8, 30, 9));
const dates = { dateCreated: at, dateModified: at };
const anExercise = { id: 'exercise' } as WorkoutTemplateExercise;
const sameUtcDay = (a: Date, b: Date) => a.toISOString().slice(0, 10) === b.toISOString().slice(0, 10);

function describeSlot({ status, completedSessionId, completedAt }: Slot) {
  return status === 'done' ? `done:${completedSessionId}@${completedAt?.getTime()}` : status;
}

function schedule(input: Input) {
  const mesocycle: Mesocycle = {
    id: 'program-1', authorId: 'me', name: 'Block', icon: 'dumbbell', colour: '#FF0000', numMicrocycles: input.cycles, deload: input.deload,
    periodisation: input.periodisation, ...dates,
    workoutTemplates: input.days.map(({ id, name, rest }) => ({ workoutId: id, authorId: 'me', name, exercises: rest ? [] : [anExercise], ...dates })),
  };
  const sessions = input.sessions.map(
    ({ id, name, templateId, mesocycleId, createdAt, endedAt, deleted, rest }): WorkoutSession => ({
      id, name, authorId: 'me', exercises: [], likedByUserIds: [], isRestDay: rest, dateCreated: new Date(createdAt), dateModified: new Date(createdAt),
      workoutTemplateId: templateId ?? undefined, mesocycleId: mesocycleId ?? undefined, endedAt: endedAt == null ? undefined : new Date(endedAt),
      deletedAt: deleted ? new Date(createdAt) : undefined,
    }),
  );
  const legacy = input.startedAt == null ? legacyRun(mesocycle, sessions).startedAt : undefined;
  const run = {
    mesocycle,
    startedAt: legacy ?? new Date(input.startedAt!),
    skips: input.skips.map((skip) => ({ ...skip, mesocycleIndex: 0, date: at })),
    firstMicrocycleIndex: input.firstMicrocycleIndex,
  };
  const now = new Date(input.now);
  const { cycles, next, currentCycleIndex } = progress(run, sessions, now);
  const today = scheduledToday(run, sessions, now, sameUtcDay);
  const numbers = Array.from({ length: microcycleCount(mesocycle) }, (_, index) => index + 1);
  return {
    ...(legacy ? { legacyStartedAt: legacy.getTime() } : {}),
    slots: cycles.map((slots) => slots.map(describeSlot)),
    current: currentCycleIndex,
    next: next ? slotId(next) : null,
    complete: !next,
    today: today ? { plan: today.dayPlan.workoutId, session: today.completedSessionId ?? null, cycle: today.cycle ?? null } : null,
    deload: numbers.map((cycle) => isDeload(cycle, mesocycle)),
    phases: numbers.map((cycle) => phase(cycle, mesocycle) ?? null),
  };
}

it.each(schedules.map(({ input, expected }, index) => ({ index, input, expected })))('matches the Swift in case $index', ({ input, expected }) => {
  expect(schedule(input)).toEqual(expected);
});
