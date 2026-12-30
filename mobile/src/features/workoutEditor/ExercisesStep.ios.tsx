import { Button, HStack, Image, List, Section, Spacer, SwipeActions, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityHidden, accessibilityLabel, buttonBorderShape, buttonStyle, contentShape, disabled, environment, foregroundStyle, frame,
  labelStyle, lineLimit, navigationBarTitleDisplayMode, navigationTitle, shapes,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactElement, type ReactNode, useState } from 'react';

import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { Chip, ExerciseDisc, ListRow, QuietButton } from '@/design/components';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { FootButton, TopBar } from '@/design/views';
import { TargetMuscles } from '@/features/library/TargetMuscles';
import { supersetLetters, targetsText } from '@/features/library/workouts';
import { toggled } from '@/features/settings/rules';
import { t } from '@/l10n';
import type { WorkoutTemplateExercise } from '@/models/training';

import { grouping, leavingSuperset, moving, removing } from './editor';
import { planSummary } from './text';

type Exercises = readonly WorkoutTemplateExercise[];
export type ChangeExercises = (change: (exercises: Exercises) => WorkoutTemplateExercise[]) => void;

type ExercisesStepProps = {
  title: string;
  exercises: Exercises;
  onChange: ChangeExercises;
  onAdd: () => void;
  onOpen: (id: string) => void;
  button?: ReactElement;
  /** The day of a mesocycle shown. It rests until it has an exercise. */
  dayId?: string;
  /** Pinned under the title. */
  bar?: ReactElement;
  /** More for the toolbar, trailing-most first. Hidden while the list is being edited, for room. */
  items?: ReactNode;
  /** For the first screen of a sheet, which has no Back button. */
  close?: ReactNode;
};

/** What a workout is made of: add, order, delete and pair its exercises. */
export function ExercisesStep({ title, exercises, onChange, onAdd, onOpen, button, dayId, bar, items, close }: ExercisesStepProps) {
  const [isEditing, setIsEditing] = useState(false);
  /** The exercises ticked for a superset, while one is being chosen. */
  const [ticked, setTicked] = useState<readonly string[]>();
  const [shownDay, setShownDay] = useState(dayId);
  if (dayId !== shownDay) {
    setShownDay(dayId);
    setIsEditing(false);
    setTicked(undefined);
  }
  const letters = supersetLetters(exercises);
  const isChoosing = ticked !== undefined;
  if (isEditing && exercises.length === 0) setIsEditing(false);
  const pair = () => {
    onChange((all) => grouping(all, new Set(ticked), newId()));
    track('DefineWorkoutView_Superset_Created', { exercise_count: ticked?.length });
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    setTicked(undefined);
  };
  const unpair = (id: string) => {
    onChange((all) => leavingSuperset(all, id));
    track('DefineWorkoutView_Superset_Removed');
  };
  const list = (
    <List modifiers={[environment('editMode', isEditing ? 'active' : 'inactive')]}>
      {dayId !== undefined && exercises.length === 0 ? (
        <Section title={t('editorRestDay')}>
          <ListRow title={t('editorRestDayMessage')} systemImage={Symbol.restDay} />
        </Section>
      ) : (
        <TargetMuscles exercises={exercises} />
      )}
      <Section header={isChoosing ? <Text>{t('editorSelectTwo')}</Text> : <Header count={exercises.length} onAdd={onAdd} />}>
        <List.ForEach
          data={exercises}
          keyExtractor={({ id }) => id}
          onDelete={isChoosing ? undefined : (gone) => onChange((all) => gone.map((index) => all[index]!.id).reduce(removing, [...all]))}
          onMove={isChoosing ? undefined : (from, to) => onChange((all) => moving(all, from, to))}>
          {({ item: exercise }) => {
            const { id, supersetGroupId } = exercise;
            const row = { exercise, letter: letters.get(supersetGroupId ?? '') };
            if (ticked) return <ExerciseRow {...row} isTicked={ticked.includes(id)} onPress={picked(() => setTicked(toggled(ticked, id)))} />;
            return (
              <SwipeActions>
                <ExerciseRow {...row} onPress={() => onOpen(id)} />
                <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
                  <Button label={t('editorDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => onChange((all) => removing(all, id))} modifiers={[labelStyle('iconOnly')]} />
                  {row.letter ? (
                    <Button label={t('editorRemoveFromSuperset')} systemImage={Symbol.superset} onPress={() => unpair(id)} modifiers={[labelStyle('iconOnly')]} />
                  ) : null}
                </SwipeActions.Actions>
              </SwipeActions>
            );
          }}
        </List.ForEach>
      </Section>
    </List>
  );
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      <FootButton button={isChoosing ? undefined : button}>{bar ? <TopBar bar={bar}>{list}</TopBar> : list}</FootButton>
      <Toolbar.Content>
        {close}
        {ticked ? (
          <>
            <ToolbarItem placement="topBarTrailing">
              <Button label={t('editorSuperset')} onPress={pair} modifiers={[disabled(ticked.length < 2)]} />
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Button label={t('editorCancel')} onPress={() => setTicked(undefined)} />
            </ToolbarItem>
          </>
        ) : (
          <>
            {isEditing ? null : items}
            {exercises.length > 0 ? (
              <ToolbarItem placement="topBarTrailing">
                <Button label={t(isEditing ? 'editorDone' : 'editorEdit')} onPress={() => setIsEditing(!isEditing)} />
              </ToolbarItem>
            ) : null}
            {isEditing && exercises.length > 1 ? (
              <ToolbarItem placement="topBarTrailing">
                <Button
                  label={t('editorSuperset')}
                  onPress={() => {
                    setIsEditing(false);
                    setTicked([]);
                  }}
                />
              </ToolbarItem>
            ) : null}
          </>
        )}
      </Toolbar.Content>
    </Toolbar>
  );
}

const Header = ({ count, onAdd }: { count: number; onAdd: () => void }) => (
  <HStack>
    <Text>{t('exerciseCount', { count })}</Text>
    <Spacer />
    <QuietButton label={t('editorAddExercise')} systemImage={Symbol.add} onPress={onAdd} modifiers={[labelStyle('iconOnly'), buttonBorderShape('circle')]} />
  </HStack>
);

type ExerciseRowProps = { exercise: WorkoutTemplateExercise; letter?: string; isTicked?: boolean; onPress: () => void };

function ExerciseRow({ exercise: planned, letter, isTicked, onPress }: ExerciseRowProps) {
  const { exercise, setTargets } = planned;
  const summary = planSummary(planned);
  const secondary = [Type.rowDetail, foregroundStyle(Ink.secondary)];
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(isTicked ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
        {isTicked === undefined ? null : (
          <Image
            systemName={isTicked ? Symbol.success : Symbol.notDone}
            modifiers={[Type.rowTitle, foregroundStyle(isTicked ? Colors.accent : Ink.tertiary), accessibilityHidden(true)]}
          />
        )}
        <ExerciseDisc name={exercise.name} image={exercise.imageUrl} size={ControlSize.thumbnail} />
        <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]}>{exercise.name}</Text>
          <Text modifiers={secondary}>{targetsText(setTargets)}</Text>
          {letter || summary ? (
            <HStack spacing={Spacing.s}>
              {letter ? (
                <HStack modifiers={[accessibilityLabel(t('supersetLabel', { letter }))]}>
                  <Chip text={letter} systemImage={Symbol.superset} />
                </HStack>
              ) : null}
              {summary ? <Text modifiers={[...secondary, lineLimit(1)]}>{summary}</Text> : null}
            </HStack>
          ) : null}
        </VStack>
      </HStack>
    </Button>
  );
}
