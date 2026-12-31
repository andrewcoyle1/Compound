import { BottomSheet, Button, ContentUnavailableView, DisclosureGroup, HStack, Image, Group, Label, List, Menu, Section, Spacer, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  accessibilityElement, foregroundStyle, labelStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, padding, presentationDetents, scrollIndicators, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useEffect, useRef, useState } from 'react';
import { Linking } from 'react-native';

import { confirmed } from '@/confirm';
import { useLive, useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { Chip, ListRow, ListRowButton, LoadingView, RowValue, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { ShareWorkoutItem } from '@/features/sharing/ShareWorkout';
import { hasBlocked } from '@/features/social/circle';
import { activityUrl } from '@/features/strava/rules';
import { useStravaOffer } from '@/features/strava/useStrava';
import { activeSeconds, personalRecords, recordText, sessionVolumeKg } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSession, WorkoutSet } from '@/models/training';
import { useNavigation } from '@/navigation';
import { useAskCoach } from '@/features/coach/AskCoach';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { exerciseSummary, setKindName, setLabel, setValue } from './describe';
import { EditWorkout } from './EditWorkout';
import { DurationSheet, StartTimeSheet } from './TimingSheets';
import { useSessionActions } from './useSessionActions';

type Editing = 'workout' | 'start' | 'duration';

type DetailProps = {
  sessionId: string;
  /** Opens its editor, or the picker of its duration, over it at once. */
  editing?: Editing;
  /** For one that opens over the app, as the summary of a workout just finished. */
  onClose?: () => void;
};

/** One of the user's workouts: when, how long and how much, its records, and each exercise with its sets. */
export function WorkoutDetailScreen({ sessionId, editing: opensOn, onClose }: DetailProps) {
  const { uid, profile } = useUserData();
  const { pop } = useNavigation();
  const live = useLive(sources.sessions(uid));
  const { saveTiming, remove } = useSessionActions();
  const sessions = valueOf(live) ?? [];
  // Kept to show while the screen leaves.
  const [deleted, setDeleted] = useState<WorkoutSession>();
  const session = sessions.find(({ id, deletedAt }) => id === sessionId && !deletedAt) ?? deleted;

  useStravaOffer(onClose && session);

  const [isPresented, setIsPresented] = useState(false);
  // Outlives the sheet's closing, so it doesn't empty on its way out.
  const [editing, setEditing] = useState<Editing>('workout');
  const edit = (what: Editing) => {
    setEditing(what);
    setIsPresented(true);
  };
  const close = () => setIsPresented(false);
  const opening = useRef(opensOn);
  const isRead = session !== undefined;
  useEffect(() => {
    if (!isRead || !opening.current) return;
    edit(opening.current);
    opening.current = undefined;
  }, [isRead]);

  const askToDelete = async () => {
    if (!session || !(await confirmed(t('sessionDeleteTitle'), t('sessionDeleteMessage'), t('editorDelete')))) return;
    setDeleted(session);
    if (await remove(session)) (onClose ?? pop)();
    else setDeleted(undefined);
  };
  const retime = async (changed: WorkoutSession) => {
    if (await saveTiming(changed)) close();
  };

  return (
    <BottomSheet
      isPresented={isPresented}
      onIsPresentedChange={setIsPresented}
      anchor={
        <Toolbar modifiers={[navigationTitle(session?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
          {session ? (
            <Detail session={session} history={sessions} onEdit={edit} />
          ) : live.status === 'failed' ? (
            <LoadFailure title={t('workoutSessionLoadFailure')} />
          ) : live.status === 'loading' ? (
            <LoadingView />
          ) : (
            <ContentUnavailableView title={t('workoutSessionNotFound')} systemImage={Symbol.workout} />
          )}
          <Toolbar.Content>
            {onClose ? (
              <ToolbarItem placement="cancellationAction">
                <Button role="close" onPress={onClose} />
              </ToolbarItem>
            ) : null}
            {session ? (
              <ToolbarItem placement="topBarTrailing">
                <Menu label={t('programMore')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
                  <Button label={t('editorEditWorkout')} systemImage={Symbol.edit} onPress={() => edit('workout')} />
                  <Button label={t('editorDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => void askToDelete()} />
                </Menu>
              </ToolbarItem>
            ) : null}
            {session ? <ShareWorkoutItem session={session} author={profile} history={sessions} /> : null}
          </Toolbar.Content>
        </Toolbar>
      }>
      {session ? (
        <Group modifiers={[presentationDetents([editing === 'duration' ? 'medium' : 'large']), tint(Colors.accent)]}>
          {editing === 'workout' ? (
            <EditWorkout session={session} onClose={close} />
          ) : editing === 'start' ? (
            <StartTimeSheet session={session} onSave={(changed) => void retime(changed)} onClose={close} />
          ) : (
            <DurationSheet session={session} onSave={(changed) => void retime(changed)} onClose={close} />
          )}
        </Group>
      ) : null}
    </BottomSheet>
  );
}

/** Someone else's workout: the same, but for its notes and the ways to change it. */
export function OthersWorkoutScreen({ sessionId, authorId }: { sessionId: string; authorId: string }) {
  const { profile } = useUserData();
  const live = useWhileShown(sources.session(authorId, sessionId));
  const history = valueOf(useWhileShown(sources.sessionsBy(authorId))) ?? [];
  const session = valueOf(live);
  const author = valueOf(useWhileShown(sources.publicProfile(authorId)));
  const isThere = session && !session.deletedAt && !session.hidden && !hasBlocked(profile, authorId);
  return (
    <Toolbar modifiers={[navigationTitle(isThere ? session.name : ''), navigationBarTitleDisplayMode('inline')]}>
      {isThere ? (
        <Detail session={session} history={history} />
      ) : live.status === 'failed' ? (
        <LoadFailure title={t('workoutSessionLoadFailure')} onRetry={live.retry} />
      ) : live.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('workoutSessionNotFound')} systemImage={Symbol.workout} />
      )}
      <Toolbar.Content>{isThere ? <ShareWorkoutItem session={session} author={author} history={history} /> : null}</Toolbar.Content>
    </Toolbar>
  );
}

/** `onEdit` is missing for a workout that isn't the user's own. */
function Detail({ session, history, onEdit }: { session: WorkoutSession; history: readonly WorkoutSession[]; onEdit?: (what: Editing) => void }) {
  const { profile } = useUserData();
  const distanceUnit = profile.submittedDistanceUnitPreference ?? 'kilometers';
  const volume = sessionVolumeKg(session);
  const seconds = activeSeconds(session);
  const notes = onEdit && session.notes?.trim();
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
        <TimingRow title={t('workoutStartTime')} subtitle={format.longDateTime(session.dateCreated)} systemImage={Symbol.calendar} onPress={onEdit && (() => onEdit('start'))} />
        {seconds === undefined ? null : (
          <TimingRow title={t('statDuration')} subtitle={format.duration(seconds)} systemImage={Symbol.duration} onPress={onEdit && (() => onEdit('duration'))} />
        )}
        {onEdit ? <ListRowButton title={t('editorEditWorkout')} systemImage={Symbol.edit} onPress={() => onEdit('workout')} /> : null}
        {onEdit && session.endedAt ? <AskAboutWorkout session={session} /> : null}
        {onEdit && session.stravaActivityId !== undefined ? (
          <ListRowButton title={t('stravaViewOn')} systemImage={Symbol.openExternally} onPress={() => void Linking.openURL(activityUrl(session.stravaActivityId!))} />
        ) : null}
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
              {onEdit && exercise.notes ? <Label title={exercise.notes} systemImage={Symbol.note} modifiers={[Type.rowDetail]} /> : null}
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

/** Only on the user's own finished workouts: the coach reads their data, never anyone else's. */
function AskAboutWorkout({ session: { id, name } }: { session: WorkoutSession }) {
  const { isOn, ask } = useAskCoach();
  return isOn ? <ListRowButton title={t('coachAskAboutWorkout')} systemImage={Symbol.coach} onPress={() => ask({ kind: 'session', id, title: name })} /> : null;
}

const TimingRow = ({ onPress, ...row }: { title: string; subtitle: string; systemImage: SymbolName; onPress?: () => void }) =>
  onPress ? <ListRowButton {...row} onPress={onPress} /> : <ListRow {...row} />;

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
      {set.isWarmup ? <Chip text={t('setWarmup')} systemImage={Symbol.warmup} iconInk={Colors.warmup} ink={Ink.primary} fill={Tinted.warmup} /> : null}
    </HStack>
  );
}
