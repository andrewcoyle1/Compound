import { Button, DisclosureGroup, HStack, Image, Label, Menu, ScrollView, Section, Text, Toggle, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHint, accessibilityLabel, accessibilityValue, buttonBorderShape, buttonStyle, contentShape, disabled, foregroundStyle, frame, lineLimit,
  padding, shapes, toggleStyle,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { fullyCompletedSetCount, pairedSetCount } from '@maths';

import { confirmed } from '@/confirm';
import { bordered, ExerciseDisc, IconLine, Spacer } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { isPerSide, variationsOf } from '@/features/workout/load';
import { rulesExercise } from '@/features/workout/rules';
import { AddSetRow, SetRow, SetTableHeadings } from '@/features/workout/SetTable';
import type { Work } from '@/features/workout/useWorkout';
import { t } from '@/l10n';
import type { WorkoutExercise, WorkoutSet } from '@/models/training';

type ExerciseEditorProps = {
  work: Work;
  exercise: WorkoutExercise;
  /** The workout before this one, for the same exercise. */
  last?: WorkoutExercise;
  /** The superset it is in: "A". */
  letter?: string;
  /** The note kept for it wherever it is done. */
  pinnedNote?: string;
  onNotes: () => void;
  onTargets: () => void;
  onSwap: () => void;
  onEquipment: () => void;
  onSettings: () => void;
};

/** An exercise of a finished workout: a row that opens onto its sets, with what can be done to it over them. */
export function ExerciseEditor({ work, exercise, last, letter, pinnedNote, onNotes, ...opening }: ExerciseEditorProps) {
  const [isExpanded, setIsExpanded] = useState(true);
  const isFolded = ({ isWarmup, completedAt }: WorkoutSet) => isWarmup && completedAt !== undefined;
  const warmUps = exercise.sets.filter(isFolded);
  const row = (set: WorkoutSet) => <SetRow key={set.id} work={work} exercise={exercise} set={set} last={last} isNext={false} isMixed={false} />;
  return (
    <DisclosureGroup isExpanded={isExpanded} onIsExpandedChange={setIsExpanded}>
      <DisclosureGroup.Label>
        <Header exercise={exercise} letter={letter} pinnedNote={pinnedNote} onNotes={onNotes} />
      </DisclosureGroup.Label>
      <Actions work={work} exercise={exercise} {...opening} />
      <SetTableHeadings work={work} members={[exercise]} isMixed={false} />
      {warmUps.length > 0 ? (
        <DisclosureGroup>
          <DisclosureGroup.Label>
            <IconLine title={t('warmupCount', { count: warmUps.length })} systemImage={Symbol.success} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), padding({ leading: Spacing.l })]} />
          </DisclosureGroup.Label>
          {warmUps.map(row)}
        </DisclosureGroup>
      ) : null}
      {exercise.sets.filter((set) => !isFolded(set)).map(row)}
      <AddSetRow label={t('trackerAddSet')} onPress={() => work.dispatch({ type: 'addSet', exerciseIds: [exercise.id] })} />
    </DisclosureGroup>
  );
}

type HeaderProps = Pick<ExerciseEditorProps, 'exercise' | 'letter' | 'pinnedNote' | 'onNotes'>;

