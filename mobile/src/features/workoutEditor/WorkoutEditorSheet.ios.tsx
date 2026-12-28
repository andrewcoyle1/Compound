import { BottomSheet, Button, Group, List, Section, Text, TextField, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, navigationBarTitleDisplayMode, navigationTitle, onSubmit, presentationDetents, submitLabel, textInputAutocapitalization, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useEffect, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton, ListRowButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import { activeEquipment } from '@/features/gyms/gym';
import { t } from '@/l10n';
import type { WorkoutTemplate } from '@/models/training';
import { PathStack, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { badLink, formOf, gymsToAsk, hasChanges, saving } from './editor';
import { ExercisesStep, type ChangeExercises } from './ExercisesStep';
import { type ExerciseStep, ExerciseSteps } from './ExerciseSteps';

type EditorProps = {
  /** The workout to change, or none for a new one. */
  plan?: WorkoutTemplate;
  /** Opens at the exercises, or at one of them, and not at the name. */
  opensOn?: { exerciseId?: string };
  onClose: () => void;
};

/** Makes a workout, or changes one, over the view given as `children`. */
export function WorkoutEditorSheet({ isPresented, children, onClose, ...editor }: EditorProps & { isPresented: boolean; children: ReactNode }) {
  return (
    <BottomSheet isPresented={isPresented} onIsPresentedChange={(isOpen) => !isOpen && onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <WorkoutEditor {...editor} onClose={onClose} />
      </Group>
    </BottomSheet>
  );
}

type Pushed = { step: 'gym' } | { step: 'exercises' } | ExerciseStep;

/** Its name, the gym when there is a choice, then its exercises. */
function WorkoutEditor({ plan: opened, opensOn, onClose }: EditorProps) {
  const { uid, store } = useUserData();
  // As it was on opening, which is what closing would go back to.
  const [plan] = useState(opened);
  const [form, setForm] = useState(() => formOf(plan));
  const gyms = valueOf(useLive(sources.gyms(uid)));
  const path = usePath<Pushed>();
  const name = useNativeState(form.name);
  const isSaving = useRef(false);
  const isNamed = form.name.trim() !== '';
  const changeExercises: ChangeExercises = (change) => setForm((current) => ({ ...current, exercises: change(current.exercises) }));

  /** An empty workout's first job is an exercise, so the library is already open over it. */
  const openExercises = () => path.push({ step: 'exercises' }, ...(form.exercises.length === 0 ? [{ step: 'add' } as const] : []));
  const opening = useRef(opensOn);
  const { push } = path;
  useEffect(() => {
    const at = opening.current;
    opening.current = undefined;
    if (at) push({ step: 'exercises' }, ...(at.exerciseId ? [{ step: 'targets', id: at.exerciseId } as const] : []));
  }, [push]);
  const next = () => {
    if (!isNamed) return;
    if (gymsToAsk(form, gyms ?? []).length > 0) path.push({ step: 'gym' });
    else openExercises();
  };

  const close = async () => {
    if (!hasChanges(form, plan) || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };

  const save = async () => {
    if (isSaving.current) return;
    const wrong = badLink(form.exercises);
    if (wrong) return tellFailure(wrong.exercise.name, t('editorLinkError'));
    isSaving.current = true;
    try {
      await applyChanges(store, [saving(form, plan, { uid, now: new Date(), newId, gyms })]);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('DefineWorkoutWrapperView_SaveWorkout_Success');
      onClose();
    } catch (error) {
      reportError('Could not save a workout', error);
      tellFailure(t('editorSaveFailed'), t('editorTryAgain'));
    } finally {
      isSaving.current = false;
    }
  };

  return (
    <SheetLock isLocked={hasChanges(form, plan)}>
      <PathStack
        path={path}
        render={(pushed) => {
          if (pushed.step === 'gym') {
            return (
              <Toolbar modifiers={[navigationTitle(t('editorChooseGym')), navigationBarTitleDisplayMode('inline')]}>
                <List>
                  <Section footer={<Text>{t('editorChooseGymHeader')}</Text>}>
                    {(gyms ?? []).map((gym) => (
                      <ListRowButton
                        key={gym.id}
                        title={gym.name}
                        subtitle={t('editorActiveEquipment', { count: activeEquipment(gym) })}
                        systemImage={Symbol.gym}
                        onPress={() => {
                          setForm((current) => ({ ...current, gymProfileId: gym.id }));
                          openExercises();
                        }}
                      />
                    ))}
                  </Section>
                </List>
              </Toolbar>
            );
          }
          if (pushed.step === 'exercises') {
            return (
              <ExercisesStep
                title={form.name.trim()}
                exercises={form.exercises}
                onChange={changeExercises}
                onAdd={() => path.push({ step: 'add' })}
                onOpen={(id) => path.push({ step: 'targets', id })}
                button={<CallToActionButton label={t('editorSave')} isDisabled={form.exercises.length === 0} onPress={() => void save()} />}
              />
            );
          }
          return <ExerciseSteps at={pushed} exercises={form.exercises} onChange={changeExercises} push={path.push} pop={path.pop} />;
        }}>
        <Toolbar modifiers={[navigationTitle(t(plan ? 'editorEditWorkout' : 'editorNameWorkout')), navigationBarTitleDisplayMode('inline')]}>
          <FootButton button={<CallToActionButton label={t('editorContinue')} isDisabled={!isNamed} onPress={next} />}>
            <List>
              <Section title={t('editorWorkoutName')}>
                <TextField
                  text={name}
                  placeholder={t('editorEnterName')}
                  autoFocus={!plan}
                  onTextChange={(typed) => setForm((current) => ({ ...current, name: typed }))}
                  modifiers={[textInputAutocapitalization('words'), submitLabel('continue'), onSubmit(next), accessibilityLabel(t('editorWorkoutName'))]}
                />
              </Section>
            </List>
          </FootButton>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </PathStack>
    </SheetLock>
  );
}
