import { BottomSheet, Button, HStack, List, Section, Spacer, Text, TextField, Toolbar, ToolbarItem, ZStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, background, buttonBorderShape, disabled, frame, labelStyle, lineLimit, listRowBackground, listRowSeparator,
  navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard, scrollIndicators,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useRef, useState } from 'react';

import { supersetLetters } from '@maths';

import { confirmed } from '@/confirm';
import { QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { SheetLock } from '@/design/views';
import { EquipmentSheet } from '@/features/workout/EquipmentSheet';
import { ExerciseSettingsSheet } from '@/features/workout/ExerciseSettingsSheet';
import { measuresAlike } from '@/features/workout/plan';
import { rulesSession } from '@/features/workout/rules';
import { SetKeypad, keypadRoom } from '@/features/workout/SetKeypad';
import { usePinnedNotes } from '@/features/workout/usePinnedNotes';
import { ExerciseNotesSheet, ExercisePicker } from '@/features/workout/WorkoutSheets';
import type { ChangeExercises } from '@/features/workoutEditor/ExercisesStep';
import { type ExerciseStep, ExerciseSteps } from '@/features/workoutEditor/ExerciseSteps';
import { t } from '@/l10n';
import type { Exercise, WorkoutExercise, WorkoutSession } from '@/models/training';
import { PathStack, usePath } from '@/navigation';

import { asPlanned } from './edit';
import { ExerciseEditor } from './ExerciseEditor';
import { useSessionEdit } from './useSessionEdit';

type SheetKind = { of: 'add' } | { of: 'swap' | 'notes' | 'equipment' | 'settings'; exercise: WorkoutExercise };

/** A finished workout, to correct: its notes, exercises and sets. */
export function EditWorkout({ session, onClose }: { session: WorkoutSession; onClose: () => void }) {
  const { work, lastOf, isChanged, save } = useSessionEdit(session);
  const { tracker, surroundings, dispatch } = work;
  const { exercises } = tracker.session;
  const { pinnedNotes } = usePinnedNotes();
  const path = usePath<ExerciseStep>();
  const notes = useNativeState(session.notes ?? '');
  const letters = supersetLetters(rulesSession(tracker.session).exercises);

  const [isPresented, setIsPresented] = useState(false);
  // Outlives the sheet's closing, so it doesn't empty on its way out.
  const [sheet, setSheet] = useState<SheetKind>();
  const present = (next: SheetKind) => {
    dispatch({ type: 'closeKeypad' });
    setSheet(next);
    setIsPresented(true);
  };
  const dismiss = () => setIsPresented(false);
  const afterClose = useRef<() => void>(undefined);

  const close = async () => {
    if (!isChanged || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  /** Its logged sets move to the replacement, unless that is measured differently. */
  const swap = async (exercise: WorkoutExercise, replacement: Exercise) => {
    const keepsLogged = measuresAlike(exercise, replacement);
    const losesSets = !keepsLogged && exercise.sets.some(({ completedAt }) => completedAt);
    const message = t('sessionMeasuredDifferently', { replacement: replacement.name, current: exercise.name });
    if (losesSets && !(await confirmed(t('sessionDiscardLoggedSetsTitle'), message, t('sessionSwapAndDiscard')))) return;
    dispatch({ type: 'swapInPlace', exerciseId: exercise.id, replacement, keepsLogged });
  };

  // The plan editor's own screens change the targets.
  const planned = useMemo(
    () => exercises.flatMap((exercise) => {
      const own = surroundings.library.get(exercise.templateId);
      return own ? [asPlanned(exercise, own)] : [];
    }),
    [exercises, surroundings.library],
  );
  const changeTargets: ChangeExercises = (change) =>
    change(planned).forEach((next) => {
      const current = planned.find(({ id }) => id === next.id);
      if (current && current.setTargets !== next.setTargets) dispatch({ type: 'setTargets', exerciseId: next.id, targets: next.setTargets });
    });

  const sheetContent = () => {
    switch (sheet?.of) {
      case 'add':
        return (
          <ExercisePicker
            onClose={dismiss}
            onPick={(picked) => {
              dispatch({ type: 'addExercises', exercises: picked });
              dismiss();
            }}
          />
        );
      case 'swap': {
        const { exercise } = sheet;
        return (
          <ExercisePicker
            alternatives={exercise.substituteExerciseIds ?? []}
            onClose={dismiss}
            onPick={([replacement]) => {
              if (replacement) afterClose.current = () => void swap(exercise, replacement);
              dismiss();
            }}
          />
        );
      }
      case 'notes': {
        const { exercise } = sheet;
        return (
          <ExerciseNotesSheet
            exercise={exercise}
            lastTime={lastOf(exercise)?.notes?.trim()}
            onSave={(text) => dispatch({ type: 'exerciseNotes', exerciseId: exercise.id, text })}
            onClose={dismiss}
          />
        );
      }
      case 'equipment': {
        const { exercise } = sheet;
        const refit = () => dispatch({ type: 'refit', exerciseId: exercise.id });
        return <EquipmentSheet work={work} exercise={exercise} onGymEdited={() => void (afterClose.current = refit)} onClose={dismiss} />;
      }
      case 'settings': {
        const own = surroundings.library.get(sheet.exercise.templateId);
        return own ? <ExerciseSettingsSheet work={work} exercise={sheet.exercise} own={own} onClose={dismiss} /> : null;
      }
      default:
        return null;
    }
  };

  return (
    <SheetLock isLocked={isChanged}>
      <BottomSheet
        isPresented={isPresented}
        onIsPresentedChange={setIsPresented}
        onDismiss={() => {
          afterClose.current?.();
          afterClose.current = undefined;
        }}
        anchor={
          <PathStack path={path} render={(at) => <ExerciseSteps at={at} exercises={planned} isSession onChange={changeTargets} push={path.push} pop={path.pop} />}>
            <Toolbar modifiers={[navigationTitle(session.name), navigationBarTitleDisplayMode('inline')]}>
              <ZStack alignment="bottom" modifiers={[background(Colors.canvas, { ignoresSafeAreaEdges: 'all' })]}>
                <List modifiers={[scrollIndicators('hidden'), scrollDismissesKeyboard('interactively')]}>
                  <Section title={t('sessionNotesLabel')}>
                    <TextField
                      text={notes}
                      axis="vertical"
                      placeholder={t('sessionNotesPrompt')}
                      onTextChange={(text) => dispatch({ type: 'workoutNotes', text })}
                      onFocusChange={(isFocused) => isFocused && dispatch({ type: 'closeKeypad' })}
                      modifiers={[lineLimit({ min: 3, max: 8 }), accessibilityLabel(t('sessionNotesLabel'))]}
                    />
                  </Section>
                  <Section
                    header={
                      <HStack>
                        <Text>{t('exerciseDetailsHeader')}</Text>
                        <Spacer />
                        <QuietButton
                          label={t('editorAddExercise')}
                          systemImage={Symbol.add}
                          onPress={() => present({ of: 'add' })}
                          modifiers={[labelStyle('iconOnly'), buttonBorderShape('circle')]}
                        />
                      </HStack>
                    }>
                    {exercises.map((exercise) => (
                      <ExerciseEditor
                        key={exercise.id}
                        work={work}
                        exercise={exercise}
                        last={lastOf(exercise)}
                        letter={letters.get(exercise.supersetGroupId ?? '')}
                        pinnedNote={pinnedNotes[exercise.templateId]}
                        onNotes={() => present({ of: 'notes', exercise })}
                        onTargets={() => {
                          dispatch({ type: 'closeKeypad' });
                          path.push({ step: 'targets', id: exercise.id });
                        }}
                        onSwap={() => present({ of: 'swap', exercise })}
                        onEquipment={() => present({ of: 'equipment', exercise })}
                        onSettings={() => present({ of: 'settings', exercise })}
                      />
                    ))}
                  </Section>
                  {tracker.keypad ? (
                    <Section>
                      <Spacer modifiers={[frame({ height: keypadRoom }), listRowBackground(Colors.clear), listRowSeparator('hidden')]} />
                    </Section>
                  ) : null}
                </List>
                {tracker.keypad ? <SetKeypad work={work} /> : null}
              </ZStack>
              <Toolbar.Content>
                <ToolbarItem placement="cancellationAction">
                  <Button role="close" onPress={() => void close()} />
                </ToolbarItem>
                <ToolbarItem placement="confirmationAction">
                  <Button
                    label={t('trackerSave')}
                    systemImage={Symbol.selected}
                    onPress={() => void save().then((isSaved) => isSaved && onClose())}
                    modifiers={[disabled(!isChanged)]}
                  />
                </ToolbarItem>
              </Toolbar.Content>
            </Toolbar>
          </PathStack>
        }>
        {sheetContent()}
      </BottomSheet>
    </SheetLock>
  );
}
