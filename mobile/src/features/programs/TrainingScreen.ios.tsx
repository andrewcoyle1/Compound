import { Button, ContentUnavailableView, Divider, List, Menu, Section, Text, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import { buttonStyle, foregroundStyle, headerProminence, labelStyle, navigationTitle, scrollIndicators, searchable } from '@expo/ui/swift-ui/modifiers';
import { useDeferredValue, useMemo, useState } from 'react';
import { Alert } from 'react-native';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { Chip, ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Tinted } from '@/design/tokens';
import { CalendarStrip, type DayMarker, TopBar } from '@/design/views';
import { CreateExerciseSheet } from '@/features/createExercise/CreateExerciseSheet';
import { finishedWorkouts } from '@/features/history/describe';
import { exerciseLibrary, findExercises } from '@/features/library/exercises';
import { findWorkouts, mesocycleDays } from '@/features/library/workouts';
import { WorkoutButton } from '@/features/library/WorkoutsScreen';
import { ProfileButton } from '@/features/social/ProfileButton';
import { personalRecords, sessionFigures } from '@/features/workout/stats';
import { useStartWorkout } from '@/features/workout/useStartWorkout';
import { WorkoutEditorSheet } from '@/features/workoutEditor/WorkoutEditorSheet';
import * as format from '@/format';
import { t } from '@/l10n';
import type { Mesocycle, WorkoutSession } from '@/models/training';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { ActiveMesocycle } from './ActiveMesocycle';
import { MacrocycleEditorSheet } from './MacrocycleEditorSheet';
import { MesocycleEditorSheet, type OpenedMesocycle } from './MesocycleEditorSheet';
import { mesocycleColor } from './MesocycleHeader';
import { workoutDays, workoutsOn } from './trainingCalendar';
import { usePrograms } from './usePrograms';

/** The Training tab: the mesocycle being followed, and everything the user has built or done. */
export function TrainingScreen() {
  const [isCalendarOpen, setIsCalendarOpen] = useState(false);
  const [isCreatingWorkout, setIsCreatingWorkout] = useState(false);
  const [isCreatingExercise, setIsCreatingExercise] = useState(false);
  const [isCreatingMacrocycle, setIsCreatingMacrocycle] = useState(false);
  const [opened, setOpened] = useState<OpenedMesocycle>();
  const { startEmpty } = useStartWorkout();
  return (
    <CreateExerciseSheet isPresented={isCreatingExercise} onClose={() => setIsCreatingExercise(false)}>
      <MacrocycleEditorSheet opened={isCreatingMacrocycle ? {} : undefined} onClose={() => setIsCreatingMacrocycle(false)}>
        <MesocycleEditorSheet opened={opened} onClose={() => setOpened(undefined)}>
          <WorkoutEditorSheet isPresented={isCreatingWorkout} onClose={() => setIsCreatingWorkout(false)}>
            <Toolbar modifiers={[navigationTitle(t('tabTraining'))]}>
              <TrainingContent isCalendarOpen={isCalendarOpen} onCalendarOpenChange={setIsCalendarOpen} onEditMesocycle={(mesocycle) => setOpened({ mesocycle })} />
              <Toolbar.Content>
                <ProfileButton />
                <ToolbarItem placement="topBarTrailing">
                  <Button label={t('calendarShow')} systemImage={Symbol.calendar} onPress={() => setIsCalendarOpen(true)} modifiers={[labelStyle('iconOnly')]} />
                </ToolbarItem>
                <ToolbarItem placement="topBarTrailing">
                  <Menu label={t('trainingAddTraining')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
                    <Button label={t('startEmptyWorkout')} systemImage={Symbol.start} onPress={startEmpty} />
                    <Divider />
                    <Button label={t('programNewMacrocycle')} systemImage={Symbol.macrocycle} onPress={() => setIsCreatingMacrocycle(true)} />
                    <Button label={t('programNewMesocycle')} systemImage={Symbol.mesocycle} onPress={() => setOpened({})} />
                    <Button label={t('editorNewWorkout')} systemImage={Symbol.workout} onPress={() => setIsCreatingWorkout(true)} />
                    <Button label={t('createExerciseNew')} systemImage={Symbol.exercise} onPress={() => setIsCreatingExercise(true)} />
                  </Menu>
                </ToolbarItem>
              </Toolbar.Content>
            </Toolbar>
          </WorkoutEditorSheet>
        </MesocycleEditorSheet>
      </MacrocycleEditorSheet>
    </CreateExerciseSheet>
  );
}

type TrainingContentProps = { isCalendarOpen: boolean; onCalendarOpenChange: (isOpen: boolean) => void; onEditMesocycle: (mesocycle: Mesocycle) => void };

function TrainingContent({ isCalendarOpen, onCalendarOpenChange, onEditMesocycle }: TrainingContentProps) {
  const { push } = useNavigation();
  const { sessions, mesocycles } = usePrograms();
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());
  const markers = useMemo(() => workoutDays(sessions, mesocycles).map(markerOf), [sessions, mesocycles]);

  const openDay = (day: string) => {
    const [first, ...others] = workoutsOn(sessions, day);
    const open = ({ id }: WorkoutSession) => push({ screen: 'workoutDetail', sessionId: id });
    if (!first) return;
    if (others.length === 0) return open(first);
    Alert.alert(t('trainingMultipleWorkouts'), t('trainingWhichWorkout'), [
      ...[first, ...others].map((session) => ({
        text: t('trainingSessionChoice', { name: session.name, time: format.time(session.dateCreated) }),
        onPress: () => open(session),
      })),
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };

  return (
    <TopBar bar={<CalendarStrip markers={markers} onDayChange={openDay} isExpanded={isCalendarOpen} onExpandedChange={onCalendarOpenChange} />}>
      <List modifiers={[scrollIndicators('hidden'), headerProminence('increased'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('trainingSearchHint'), onChange: setTyped })]}>
        {query ? <SearchResults query={query} /> : <Library onEditMesocycle={onEditMesocycle} />}
      </List>
    </TopBar>
  );
}

const markerOf = ({ day, colors }: { day: string; colors: (string | undefined)[] }): DayMarker => ({
  day,
  strokes: colors.map((color) => mesocycleColor(color).ink),
  spoken: t('workoutsCount', { count: colors.length }),
});

function Library({ onEditMesocycle }: Pick<TrainingContentProps, 'onEditMesocycle'>) {
  const { push } = useNavigation();
  return (
    <>
      <Following onEditMesocycle={onEditMesocycle} />
      <LastWorkout />
      <Section title={t('trainingLibraryHeader')}>
        <ListRowButton title={t('programMacrocyclesTitle')} subtitle={t('programMacrocyclesMeaning')} systemImage={Symbol.macrocycle} onPress={() => push({ screen: 'macrocycles' })} />
        <ListRowButton title={t('programMesocyclesTitle')} subtitle={t('programMesocyclesMeaning')} systemImage={Symbol.library} onPress={() => push({ screen: 'mesocycles' })} />
        <ListRowButton title={t('trainingWorkoutsRow')} systemImage={Symbol.workout} onPress={() => push({ screen: 'workouts' })} />
        <ListRowButton title={t('trainingExercisesRow')} systemImage={Symbol.exercise} onPress={() => push({ screen: 'exercises' })} />
        <ListRowButton title={t('workoutHistoryTitle')} systemImage={Symbol.history} onPress={() => push({ screen: 'workoutHistory' })} />
      </Section>
    </>
  );
}

/** The mesocycle being followed, or a way to pick one. */
function Following({ onEditMesocycle }: Pick<TrainingContentProps, 'onEditMesocycle'>) {
  const { push } = useNavigation();
  const now = useNow();
  const { status, active, current, sessions } = usePrograms();
  if (active && status === 'ready') {
    return (
      <ActiveMesocycle key={active.id} mesocycle={active} macrocycle={current} sessions={sessions} now={now} onEdit={() => onEditMesocycle(active)} />
    );
  }
  return (
    <Section>
      {status === 'loading' ? (
        <LoadingView />
      ) : status === 'failed' ? (
        <LoadFailure title={t('trainingAnalyticsLoadFailure')} />
      ) : (
        <ContentUnavailableView
          title={t('programNoActiveMesocycle')}
          systemImage={Symbol.mesocycle}
          description={t('programMesocycleMeaning')}
          actions={
            <Button onPress={() => push({ screen: 'mesocycles' })} modifiers={[buttonStyle('borderedProminent')]}>
              <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('programChooseMesocycle')}</Text>
            </Button>
          }
        />
      )}
    </Section>
  );
}

function LastWorkout() {
  const { push } = useNavigation();
  const { sessions } = usePrograms();
  const last = useMemo(() => finishedWorkouts(sessions)[0], [sessions]);
  const records = useMemo(() => (last ? personalRecords(last, sessions).length : 0), [last, sessions]);
  if (!last) return null;
  return (
    <Section title={t('trainingLastWorkout')}>
      <ListRowButton
        title={last.name}
        subtitle={sessionFigures(last)}
        detail={format.dayMonth(last.dateCreated)}
        onPress={() => push({ screen: 'workoutDetail', sessionId: last.id })}
      />
      {records > 0 ? (
        <Chip
          text={t('programPrCount', { count: records })}
          systemImage={Symbol.personalRecord}
          iconInk={Colors.personalRecord}
          ink={Ink.primary}
          fill={Tinted.personalRecord}
        />
      ) : null}
    </Section>
  );
}

/** Exercises, workouts, and the days of the user's own mesocycles. */
function SearchResults({ query }: { query: string }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const own = valueOf(useLive(sources.exercises(uid)));
  const mine = valueOf(useLive(sources.workouts(uid)));
  const cycles = valueOf(useLive(sources.mesocycles(uid)));
  const library = useMemo(() => exerciseLibrary(own ?? []), [own]);
  const exercises = useMemo(() => findExercises(library, query), [library, query]);
  const workouts = findWorkouts(mine ?? [], query);
  const days = mesocycleDays(cycles ?? [], query);
  if (exercises.length + workouts.length + days.length === 0) {
    return (
      <Section>
        <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
      </Section>
    );
  }
  return (
    <>
      {exercises.length > 0 ? (
        <Section title={t('trainingExercisesRow')}>
          {exercises.slice(0, mostExercises).map(({ id, name, description, imageUrl }) => (
            <ListRowButton
              key={id}
              title={name}
              subtitle={description || undefined}
              picture={{ name, image: imageUrl }}
              onPress={() => push({ screen: 'exerciseDetail', exerciseId: id })}
            />
          ))}
        </Section>
      ) : null}
      {workouts.length + days.length > 0 ? (
        <Section title={t('trainingWorkoutsRow')}>
          {days.flatMap(({ mesocycle, days: plans }) => plans.map((plan) => <WorkoutButton key={`${mesocycle.id} ${plan.workoutId}`} plan={plan} mesocycleId={mesocycle.id} />))}
          {workouts.map((plan) => (
            <WorkoutButton key={plan.workoutId} plan={plan} />
          ))}
        </Section>
      ) : null}
    </>
  );
}

/** Enough to find one by name. The exercise library lists the rest, and the workouts below stay in reach. */
const mostExercises = 12;