function Header({ exercise, letter, pinnedNote, onNotes }: HeaderProps) {
  const { name, imageName } = exercise;
  // In sets and not rows: three a side reads "Set 2/3".
  const working = rulesExercise(exercise).sets.filter(({ isWarmup }) => !isWarmup);
  const total = pairedSetCount(working);
  const done = fullyCompletedSetCount(working);
  const isDone = done === total;
  const note = exercise.notes?.trim();
  const pinned = pinnedNote?.trim();
  const detail = [Type.label, foregroundStyle(Ink.secondary), lineLimit(2)];
  return (
    <HStack spacing={Spacing.m}>
      <ExerciseDisc name={name} image={imageName} size={ControlSize.thumbnail} />
      <VStack alignment="leading" spacing={Spacing.xxs}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary)]}>{name}</Text>
        <HStack
          spacing={Spacing.xs}
          modifiers={[Type.label, foregroundStyle(isDone ? Ink.primary : Ink.secondary), accessibilityElement('combine'), ...(isDone ? [accessibilityValue(t('sessionAllSetsDone'))] : [])]}>
          {isDone ? <Image systemName={Symbol.success} modifiers={[Type.rowTitle, foregroundStyle(Colors.success)]} /> : null}
          <Text>{t('sessionSetProgress', { done: Math.min(done + 1, total), total })}</Text>
        </HStack>
        {letter ? <IconLine title={t('supersetLabel', { letter })} systemImage={Symbol.superset} modifiers={detail} /> : null}
        {pinned ? <IconLine title={pinned} systemImage={Symbol.pinnedNote} modifiers={detail} /> : null}
        {note ? <IconLine title={note} systemImage={Symbol.note} modifiers={detail} /> : null}
      </VStack>
      <Spacer />
      {/* Borderless, so a tap opens the notes and doesn't fold the row it is on. */}
      <Button onPress={onNotes} modifiers={[buttonStyle('borderless'), accessibilityLabel(`${t(note ? 'sessionEditNote' : 'sessionAddNote')}, ${name}`)]}>
        <Image systemName={note ? Symbol.note : Symbol.addNote} modifiers={[Type.rowTitle, frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]} />
      </Button>
    </HStack>
  );
}

type ActionsProps = Pick<ExerciseEditorProps, 'work' | 'exercise' | 'onTargets' | 'onSwap' | 'onEquipment' | 'onSettings'>;

/** What can be done to the exercise, as a row of chips. */
function Actions({ work: { tracker, surroundings, dispatch }, exercise, onTargets, onSwap, onEquipment, onSettings }: ActionsProps) {
  const { id: exerciseId, templateId, name, supersetGroupId, sets } = exercise;
  const own = surroundings.library.get(templateId);
  const others = tracker.session.exercises.filter(({ id }) => id !== exerciseId);
  const partners = others.filter((other) => supersetGroupId !== undefined && other.supersetGroupId === supersetGroupId);
  const remove = async () => {
    if (await confirmed(t('trackerDeleteExerciseTitle'), name, t('trackerDeleteExercise'))) dispatch({ type: 'deleteExercise', exerciseId });
  };
  return (
    <ScrollView axes="horizontal" showsIndicators={false}>
      <HStack
        spacing={Spacing.s}
        modifiers={[Type.label, foregroundStyle(Ink.primary), ...bordered, toggleStyle('button'), buttonBorderShape('capsule'), frame({ minHeight: ControlSize.row })]}>
        {own && isPerSide(own) ? (
          <Toggle
            isOn={sets.some(({ side }) => side === 'left' || side === 'right')}
            onIsOnChange={() => dispatch({ type: 'toggleSides', exerciseId })}
            label={t('trackerSplitSides')}
            systemImage={Symbol.splitSides}
            modifiers={[accessibilityHint(t('trackerSplitSidesHint'))]}
          />
        ) : null}
        {variationsOf(exercise, surroundings.library).length > 0 ? <Button label={t('trackerEquipment')} systemImage={Symbol.equipment} onPress={onEquipment} /> : null}
        {own ? <Button label={t('trackerTargets')} systemImage={Symbol.goal} onPress={onTargets} /> : null}
        <Button label={t('trackerSwap')} systemImage={Symbol.swap} onPress={onSwap} />
        {partners.length > 0 ? (
          <Button
            label={t(partners.length > 1 ? 'sessionRemoveCircuit' : 'sessionRemoveSuperset')}
            systemImage={Symbol.superset}
            onPress={() => dispatch({ type: 'leaveSuperset', exerciseId })}
          />
        ) : (
          <Menu label={<Label title={t('sessionSuperset')} systemImage={Symbol.superset} />} modifiers={[disabled(others.length === 0)]}>
            <Section title={t('sessionPairWith', { name })}>
              {others.map((other) => (
                <Button key={other.id} label={other.name} onPress={() => dispatch({ type: 'pair', exerciseId, partnerId: other.id })} />
              ))}
            </Section>
          </Menu>
        )}
        {own ? <Button label={t('trackerExerciseSettings')} systemImage={Symbol.settings} onPress={onSettings} /> : null}
        <Button label={t('trackerDeleteExercise')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
      </HStack>
    </ScrollView>
  );
}
