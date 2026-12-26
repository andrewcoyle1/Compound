import { Button, ContentUnavailableView, DisclosureGroup, HStack, Image, Label, List, Section, Spacer, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  accessibilityElement, foregroundStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, padding, scrollIndicators,
} from '@expo/ui/swift-ui/modifiers';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { Chip, ListRow, LoadingView, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { activeSeconds, personalRecords, recordText, sessionVolumeKg } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { exerciseSummary, setKindName, setLabel, setValue } from './describe';

/** One of the user's workouts: when, how long and how much, its records, and each exercise with its sets. */
export function WorkoutDetailScreen({ sessionId, onClose }: { sessionId: string; /** For one that opens over the app, as the summary of a workout just finished. */ onClose?: () => void }) {
  const { uid } = useUserData();
  const live = useLive(sources.sessions(uid));
  const sessions = valueOf(live) ?? [];
  const session = sessions.find(({ id, deletedAt }) => id === sessionId && !deletedAt);
  return (
    <Toolbar modifiers={[navigationTitle(session?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {session ? (
        <Detail session={session} history={sessions} />
      ) : live.status === 'failed' ? (
        <LoadFailure title={t('workoutSessionLoadFailure')} />
      ) : live.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('workoutSessionNotFound')} systemImage={Symbol.workout} />
      )}
      {onClose ? (
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function Detail({ session, history }: { session: WorkoutSession; history: readonly WorkoutSession[] }) {
  const { profile } = useUserData();
  const distanceUnit = profile.submittedDistanceUnitPreference ?? 'kilometers';
  const volume = sessionVolumeKg(session);
  const seconds = activeSeconds(session);
  const notes = session.notes?.trim();
  const records = personalRecords(session, history);
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section title={t('workoutDetailsHeader')}>
        <ListRow
          title={t('statVolume')}
          systemImage={Symbol.volume}
          accessory={
            <HStack spacing={Spacing.s}>
              <RowValue>{volume > 0 ? format.weight(volume, profile.submittedWeightUnitPreference ?? 'kilograms') : format.placeholder}</RowValue>
              <MethodInfoButton method="training.tonnage" />
            </HStack>
          }
        />
        <ListRow title={t('workoutStartTime')} subtitle={format.longDateTime(session.dateCreated)} systemImage={Symbol.calendar} />
        {seconds === undefined ? null : <ListRow title={t('statDuration')} subtitle={format.duration(seconds)} systemImage={Symbol.duration} />}
        {notes ? <Label title={notes} systemImage={Symbol.note} modifiers={[Type.rowTitle]} /> : null}
      </Section>
      {records.length > 0 ? (
        <Section title={t('weeklyReviewPersonalRecords')}>
          {records.map((record) => (
            <ListRow
              key={record.exerciseName}
              title={record.exerciseName}
              systemImage={Symbol.personalRecord}
              tint={Colors.personalRecord}
              accessory={<RowValue>{recordText(record, distanceUnit)}</RowValue>}
            />
          ))}
        </Section>
      ) : null}
      {session.exercises.length > 0 ? (
        <Section title={t('exerciseDetailsHeader')}>
          {session.exercises.map((exercise) => (
            <DisclosureGroup key={exercise.id}>
              <DisclosureGroup.Label>
                <ListRow title={exercise.name} subtitle={exerciseSummary(exercise)} picture={{ name: exercise.name, image: exercise.imageName }} />
              </DisclosureGroup.Label>
              {exercise.notes ? <Label title={exercise.notes} systemImage={Symbol.note} modifiers={[Type.rowDetail]} /> : null}
              {exercise.sets
                .filter((set) => set.completedAt)
                .map((set) => (
                  <SetRow key={set.id} set={set} exercise={exercise} distanceUnit={distanceUnit} />
                ))}
            </DisclosureGroup>
          ))}
        </Section>
      ) : null}
    </List>
  );
}

function SetRow({ set, exercise, distanceUnit }: { set: WorkoutSet; exercise: WorkoutExercise; distanceUnit: format.DistanceUnit }) {
  const label = setLabel(set, exercise);
  const kind = setKindName(set.kind);
  return (
    <HStack spacing={Spacing.m} modifiers={[Type.rowDetail, accessibilityElement('combine'), padding({ leading: set.parentSetId ? Spacing.s : 0 })]}>
      {label ? <Text modifiers={[foregroundStyle(Ink.secondary)]}>{label}</Text> : null}
      {set.parentSetId ? <Image systemName={Symbol.subSet} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} /> : null}
      <Text modifiers={[monospacedDigit()]}>{setValue(set, exercise, distanceUnit) ?? format.placeholder}</Text>
      <Spacer />
      {set.rpe === undefined ? null : (
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('setRpe', { value: formatNumber(set.rpe, 1) })}</Text>
      )}
      {kind ? <Chip text={kind} /> : null}
      {set.isWarmup ? <Chip text={t('setWarmup')} systemImage={Symbol.warmup} ink={Colors.warmup} fill={Tinted.warmup} /> : null}
    </HStack>
  );
}
