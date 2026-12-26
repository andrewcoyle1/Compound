import { Button, Image, List, NavigationStack, Section, Text, TextField, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityLabel, disabled, foregroundStyle, lineLimit, navigationBarTitleDisplayMode, navigationTitle, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { Symbol } from '@/design/symbols';
import { Colors, Ink, Type } from '@/design/tokens';
import { SheetLock } from '@/design/views';
import { ExerciseList } from '@/features/library/ExercisesScreen';
import { t } from '@/l10n';
import type { Exercise } from '@/models/training';

export type NoteField = { label: string; initial: string; footer?: string; /** What was written last time, over the field. */ lastTime?: string };

type NotesSheetProps = { title: string; saveLabel: string; fields: readonly NoteField[]; onSave: (texts: string[]) => void; onClose: () => void };

/** One field a note. A swipe can't lose what was written. */
export function NotesSheet({ title, saveLabel, fields, onSave, onClose }: NotesSheetProps) {
  const [texts, setTexts] = useState(() => fields.map(({ initial }) => initial));
  return (
    <SheetLock isLocked={texts.some((text, index) => text !== fields[index]!.initial)}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
          <List>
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
  const [chosen, setChosen] = useState<Exercise[]>([]);
  const isSwap = alternatives !== undefined;
  const isChosen = ({ id }: Exercise) => chosen.some((one) => one.id === id);
  const toggle = (exercise: Exercise) => setChosen((current) => (isChosen(exercise) ? current.filter(({ id }) => id !== exercise.id) : [...current, exercise]));
  return (
    <NavigationStack modifiers={[tint(Colors.accent)]}>
      <Toolbar modifiers={[navigationTitle(t(isSwap ? 'swapExerciseTitle' : 'trackerAddExercise')), navigationBarTitleDisplayMode('inline')]}>
        <ExerciseList
          onPress={(exercise) => (isSwap ? onPick([exercise]) : toggle(exercise))}
          first={isSwap ? { title: t('swapPlannedAlternatives'), ids: alternatives } : undefined}
          accessoryFor={(exercise) => (isSwap ? <Text>{''}</Text> : <Tick isOn={isChosen(exercise)} />)}
        />
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
          {isSwap ? null : (
            <ToolbarItem placement="confirmationAction">
              <Button label={t('trackerAddExercise')} systemImage={Symbol.selected} onPress={() => onPick(chosen)} modifiers={[disabled(chosen.length === 0)]} />
            </ToolbarItem>
          )}
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}

const Tick = ({ isOn }: { isOn: boolean }) => (
  <Image
    systemName={isOn ? Symbol.success : Symbol.notDone}
    modifiers={[Type.doneMark, foregroundStyle(isOn ? Colors.accent : Ink.tertiary), ...(isOn ? [accessibilityAddTraits(['isSelected'])] : [])]}
  />
);
