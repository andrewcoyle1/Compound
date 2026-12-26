import { Button, HStack, Image, Label, Menu, Section, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  Animation, accessibilityAddTraits, accessibilityElement, accessibilityHint, accessibilityLabel, animation, background, buttonStyle, contentShape, fixedSize,
  foregroundStyle, frame, listRowSeparator, listSectionMargins, multilineTextAlignment, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { type WorkoutExercise as RulesExercise, progressionReason, sharesColumns, supersetLetters, supersetMemberLabel, supersetMembers, supersetRows } from '@maths';

import { confirmed } from '@/confirm';
import { Chip, IconLine } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ControlSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { targetsText } from '@/features/library/workouts';
import { t } from '@/l10n';
import type { WorkoutExercise } from '@/models/training';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { isPerSide, variationsOf } from './load';
import { type Insights, canDoLater, currentExercise, insightKey, loadingOf, restPlace, slotAt } from './model';
import { rulesExercise, rulesSession } from './rules';
import { AddSetRow, RestRow, SetRow, SetTableHeadings, UnitMenu } from './SetTable';
import { planSummary, reasonText } from './text';
import type { Work } from './useWorkout';

export type ExerciseSheet = 'notes' | 'swap' | 'targets' | 'equipment' | 'settings';

type CardProps = {
  work: Work;
  insights: Insights;
  /** The note the user keeps for each exercise, by its id in the library. */
  pinnedNotes: Readonly<Record<string, string | undefined>>;
  /** Opens one of an exercise's sheets. */
  onOpen: (sheet: ExerciseSheet, exercise: WorkoutExercise) => void;
};

/** The exercise that is open, or its whole superset with the members' sets in rounds. */
export function ExerciseCard({ work, insights, pinnedNotes, onOpen }: CardProps) {
  const { tracker, surroundings, dispatch } = work;
  const { session } = tracker;
  const current = currentExercise(tracker);
  if (!current) return null;

  const inRules = rulesSession(session).exercises;
  const superset = supersetMembers(current.id, inRules);
  const letter = superset && supersetLetters(inRules).get(current.supersetGroupId ?? '');
  const isMember = ({ id }: Pick<RulesExercise, 'id'>) => (superset ? superset.some((member) => member.id === id) : id === current.id);
  const members = session.exercises.filter(isMember);
  const lastOf = (exercise: WorkoutExercise) => insights.last[insightKey(exercise, session)];

  const rows = letter
    ? supersetRows(superset, letter).flatMap(({ exerciseId, setId, badge }) => {
        const exercise = members.find(({ id }) => id === exerciseId);
        const set = exercise?.sets.find(({ id }) => id === setId);
        return exercise && set ? { exercise, set, label: badge ?? undefined } : [];
      })
    : members.flatMap((exercise) => exercise.sets.map((set) => ({ exercise, set, label: undefined })));
  const slot = slotAt(tracker, Date.now());
  const isMixed = superset !== null && !sharesColumns(superset, ({ id }) => loadingOf(members.find((one) => one.id === id)!, surroundings).units);

  const rests = new Map(members.map((exercise) => [exercise.id, restPlace(tracker, exercise)]));
  const restBelow = (exercise: WorkoutExercise, setId: string) => {
    const place = rests.get(exercise.id);
    return typeof place === 'object' && place.belowSetId === setId;
  };

  return (
    <Section
      header={
        <VStack alignment="leading" spacing={Spacing.s}>
          {letter ? <Chip text={t('supersetLabel', { letter })} systemImage={Symbol.superset} ink={Ink.secondary} fill={Tinted.secondary} /> : null}
          {members.map((exercise, index) => (
            <Header
              key={exercise.id}
              work={work}
              exercise={exercise}
              title={letter ? `${supersetMemberLabel(letter, index)}  ${exercise.name}` : exercise.name}
              pinnedNote={pinnedNotes[exercise.templateId]}
              // A superset is put off as one, from its first member.
              canWait={index === 0 && canDoLater(tracker, exercise)}
              hasOwnUnits={isMixed}
              onOpen={(sheet) => onOpen(sheet, exercise)}
            />
          ))}
        </VStack>
      }
      modifiers={[listSectionMargins({ edges: 'top', length: Spacing.s }), animation(Animation.smooth(), rows.length)]}>
      {members.map((exercise) => {
        const text = noteText(work, exercise, insights);
        return text ? <ProgressionNote key={`${exercise.id}-note`} text={text} onDismiss={() => dispatch({ type: 'dismissNote', exerciseId: exercise.id })} /> : null;
      })}
      <SetTableHeadings work={work} members={members} isMixed={isMixed} />
      {[...rests.values()].includes('top') ? <RestRow key="rest-top" tracker={tracker} /> : null}
      {rows.flatMap(({ exercise, set, label }) => [
        <SetRow
          key={set.id}
          work={work}
          exercise={exercise}
          set={set}
          last={lastOf(exercise)}
          label={label}
          isNext={slot?.type === 'log' && slot.setId === set.id}
          isMixed={isMixed}
        />,
        ...(restBelow(exercise, set.id) ? [<RestRow key={`${set.id}-rest`} tracker={tracker} />] : []),
      ])}
      <AddSetRow label={t(letter ? 'trackerAddRound' : 'trackerAddSet')} onPress={() => dispatch({ type: 'addSet', exerciseIds: members.map(({ id }) => id) })} />
    </Section>
  );
}

/** Why today's numbers changed and what the plan asks, before the exercise is started and until it is dismissed. */
function noteText({ tracker, surroundings }: Work, exercise: WorkoutExercise, { last, suggestions }: Insights): string | undefined {
  if (tracker.acknowledged.includes(exercise.templateId) || exercise.sets.some(({ isWarmup, completedAt }) => !isWarmup && completedAt)) return undefined;
  const key = insightKey(exercise, tracker.session);
  const before = last[key];
  const { unit } = loadingOf(exercise, surroundings);
  const reason = progressionReason({ suggestion: suggestions[key] ?? null, last: before ? rulesExercise(before) : null, planned: rulesExercise(exercise) });
  const parts = [reason && reasonText(reason, unit), surroundings.settings.setPlanning && planSummary(exercise, unit)].filter(Boolean);
  return parts.length > 0 ? parts.join(' ') : undefined;
}

type HeaderProps = {
  work: Work;
  exercise: WorkoutExercise;
  title: string;
  pinnedNote?: string;
  canWait: boolean;
  /** Its unit isn't in the table's headings, so its menu has it. */
  hasOwnUnits: boolean;
  onOpen: (sheet: ExerciseSheet) => void;
};

/** An exercise's name, targets and notes, with what can be done to it. */
function Header({ work, exercise, title, pinnedNote, canWait, hasOwnUnits, onOpen }: HeaderProps) {
  const { surroundings, dispatch } = work;
  const { id: exerciseId, setTargets, planNotes, notes, trackingMode } = exercise;
  const { own, units } = loadingOf(exercise, surroundings);
  const isSplit = exercise.sets.some(({ side }) => side === 'left' || side === 'right');
  const written = [
    { symbol: Symbol.pinnedNote, note: pinnedNote?.trim() },
    { symbol: Symbol.note, note: planNotes?.trim() },
    { symbol: Symbol.note, note: notes?.trim() },
  ];
  const remove = async () => {
    if (await confirmed(t('trackerDeleteExerciseTitle'), exercise.name, t('trackerDeleteExercise'))) dispatch({ type: 'deleteExercise', exerciseId });
  };
  const unitField = trackingMode === 'weightReps' ? 'weight' : trackingMode === 'distanceTime' ? 'distance' : undefined;
  return (
    <HStack alignment="top" spacing={Spacing.s}>
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ minHeight: ControlSize.row })]}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), accessibilityAddTraits(['isHeader'])]}>{title}</Text>
        {setTargets.length > 0 ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{targetsText(setTargets)}</Text> : null}
        {written.map(({ symbol, note }, index) =>
          note ? <IconLine key={index} title={note} systemImage={symbol} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} /> : null,
        )}
      </VStack>
      <Spacer />
      <Menu
        label={<Image systemName={Symbol.more} modifiers={[Type.sectionTitle, frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]} />}
        modifiers={[buttonStyle('plain'), accessibilityLabel(`${t('trackerExerciseOptions')}, ${exercise.name}`)]}>
        <Section>
          <Button label={t('trackerNotes')} systemImage={Symbol.note} onPress={() => onOpen('notes')} />
          {canWait ? <Button label={t('trackerDoLater')} systemImage={Symbol.doLater} onPress={() => dispatch({ type: 'doLater', exerciseId })} /> : null}
        </Section>
        <Section>
          {own && isPerSide(own) ? (
            <Button
              label={t('trackerSplitSides')}
              systemImage={isSplit ? Symbol.selected : Symbol.splitSides}
              onPress={() => dispatch({ type: 'toggleSides', exerciseId })}
              modifiers={[accessibilityHint(t('trackerSplitSidesHint')), ...(isSplit ? [accessibilityAddTraits(['isSelected'])] : [])]}
            />
          ) : null}
          {hasOwnUnits && unitField ? (
            <UnitMenu work={work} members={[exercise]} field={unitField} units={units}>
              <Label title={t(unitField === 'weight' ? 'trackerChangeWeightUnit' : 'trackerChangeDistanceUnit')} systemImage={Symbol.units} />
            </UnitMenu>
          ) : null}
          {variationsOf(exercise, surroundings.library).length > 0 ? (
            <Button label={t('trackerEquipment')} systemImage={Symbol.equipment} onPress={() => onOpen('equipment')} />
          ) : null}
          {own ? <Button label={t('trackerTargets')} systemImage={Symbol.goal} onPress={() => onOpen('targets')} /> : null}
          <Button label={t('trackerSwap')} systemImage={Symbol.swap} onPress={() => onOpen('swap')} />
          {own ? <Button label={t('trackerExerciseSettings')} systemImage={Symbol.settings} onPress={() => onOpen('settings')} /> : null}
        </Section>
        <Section>
          <Button label={t('trackerDeleteExercise')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
        </Section>
      </Menu>
    </HStack>
  );
}

