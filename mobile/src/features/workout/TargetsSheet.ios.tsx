import { Button, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { disabled } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { confirmed } from '@/confirm';
import { Symbol } from '@/design/symbols';
import { SheetLock } from '@/design/views';
import { asPlanned } from '@/features/history/edit';
import { type ExerciseStep, ExerciseSteps } from '@/features/workoutEditor/ExerciseSteps';
import { t } from '@/l10n';
import type { Exercise, SetTarget, WorkoutExercise } from '@/models/training';
import { PathStack, usePath } from '@/navigation';

type TargetsSheetProps = { exercise: WorkoutExercise; /** The same in the library. */ own: Exercise; onSave: (targets: SetTarget[]) => void; onClose: () => void };

/** What an exercise asks for in this workout, in the plan editor's own screens. The plan stays as it is. */
export function TargetsSheet({ exercise, own, onSave, onClose }: TargetsSheetProps) {
  const path = usePath<ExerciseStep>();
  const [opened] = useState(() => asPlanned(exercise, own));
  const [planned, setPlanned] = useState(opened);
  const isChanged = planned.setTargets !== opened.setTargets;
  const steps = (at: ExerciseStep) => (
    <ExerciseSteps at={at} exercises={[planned]} isSession onChange={(change) => setPlanned((current) => change([current])[0] ?? current)} push={path.push} pop={path.pop} />
  );
  const close = async () => {
    if (!isChanged || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  return (
    <SheetLock isLocked={isChanged}>
      <PathStack path={path} render={steps}>
        <Toolbar>
          {steps({ step: 'targets', id: exercise.id })}
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
            <ToolbarItem placement="confirmationAction">
              <Button
                label={t('trackerSave')}
                systemImage={Symbol.selected}
                onPress={() => {
                  onSave(planned.setTargets);
                  onClose();
                }}
                modifiers={[disabled(!isChanged)]}
              />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </PathStack>
    </SheetLock>
  );
}
