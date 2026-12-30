import { useMemo } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { exerciseLibrary } from '@/features/library/exercises';
import { workout } from '@/features/settings/documents';
import { useSettings } from '@/features/settings/useSettings';
import { ExerciseChoice } from '@/features/workout/WorkoutSheets';
import { t } from '@/l10n';
import type { WorkoutTemplateExercise } from '@/models/training';

import { adding, targetsFrom, withTargets } from './editor';
import type { ChangeExercises } from './ExercisesStep';
import { SetPlanStep } from './SetPlanStep';
import { TargetsStep } from './TargetsStep';
import { WeeksStep } from './WeeksStep';

/** A screen past the list of exercises. `week` is the one its targets start in, for a week that has its own. */
export type ExerciseStep =
  | { step: 'add' }
  | { step: 'targets'; id: string; week?: number }
  | { step: 'setPlan'; id: string; week?: number; setId: string }
  | { step: 'weeks'; id: string }
  | { step: 'substitutes'; id: string };

type ExerciseStepsProps = { at: ExerciseStep; exercises: readonly WorkoutTemplateExercise[]; /** They are a workout's and not a plan's. */ isSession?: boolean; onChange: ChangeExercises; push: (step: ExerciseStep) => void; pop: () => void };

/** Changes one exercise of a workout, or adds more. Each change is made at once in the workout being edited. */
export function ExerciseSteps({ at, exercises, isSession, onChange, push, pop }: ExerciseStepsProps) {
  const { uid } = useUserData();
  const own = valueOf(useLive(sources.exercises(uid)));
  const library = useMemo(() => exerciseLibrary(own ?? []), [own]);
  const { settings } = useSettings(workout);

  if (at.step === 'add') {
    return (
      <ExerciseChoice
        title={t('editorAddExercise')}
        included={exercises.map(({ exercise }) => exercise.id)}
        onPick={(picked) => {
          onChange((all) => adding(all, picked, newId));
          pop();
        }}
      />
    );
  }

  const { id } = at;
  const exercise = exercises.find((one) => one.id === id);
  if (!exercise) return null;
  const change = (update: (exercise: WorkoutTemplateExercise) => WorkoutTemplateExercise) => onChange((all) => all.map((one) => (one.id === id ? update(one) : one)));

  switch (at.step) {
    case 'targets': {
      const { week } = at;
      return (
        <TargetsStep
          exercise={exercise}
          week={week}
          settings={settings}
          library={library}
          isSession={isSession}
          onChange={change}
          onOpen={(next) => push(next.step === 'setPlan' ? { ...next, id, week } : { ...next, id })}
        />
      );
    }
    case 'setPlan': {
      const { week, setId } = at;
      const target = targetsFrom(exercise, week).find((one) => one.id === setId);
      if (!target) return null;
      return <SetPlanStep target={target} onChange={(next) => change((one) => withTargets(one, week, (all) => all.map((other) => (other.id === setId ? next : other))))} />;
    }
    case 'weeks':
      return <WeeksStep exercise={exercise} onChange={change} onOpen={(week) => push({ step: 'targets', id, week })} />;
    case 'substitutes':
      return (
        <ExerciseChoice
          title={t('editorAddSubstitution')}
          included={[exercise.exercise.id, ...exercise.substituteExerciseIds]}
          onPick={(picked) => {
            change((one) => ({ ...one, substituteExerciseIds: [...new Set([...one.substituteExerciseIds, ...picked.map((other) => other.id)])] }));
            pop();
          }}
        />
      );
  }
}
