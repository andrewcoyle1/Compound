import { BottomSheet, Button, Group, List, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, presentationDetents, scrollDismissesKeyboard, tint } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactElement, type ReactNode, useEffect, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton } from '@/design/components';
import { Colors } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import { type MessageKey, t } from '@/l10n';
import { type Exercise, exercise as model } from '@/models/training';
import { PathStack, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { DetailsStep, EquipmentPicker, EquipmentStep, MusclesStep, NameStep, ReviewStep } from './CreateExerciseSteps';
import { type EquipmentPart, type ExerciseFormStep, copiedExercise, createdExercise, emptyExercise, hasExerciseChanges, isStepDone, togglingEquipment } from './exerciseForm';

export type PushedStep = Exclude<ExerciseFormStep, 'name'>;

type CreateExerciseProps = {
  onClose: () => void;
  /** Given the new exercise, before it closes. */
  onCreated?: (exercise: Exercise) => void;
  /** An exercise to start from a copy of. */
  copyOf?: Exercise;
  /** A step to open at instead of the first, for a picture of it. */
  opensOn?: PushedStep;
};

/** Makes an exercise over the view given as `children`. */
export function CreateExerciseSheet({ isPresented, children, ...flow }: CreateExerciseProps & { isPresented: boolean; children: ReactNode }) {
  return (
    <BottomSheet isPresented={isPresented} onIsPresentedChange={(isOpen) => !isOpen && flow.onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <CreateExercise {...flow} />
      </Group>
    </BottomSheet>
  );
}

const titles = {
  name: 'createExerciseTitle',
  muscles: 'createExerciseSelectMuscles',
  equipment: 'createExerciseSelectEquipment',
  details: 'createExerciseFinalDetails',
  review: 'createExerciseSave',
} as const satisfies Record<ExerciseFormStep, MessageKey>;

type Pushed = { step: PushedStep } | { step: 'pick'; variationId: string; part: EquipmentPart };

/** Five steps over one form, so going back and on again loses nothing. */
function CreateExercise({ onClose, onCreated, copyOf, opensOn }: CreateExerciseProps) {
  const { uid, store } = useUserData();
  const [opened] = useState(() => (copyOf ? copiedExercise(copyOf, t('exerciseCopyName', { name: copyOf.name }), newId()) : emptyExercise(newId())));
  const [form, setForm] = useState(opened);
  const isChanged = hasExerciseChanges(form, opened);
  const path = usePath<Pushed>();
  const isSaving = useRef(false);
  const { push } = path;
  useEffect(() => {
    if (opensOn) push({ step: opensOn });
  }, [opensOn, push]);

  const close = async () => {
    if (!isChanged || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };

  const create = async () => {
    const made = createdExercise(form, { id: newId(), uid, now: new Date() });
    if (!made || isSaving.current) return;
    isSaving.current = true;
    try {
      await store.merge(`${paths.exercises}/${made.id}`, model.encode(made));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('CreateExercise_Success');
      onCreated?.(made);
      onClose();
    } catch (error) {
      reportError('Could not create an exercise', error);
      tellFailure(t('createExerciseFailed'), t('editorTryAgain'));
    } finally {
      isSaving.current = false;
    }
  };

  const next = (from: ExerciseFormStep, to: PushedStep) => (
    <CallToActionButton label={t('createExerciseNext')} isDisabled={!isStepDone(from, form)} onPress={() => path.push({ step: to })} />
  );

  const render = (pushed: Pushed) => {
    switch (pushed.step) {
      case 'muscles': {
        const hasMuscles = Object.keys(form.muscleGroups).length > 0;
        return (
          <StepScreen
            step="muscles"
            button={<CallToActionButton label={t(hasMuscles ? 'createExerciseNext' : 'createExerciseSkip')} isPrimary={hasMuscles} onPress={() => path.push({ step: 'equipment' })} />}
            item={
              hasMuscles ? (
                <ToolbarItem placement="topBarTrailing">
                  <Button label={t('createExerciseReset')} onPress={() => setForm((current) => ({ ...current, muscleGroups: {} }))} />
                </ToolbarItem>
              ) : undefined
            }>
            <MusclesStep form={form} onChange={setForm} />
          </StepScreen>
        );
      }
      case 'equipment':
        return (
          <StepScreen step="equipment" button={next('equipment', 'details')}>
            <EquipmentStep form={form} onChange={setForm} onPick={(variationId, part) => path.push({ step: 'pick', variationId, part })} />
          </StepScreen>
        );
      case 'pick': {
        const { variationId, part } = pushed;
        const variation = form.variations.find(({ id }) => id === variationId);
        return variation ? <EquipmentPicker part={part} chosen={variation[part]} onToggle={(ref) => setForm((current) => togglingEquipment(current, variationId, part, ref))} /> : null;
      }
      case 'details':
        return (
          <StepScreen step="details" button={next('details', 'review')}>
            <DetailsStep form={form} onChange={setForm} />
          </StepScreen>
        );
      case 'review':
        return (
          <StepScreen step="review" button={<CallToActionButton label={t('createExerciseCreate')} onPress={() => void create()} />}>
            <ReviewStep form={form} />
          </StepScreen>
        );
    }
  };

  return (
    <SheetLock isLocked={isChanged}>
      <PathStack path={path} render={render}>
        <StepScreen
          step="name"
          button={next('name', 'muscles')}
          item={
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
          }>
          <NameStep form={form} onChange={setForm} />
        </StepScreen>
      </PathStack>
    </SheetLock>
  );
}

function StepScreen({ step, button, item, children }: { step: ExerciseFormStep; button: ReactElement; item?: ReactElement; children: ReactNode }) {
  return (
    <Toolbar modifiers={[navigationTitle(t(titles[step])), navigationBarTitleDisplayMode('inline')]}>
      <FootButton button={button}>
        <List modifiers={[scrollDismissesKeyboard('interactively')]}>{children}</List>
      </FootButton>
      {item ? <Toolbar.Content>{item}</Toolbar.Content> : null}
    </Toolbar>
  );
}
