import { HStack, Label, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, contentShape, foregroundStyle, frame, lineLimit, shapes } from '@expo/ui/swift-ui/modifiers';
import { memo } from 'react';

import { Chip, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { activeSeconds, personalRecords, recordText, sessionSetCount, volumeText } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';

import { doneExercises, exerciseSets, streakText, weeklyWorkoutNumber, weeklyWorkoutText } from './describe';

type Props = {
  session: WorkoutSession;
  history: readonly WorkoutSession[];
  firstWeekday: number;
  /** Under its author's name, which has the date beside it. */
  isInFeed?: boolean;
  /** Notes are for the one who wrote them. */
  hidesNote?: boolean;
};

/** One finished workout: what made it stand out, its totals, its exercises and its note. */
export const WorkoutSummary = memo(function WorkoutSummary({ session, history, firstWeekday, isInFeed = false, hidesNote = false }: Props) {
  const exercises = doneExercises(session);
  const volume = volumeText(session);
  const seconds = activeSeconds(session);
  const note = hidesNote ? undefined : session.notes?.trim();
  const streak = streakText(session);
  const weekly = weeklyWorkoutText(weeklyWorkoutNumber(session, history, firstWeekday));
  return (
    <VStack
      alignment="leading"
      spacing={Spacing.m}
      modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' }), contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
      <VStack alignment="leading" spacing={Spacing.xxs}>
        <Text modifiers={[Type.sectionTitle]}>{session.name}</Text>
        {isInFeed ? null : <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{format.shortDateTime(session.dateCreated)}</Text>}
      </VStack>
      {personalRecords(session, history)
        .slice(0, 3)
        .map((record) => (
          <Chip
            key={record.exerciseName}
            text={t('highlightPersonalRecord', { exercise: record.exerciseName, detail: recordText(record, 'kilometers') })}
            systemImage={Symbol.personalRecord}
            iconInk={Colors.personalRecord}
            ink={Ink.primary}
            fill={Tinted.personalRecord}
          />
        ))}
      {streak || weekly ? (
        <HStack spacing={Spacing.xs}>
          {streak ? <Chip text={streak} systemImage={Symbol.streak} iconInk={Colors.metric.workouts} ink={Ink.primary} fill={Tinted.workouts} /> : null}
          {weekly ? <Chip text={weekly} systemImage={Symbol.calendar} iconInk={Colors.metric.exercises} ink={Ink.primary} fill={Tinted.exercises} /> : null}
        </HStack>
      ) : null}
      <HStack alignment="top" spacing={Spacing.xl}>
        <Stat value={formatNumber(exercises.length)} label={t('statExercises')} />
        <Stat value={formatNumber(sessionSetCount(session))} label={t('statSets')} />
        {volume ? <Stat value={volume} label={t('statVolume')} /> : null}
        <Spacer />
        {seconds === undefined ? null : <Stat value={format.duration(seconds)} label={t('statDuration')} alignment="trailing" />}
      </HStack>
      <VStack alignment="leading" spacing={Spacing.xs}>
        {exercises.map((exercise) => (
          <HStack key={exercise.id} spacing={Spacing.s} modifiers={[Type.rowDetail, lineLimit(1)]}>
            <Text>{exercise.name}</Text>
            <Spacer />
            <Text modifiers={[foregroundStyle(Ink.secondary)]}>{exerciseSets(exercise, session)}</Text>
          </HStack>
        ))}
      </VStack>
      {note ? <Label title={note} systemImage={Symbol.note} modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(2)]} /> : null}
    </VStack>
  );
});
