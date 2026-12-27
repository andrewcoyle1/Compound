import { Button, HStack, List, Menu, Picker, Section, SwipeActions, Text, TextField, Toolbar, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityHidden, accessibilityLabel, accessibilityValue, autocorrectionDisabled, background, buttonStyle, contentShape, foregroundStyle, frame, keyboardType,
  labelStyle, lineLimit, listRowSeparator, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, padding, scrollDismissesKeyboard, shapes, tag,
  textFieldStyle, textInputAutocapitalization,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { newId } from '@/data/newId';
import { Chevron, Chip, IconLine, ListRow, ListRowButton, Spacer } from '@/design/components';
import { PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { Exercise, SetTarget, WorkoutSettings, WorkoutTemplateExercise } from '@/models/training';

import { addingSet, deletingSet, isLinkFine, kindOf, restChoices, rirChoices, targetsFrom, typedReps, warmUpChoices, withTargets } from './editor';
import { automatic, kindChip, kindName, rirText, setSummary, weeksSummary, weeksText } from './text';

export type ChangeExercise = (change: (exercise: WorkoutTemplateExercise) => WorkoutTemplateExercise) => void;

type TargetsStepProps = {
  exercise: WorkoutTemplateExercise;
  /** Edits the targets that start in this week, and nothing else. */
  week?: number;
  /** Missing until they are read. */
  settings?: WorkoutSettings;
  library: readonly Exercise[];
  /** In a workout and not a plan, where only its sets are asked for. */
  isSession?: boolean;
  onChange: ChangeExercise;
  onOpen: (step: { step: 'setPlan'; setId: string } | { step: 'weeks' } | { step: 'substitutes' }) => void;
};

/** What an exercise asks for: its sets, and how it is done. */
export function TargetsStep({ exercise, week, settings, library, isSession = false, onChange, onOpen }: TargetsStepProps) {
  const targets = targetsFrom(exercise, week);
  const change = (update: (all: readonly SetTarget[]) => SetTarget[]) => onChange((current) => withTargets(current, week, update));
  const { name } = exercise.exercise;
  return (
    <Toolbar modifiers={[navigationTitle(week === undefined ? name : weeksText(week)), navigationBarTitleDisplayMode('inline')]}>
      <List modifiers={[scrollDismissesKeyboard('interactively')]}>
        <Section title={week === undefined ? t('editorTargets') : name}>
          <Headings />
          {targets.map((target) => (
            <SwipeActions key={target.id}>
              <VStack alignment="leading" spacing={0} modifiers={[listRowSeparator('hidden', 'bottom')]}>
                <SetFields target={target} onChange={(next) => change((all) => all.map((one) => (one.id === target.id ? { ...one, ...next } : one)))} />
                {settings?.setPlanning ? <SetPlanButton target={target} settings={settings} onPress={() => onOpen({ step: 'setPlan', setId: target.id })} /> : null}
              </VStack>
              <SwipeActions.Actions edge="trailing">
                <Button label={t('editorDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => change((all) => deletingSet(all, target.id))} modifiers={[labelStyle('iconOnly')]} />
              </SwipeActions.Actions>
            </SwipeActions>
          ))}
          <Button label={t('editorAddSet')} systemImage={Symbol.add} onPress={() => change((all) => addingSet(all, newId))} modifiers={[accessibilityLabel(t('editorAddSetLabel'))]} />
        </Section>
        {week === undefined && !isSession ? (
          <>
            <Plan exercise={exercise} onChange={onChange} onOpenWeeks={() => onOpen({ step: 'weeks' })} />
            <Substitutions exercise={exercise} library={library} onChange={onChange} onAdd={() => onOpen({ step: 'substitutes' })} />
            <Section>
              <ToggleRow
                title={t('editorSetRestTimers')}
                subtitle={t('editorSetRestTimersSubtitle')}
                systemImage={Symbol.rest}
                isOn={exercise.setRestTimers}
                onChange={(setRestTimers) => onChange((current) => ({ ...current, setRestTimers }))}
              />
            </Section>
          </>
        ) : null}
      </List>
    </Toolbar>
  );
}

const column = frame({ width: ControlSize.row });

/** Each field names its own column and set, so these would only be read twice. */
const Headings = () => (
  <HStack modifiers={[Type.label, foregroundStyle(Ink.secondary), accessibilityHidden(true)]}>
    <Text modifiers={[column]}>{t('trackerColumnSet')}</Text>
    <Text modifiers={[frame({ maxWidth: Infinity })]}>{t('editorRepsMin')}</Text>
    <Text modifiers={[frame({ maxWidth: Infinity })]}>{t('editorRepsMax')}</Text>
    <Text modifiers={[column]}>{t('editorRir')}</Text>
  </HStack>
);

const Badge = ({ text, label }: { text: string; label?: string }) => (
  <Text
    modifiers={[
      Type.rowDetail, monospacedDigit(), padding({ horizontal: Spacing.s, vertical: Spacing.xs }), background(Tinted.secondary, shapes.capsule()), column,
      ...(label ? [accessibilityLabel(label)] : []),
    ]}>
    {text}
  </Text>
);

type SetFieldsProps = { target: SetTarget; onChange: (change: Partial<SetTarget>) => void };

function SetFields({ target: { setNumber: number, minReps, maxReps, rirTarget }, onChange }: SetFieldsProps) {
  const rir = rirTarget === undefined ? undefined : rirText(rirTarget);
  return (
    <HStack>
      <Badge text={formatNumber(number)} label={t('editorSetNumber', { number })} />
      <RepsField label={t('editorMinRepsLabel', { number })} reps={minReps} onChange={(reps) => onChange({ minReps: reps })} />
      <RepsField label={t('editorMaxRepsLabel', { number })} reps={maxReps} onChange={(reps) => onChange({ maxReps: reps })} />
      <Menu
        label={<Badge text={rir ?? format.placeholder} />}
        modifiers={[buttonStyle('plain'), accessibilityLabel(t('editorRirLabel', { number })), accessibilityValue(rir ?? t('editorNone'))]}>
        <Picker label={t('editorRepsInReserve')} selection={rirTarget ?? none} onSelectionChange={(value: number) => onChange({ rirTarget: value === none ? undefined : value })}>
          {[none, ...rirChoices].map((choice) => (
            <Text key={choice} modifiers={[tag(choice)]}>
              {choice === none ? t('editorNone') : rirText(choice)}
            </Text>
          ))}
        </Picker>
      </Menu>
    </HStack>
  );
}

/** A menu's tag for no choice: a tag can't be missing. */
const none = -1;

function RepsField({ label, reps, onChange }: { label: string; reps?: number; onChange: (reps?: number) => void }) {
  const text = useNativeState(reps === undefined ? '' : String(reps));
  return (
    <TextField
      text={text}
      placeholder={t('editorOptional')}
      onTextChange={(typed) => onChange(typedReps(typed))}
      onFocusChange={(isFocused) => {
        // What was typed can be out of range, or no number.
        if (!isFocused) text.value = String(typedReps(text.value) ?? '');
      }}
      modifiers={[keyboardType('ascii-capable-number-pad'), textFieldStyle('roundedBorder'), accessibilityLabel(label)]}
    />
  );
}

function SetPlanButton({ target, settings, onPress }: { target: SetTarget; settings: WorkoutSettings; onPress: () => void }) {
  const chip = kindChip(target);
  const summary = setSummary(target, settings);
  const kind = kindName(kindOf(target));
  const detail = [Type.rowDetail, foregroundStyle(Ink.secondary)];
  return (
    <Button
      onPress={onPress}
      modifiers={[buttonStyle('plain'), accessibilityLabel(t('editorSetKindLabel', { number: target.setNumber, kind })), ...(summary ? [accessibilityValue(summary)] : [])]}>
      <HStack spacing={Spacing.s} modifiers={[padding({ leading: ControlSize.row + Spacing.s }), frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        {chip ? <Chip text={chip} /> : <Text modifiers={detail}>{kind}</Text>}
        {summary ? <Text modifiers={detail}>{summary}</Text> : null}
        <Spacer />
        <Chevron />
      </HStack>
    </Button>
  );
}

function Plan({ exercise, onChange, onOpenWeeks }: { exercise: WorkoutTemplateExercise; onChange: ChangeExercise; onOpenWeeks: () => void }) {
  const { warmupSetCount, restSeconds } = exercise;
  const notes = useNativeState(exercise.notes ?? '');
  const link = useNativeState(exercise.linkUrl ?? '');
  const [isTypingLink, setIsTypingLink] = useState(false);
  const option = (value: number, label?: string) => ({ value, label: automatic(label) });
  return (
    <Section title={t('editorPlan')}>
      <PickerRow
        title={t('editorWarmupSets')}
        selected={warmupSetCount ?? none}
        options={[option(none), ...warmUpChoices(exercise).map((count) => option(count, formatNumber(count)))]}
        onChange={(count) => onChange((current) => ({ ...current, warmupSetCount: count === none ? undefined : count }))}
      />
      <PickerRow
        title={t('editorRest')}
        selected={restSeconds ?? none}
        options={[option(none), ...restChoices(exercise).map((seconds) => option(seconds, format.duration(seconds)))]}
        onChange={(seconds) => onChange((current) => ({ ...current, restSeconds: seconds === none ? undefined : seconds }))}
      />
      <TextField
        text={notes}
        axis="vertical"
        placeholder={t('editorNotes')}
        onTextChange={(typed) => onChange((current) => ({ ...current, notes: typed || undefined }))}
        modifiers={[lineLimit({ min: 2, max: 6 }), accessibilityLabel(t('editorNotes'))]}
      />
      <VStack alignment="leading" spacing={Spacing.xs}>
        <TextField
          text={link}
          placeholder={t('editorLink')}
          onTextChange={(typed) => onChange((current) => ({ ...current, linkUrl: typed || undefined }))}
          onFocusChange={setIsTypingLink}
          modifiers={[keyboardType('url'), textInputAutocapitalization('never'), autocorrectionDisabled(), accessibilityLabel(t('editorLink'))]}
        />
        {isTypingLink || isLinkFine(exercise) ? null : (
          <IconLine title={t('editorLinkError')} systemImage={Symbol.error} modifiers={[Type.label, foregroundStyle(Colors.danger)]} />
        )}
      </VStack>
      <ListRowButton title={t('editorWeeklyTargets')} subtitle={weeksSummary(exercise)} onPress={onOpenWeeks} />
    </Section>
  );
}

type SubstitutionsProps = { exercise: WorkoutTemplateExercise; library: readonly Exercise[]; onChange: ChangeExercise; onAdd: () => void };

function Substitutions({ exercise: { substituteExerciseIds }, library, onChange, onAdd }: SubstitutionsProps) {
  const substitutes = substituteExerciseIds.flatMap((id) => library.find((one) => one.id === id) ?? []);
  const remove = (id: string) => onChange((current) => ({ ...current, substituteExerciseIds: current.substituteExerciseIds.filter((one) => one !== id) }));
  return (
    <Section title={t('editorSubstitutions')}>
      {substitutes.map(({ id, name, imageUrl }) => (
        <SwipeActions key={id}>
          <ListRow title={name} picture={{ name, image: imageUrl }} />
          <SwipeActions.Actions edge="trailing">
            <Button label={t('editorRemove')} systemImage={Symbol.delete} role="destructive" onPress={() => remove(id)} modifiers={[labelStyle('iconOnly')]} />
          </SwipeActions.Actions>
        </SwipeActions>
      ))}
      <Button label={t('editorAddSubstitution')} systemImage={Symbol.add} onPress={onAdd} />
    </Section>
  );
}
