import { Button, Image, List, NavigationStack, Section, Text, TextField, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityLabel, disabled, foregroundStyle, lineLimit, navigationBarTitleDisplayMode, navigationTitle, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { Symbol } from '@/design/symbols';
import { Colors, Ink, Type } from '@/design/tokens';
import { SheetLock } from '@/design/views';
import { CreateExerciseSheet } from '@/features/createExercise/CreateExerciseSheet';
import { ExerciseList } from '@/features/library/ExercisesScreen';
import { t } from '@/l10n';
import type { Exercise, WorkoutExercise } from '@/models/training';

import { usePinnedNotes } from './usePinnedNotes';

export type NoteField = { label: string; initial: string; footer?: string; /** What was written last time, over the field. */ lastTime?: string };

type NotesSheetProps = { title: string; /** Said over the fields. */ message?: string; saveLabel: string; fields: readonly NoteField[]; onSave: (texts: string[]) => void; onClose: () => void };

/** One field a note. A swipe can't lose what was written. */
export function NotesSheet({ title, message, saveLabel, fields, onSave, onClose }: NotesSheetProps) {
  const [texts, setTexts] = useState(() => fields.map(({ initial }) => initial));
  return (
    <SheetLock isLocked={texts.some((text, index) => text !== fields[index]!.initial)}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
          <List>
            {message ? (
              <Section>
                <Text>{message}</Text>
              </Section>
            ) : null}
            {fields.map(({ label, initial, footer, lastTime }, index) => (
              <Section key={label} title={label} footer={footer ? <Text>{footer}</Text> : undefined}>
                {lastTime ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('trackerLastTimeNote', { note: lastTime })}</Text> : null}
                <Note label={label} initial={initial} onTextChange={(text) => setTexts((current) => current.map((one, i) => (i === index ? text : one)))} />
              </Section>
            ))}
          </List>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={onClose} />
            </ToolbarItem>
            <ToolbarItem placement="confirmationAction">
              <Button label={saveLabel} systemImage={Symbol.selected} onPress={() => onSave(texts)} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </SheetLock>
  );
}

type ExerciseNotesProps = { exercise: WorkoutExercise; /** What was noted in the workout before. */ lastTime?: string; onSave: (text: string) => void; onClose: () => void };

/** An exercise's note for this workout, and the one kept for it wherever it is done, which is saved at once. */
export function ExerciseNotesSheet({ exercise: { templateId, name, notes }, lastTime, onSave, onClose }: ExerciseNotesProps) {
  const { pinnedNotes, pin } = usePinnedNotes();
  const pinned = pinnedNotes[templateId] ?? '';
  return (
    <NotesSheet
      title={name}
      saveLabel={t('trackerSave')}
      fields={[
        { label: t('trackerSessionNote'), initial: notes ?? '', footer: t('trackerSessionNoteFooter'), lastTime },
        { label: t('trackerExerciseNote'), initial: pinned, footer: t('trackerExerciseNoteFooter') },
      ]}
      onClose={onClose}
      onSave={([text = '', always = '']) => {
        onSave(text);
        if (always.trim() !== pinned.trim()) pin(templateId, always.trim());
        onClose();
      }}
    />
  );
}

function Note({ label, initial, onTextChange }: { label: string; initial: string; onTextChange: (text: string) => void }) {
  const text = useNativeState(initial);
  return <TextField text={text} axis="vertical" placeholder={label} onTextChange={onTextChange} modifiers={[lineLimit({ min: 3, max: 8 }), accessibilityLabel(label)]} />;
}

type PickerProps = {
  onPick: (exercises: Exercise[]) => void;
  onClose: () => void;
  /** Swapping: one tap picks, and the plan's alternatives come first. */
  alternatives?: readonly string[];
};

/** The library, to add exercises to the workout or swap one. */
export function ExercisePicker({ onPick, onClose, alternatives }: PickerProps) {
  if (!alternatives) {
    return (
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <ExerciseChoice title={t('trackerAddExercise')} onPick={onPick} onClose={onClose} />
      </NavigationStack>
    );
  }
  return (
    <NavigationStack modifiers={[tint(Colors.accent)]}>
      <Toolbar modifiers={[navigationTitle(t('swapExerciseTitle')), navigationBarTitleDisplayMode('inline')]}>
        <ExerciseList
          onPress={(exercise) => onPick([exercise])}
          first={{ title: t('swapPlannedAlternatives'), ids: alternatives }}
          accessoryFor={() => <Text>{''}</Text>}
        />
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}

type ExerciseChoiceProps = {
  title: string;
  onPick: (exercises: Exercise[]) => void;
  /** Missing on a screen that has a Back button. */
  onClose?: () => void;
  /** Ones already there, which stay ticked. */
  included?: readonly string[];
};

/** The library, ticking any number to add at once. A new exercise made from it comes back ticked. */
export function ExerciseChoice({ title, onPick, onClose, included = [] }: ExerciseChoiceProps) {
  const [chosen, setChosen] = useState<Exercise[]>([]);
  const [isCreating, setIsCreating] = useState(false);
  const isChosen = ({ id }: Exercise) => chosen.some((one) => one.id === id);
  const toggle = (exercise: Exercise) => {
    if (included.includes(exercise.id)) return;
    setChosen((current) => (isChosen(exercise) ? current.filter(({ id }) => id !== exercise.id) : [...current, exercise]));
  };
  const add = () => {
    onPick(chosen);
    setChosen([]);
  };
  return (
    <CreateExerciseSheet isPresented={isCreating} onClose={() => setIsCreating(false)} onCreated={(made) => setChosen((current) => [...current, made])}>
      <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
        <ExerciseList
          onPress={toggle}
          accessoryFor={(exercise) => <Tick isOn={included.includes(exercise.id) || isChosen(exercise)} />}
          onCreate={() => setIsCreating(true)}
        />
        <Toolbar.Content>
          {onClose ? (
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={onClose} />
            </ToolbarItem>
          ) : null}
          <ToolbarItem placement="confirmationAction">
            <Button label={title} systemImage={Symbol.selected} onPress={add} modifiers={[disabled(chosen.length === 0)]} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </CreateExerciseSheet>
  );
}

const Tick = ({ isOn }: { isOn: boolean }) => (
  <Image
    systemName={isOn ? Symbol.success : Symbol.notDone}
    modifiers={[Type.doneMark, foregroundStyle(isOn ? Colors.accent : Ink.tertiary), ...(isOn ? [accessibilityAddTraits(['isSelected'])] : [])]}
  />
);
