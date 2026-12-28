import { Button, List, Section, Stepper, SwipeActions, Text, Toolbar } from '@expo/ui/swift-ui';
import { disabled, foregroundStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { ListRowButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink, Type } from '@/design/tokens';
import { targetsText } from '@/features/library/workouts';
import { t } from '@/l10n';
import type { WorkoutTemplateExercise } from '@/models/training';

import { addingWeek, inWeekOrder, nextWeek, weekSpan } from './editor';
import type { ChangeExercise } from './TargetsStep';
import { weeksSummary, weeksText } from './text';

type WeeksStepProps = { exercise: WorkoutTemplateExercise; onChange: ChangeExercise; onOpen: (week: number) => void };

/** The weeks whose targets differ from the ones before. */
export function WeeksStep({ exercise, onChange, onOpen }: WeeksStepProps) {
  const weeks = inWeekOrder(exercise.setTargetsByMicrocycle);
  const change = (setTargetsByMicrocycle: typeof weeks) => onChange((current) => ({ ...current, setTargetsByMicrocycle }));
  const add = () => {
    change(addingWeek(exercise, newId));
    track('WeeklyTargetsView_AddVariation', { week: nextWeek(weeks) });
  };
  return (
    <Toolbar modifiers={[navigationTitle(t('editorWeeklyTargets')), navigationBarTitleDisplayMode('inline')]}>
      <List>
        <Section title={exercise.exercise.name} footer={<Text>{t('editorWeeklyFooter')}</Text>}>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{weeksSummary(exercise)}</Text>
        </Section>
        {weeks.map(({ fromMicrocycle: week, setTargets }, index) => {
          const remove = () => change(weeks.filter((_, other) => other !== index));
          return (
            // By its place: a week keeps its row while it is stepped, as weeks can't pass each other.
            <Section key={index}>
              <Deletable onDelete={remove}>
                <Stepper
                  label={weeksText(week)}
                  value={week}
                  {...weekSpan(weeks, index)}
                  onValueChange={(next) => change(weeks.map((one, other) => (other === index ? { ...one, fromMicrocycle: next } : one)))}
                />
              </Deletable>
              <Deletable onDelete={remove}>
                <ListRowButton title={t('editorTargets')} subtitle={targetsText(setTargets)} onPress={() => onOpen(week)} />
              </Deletable>
            </Section>
          );
        })}
        <Section>
          <Button label={t('editorAddWeek')} systemImage={Symbol.add} onPress={add} modifiers={[disabled(nextWeek(weeks) === undefined)]} />
        </Section>
      </List>
    </Toolbar>
  );
}

const Deletable = ({ onDelete, children }: { onDelete: () => void; children: ReactNode }) => (
  <SwipeActions>
    {children}
    <SwipeActions.Actions edge="trailing">
      <Button label={t('editorDelete')} systemImage={Symbol.delete} role="destructive" onPress={onDelete} modifiers={[labelStyle('iconOnly')]} />
    </SwipeActions.Actions>
  </SwipeActions>
);