/** Why today's numbers changed, until it is tapped away. */
function ProgressionNote({ text, onDismiss }: { text: string; onDismiss: () => void }) {
  return (
    <VStack
      spacing={Spacing.xs}
      modifiers={[
        listRowSeparator('hidden'),
        padding({ all: Spacing.m }),
        frame({ maxWidth: Infinity }),
        background(Tinted.accent, shapes.roundedRectangle({ cornerRadius: Radius.m, roundedCornerStyle: 'continuous' })),
      ]}>
      <HStack spacing={Spacing.xs}>
        <IconLine title={t('workoutSettingsSmartProgression')} systemImage={Symbol.smartProgression} modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary)]} />
        <MethodInfoButton method="training.smartProgression" />
      </HStack>
      <Button
        onPress={onDismiss}
        modifiers={[
          buttonStyle('plain'),
          accessibilityElement('ignore'),
          accessibilityLabel(t('trackerProgressionNoteLabel', { text })),
          accessibilityHint(t('trackerDismissesNote')),
          accessibilityAddTraits(['isButton']),
        ]}>
        <VStack spacing={Spacing.xs} modifiers={[frame({ maxWidth: Infinity }), contentShape(shapes.rectangle())]}>
          <Text modifiers={[Type.rowTitle, multilineTextAlignment('center'), fixedSize({ horizontal: false, vertical: true })]}>{text}</Text>
          <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('trackerTapToDismiss')}</Text>
        </VStack>
      </Button>
    </VStack>
  );
}
