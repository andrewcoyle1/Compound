import { BottomSheet, Button, Divider, Group, Menu, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { labelStyle, presentationDetents, tint } from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { confirmed } from '@/confirm';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { dayKeyOf } from '@/day';
import { CallToActionButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Spacing } from '@/design/tokens';
import { SheetLock } from '@/design/views';
import { moved } from '@/features/nutrition/createRecipe';
import { badLink } from '@/features/workoutEditor/editor';
import { type ChangeExercises, ExercisesStep } from '@/features/workoutEditor/ExercisesStep';
import { type ExerciseStep, ExerciseSteps } from '@/features/workoutEditor/ExerciseSteps';
import { SendToFriends } from '@/features/sharing/SendToFriends';
import { t } from '@/l10n';
import type { Mesocycle } from '@/models/training';
import { PathStack, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { type DayNames, addingDay, hasWorkoutDay, isChanged, movingDays, newMesocycle, removingDay, renamingDay, settingExercises } from './mesocycleDesign';
import { DayBar, DeloadStep, IconStep, NameFirst, NameStep, OrderStep, SettingsStep, StyleStep } from './MesocycleSteps';
import { isRest } from './schedule';
import { useProgramActions } from './useProgramActions';

/** The mesocycle to change, open at one of its days, or none for a new one. */
export type OpenedMesocycle = { mesocycle?: Mesocycle; dayId?: string };

type SheetProps = {
  /** What is open, if anything. */
  opened: OpenedMesocycle | undefined;
  onClose: () => void;
  children: ReactNode;
};

/** Makes a mesocycle, or changes one, over the view given as `children`. */
export function MesocycleEditorSheet({ opened, onClose, children }: SheetProps) {
  return (
    <BottomSheet isPresented={opened !== undefined} onIsPresentedChange={(isOpen) => !isOpen && onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <MesocycleEditor {...opened} onClose={onClose} />
      </Group>
    </BottomSheet>
  );
}

type Pushed = { step: 'icon' | 'days' | 'settings' | 'name' | 'style' | 'order' | 'deload' | 'share' } | { step: 'dayName'; dayId: string } | ExerciseStep;

const dayNames: DayNames = {
  get restDay() {
    return t('programRestDay');
  },
  workout: (letter) => t('programWorkoutDayName', { letter }),
};

/** A new one's name and icon, then its days and how they run. */
function MesocycleEditor({ mesocycle, dayId, onClose }: OpenedMesocycle & { onClose: () => void }) {
  const { uid, profile } = useUserData();
  const { save, activate, deleteMesocycle } = useProgramActions();
  // As it was on opening, which is what closing would go back to.
  const [opened] = useState(() => mesocycle ?? newMesocycle(dayKeyOf(new Date()), dayNames, { uid, now: new Date(), newId }));
  const [isNew] = useState(mesocycle === undefined);
  const [draft, setDraft] = useState(opened);
  const [selected, setSelected] = useState(dayId);
  const path = usePath<Pushed>();
  const { workoutTemplates: days, name } = draft;
  const day = days.find(({ workoutId }) => workoutId === selected) ?? days[0]!;
  const change = (fields: Partial<Mesocycle>) => setDraft((current) => ({ ...current, ...fields }));
  const changeExercises: ChangeExercises = (update) => setDraft((current) => settingExercises(current, day.workoutId, update, dayNames));
  const isActive = opened.id === profile.submittedActiveMesocycleId;
  const canSave = hasWorkoutDay(draft);

  const close = async () => {
    if (!isChanged(draft, opened) || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  const closeButton = (
    <ToolbarItem placement="cancellationAction">
      <Button role="close" onPress={() => void close()} />
    </ToolbarItem>
  );

  const finish = async (write: (mesocycle: Mesocycle) => Promise<boolean>) => {
    const wrong = badLink(days.flatMap(({ exercises }) => exercises));
    if (wrong) return tellFailure(wrong.exercise.name, t('editorLinkError'));
    if (await write(draft)) onClose();
  };

  const remove = async () => {
    if (!isRest(day) && !(await confirmed(t('programDeleteNamed', { name: day.name }), undefined, t('programRemoveDay')))) return;
    setDraft((current) => removingDay(current, day.workoutId, dayNames));
    setSelected(undefined);
  };

  const daysStep = () => (
    <ExercisesStep
      title={t(isNew ? 'programCreateMesocycle' : 'programEditMesocycle')}
      dayId={day.workoutId}
      exercises={day.exercises}
      onChange={changeExercises}
      onAdd={() => path.push({ step: 'add' })}
      onOpen={(id) => path.push({ step: 'targets', id })}
      bar={
        <DayBar
          mesocycle={draft}
          selected={day.workoutId}
          onSelect={setSelected}
          onAdd={() => {
            const id = newId();
            setDraft((current) => addingDay(current, dayNames, { now: new Date(), newId: () => id }));
            setSelected(id);
          }}
          onRemove={() => void remove()}
          onRename={() => path.push({ step: 'dayName', dayId: day.workoutId })}
        />
      }
      close={isNew ? undefined : closeButton}
      items={
        <>
          {isNew ? null : (
            <ToolbarItem placement="topBarTrailing">
              <Menu label={t('programMore')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
                <Button label={t('shareWithFriends')} systemImage={Symbol.share} onPress={() => path.push({ step: 'share' })} />
                <Divider />
                <Button
                  label={t('programDeleteMesocycle')}
                  systemImage={Symbol.delete}
                  role="destructive"
                  onPress={() => void deleteMesocycle(opened).then((isGone) => isGone && onClose())}
                />
              </Menu>
            </ToolbarItem>
          )}
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('programMesocycleSettingsLabel')} systemImage={Symbol.settings} onPress={() => path.push({ step: 'settings' })} modifiers={[labelStyle('iconOnly')]} />
          </ToolbarItem>
        </>
      }
      button={
        <VStack spacing={Spacing.s}>
          {isActive ? null : <CallToActionButton label={t('programActivateMesocycle')} isDisabled={!canSave} onPress={() => void finish(activate)} />}
          <CallToActionButton label={t('programSaveMesocycle')} isPrimary={isActive} isDisabled={!canSave} onPress={() => void finish(save)} />
        </VStack>
      }
    />
  );

  const render = (pushed: Pushed) => {
    switch (pushed.step) {
      case 'icon':
        return <IconStep mesocycle={draft} onChange={change} onContinue={() => path.push({ step: 'days' })} />;
      case 'days':
        return daysStep();
      case 'share':
        // What is saved, not what is half changed here.
        return opened ? <SendToFriends plan={{ kind: 'mesocycle', payload: opened }} onDone={path.pop} /> : null;
      case 'settings':
        return <SettingsStep mesocycle={draft} onChange={change} onOpen={(step) => path.push({ step })} />;
      case 'name':
        return <NameStep title={t('programName')} name={name} label={t('programMesocycleNameHint')} onChange={(next) => change({ name: next })} />;
      case 'dayName': {
        const renamed = days.find(({ workoutId }) => workoutId === pushed.dayId);
        return renamed ? (
          <NameStep
            title={t('programRenameDayTitle')}
            name={renamed.name}
            label={t('programDayNameHint')}
            onChange={(next) => setDraft((current) => renamingDay(current, pushed.dayId, next))}
          />
        ) : null;
      }
      case 'style':
        return <StyleStep mesocycle={draft} onChange={change} />;
      case 'order':
        return <OrderStep mesocycle={draft} onMove={(from, to) => setDraft((current) => movingDays(current, moved(current.workoutTemplates, from, to), dayNames))} />;
      case 'deload':
        return <DeloadStep selected={draft.deload} onChange={(deload) => change({ deload })} />;
      default:
        return <ExerciseSteps at={pushed} exercises={day.exercises} onChange={changeExercises} push={path.push} pop={path.pop} />;
    }
  };

  return (
    <SheetLock isLocked={isChanged(draft, opened)}>
      <PathStack path={path} render={render}>
        {isNew ? (
          <NameFirst name={name} onChange={(next) => change({ name: next })} onContinue={() => name.trim() && path.push({ step: 'icon' })} close={closeButton} />
        ) : (
          daysStep()
        )}
      </PathStack>
    </SheetLock>
  );
}
