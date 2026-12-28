import {
  BottomSheet, Button, ContentUnavailableView, HStack, Host, List, Menu, NavigationStack, Section, Spacer, Text, Toolbar, ToolbarItem, VStack, ZStack,
} from '@expo/ui/swift-ui';
import {
  accessibilityElement, background, buttonStyle, foregroundStyle, frame, labelStyle, lineLimit, listRowBackground, listRowSeparator, monospacedDigit,
  navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, tint,
} from '@expo/ui/swift-ui/modifiers';
import { activateKeepAwakeAsync, deactivateKeepAwake } from 'expo-keep-awake';
import { router } from 'expo-router';
import { type ReactElement, useEffect, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { Symbol } from '@/design/symbols';
import { Colors, Type } from '@/design/tokens';
import { ReadableWidth } from '@/design/views';
import { WorkoutDetailScreen } from '@/features/history/WorkoutDetailScreen';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';
import type { WorkoutExercise } from '@/models/training';
import type { Route } from '@/routes';
import { ScreenSheet, Tab } from '@/screens';

import { EquipmentSheet } from './EquipmentSheet';
import { ExerciseCard, type ExerciseSheet } from './ExerciseCard';
import { ExerciseSettingsSheet } from './ExerciseSettingsSheet';
import { ExerciseStrip } from './ExerciseStrip';
import { Foot } from './Foot';
import { type Tracker, clockStart, currentExercise, findSet, hasLoggedSet, insightKey, setsLeft } from './model';
import { PlateCalculator } from './PlateCalculator';
import { type PlateSetup, plateSetup } from './plates';
import { SetKeypad, keypadRoom } from './SetKeypad';
import { TargetsSheet } from './TargetsSheet';
import { workoutDate } from './text';
import { useFinishWorkout } from './useFinishWorkout';
import { useStillTraining } from './useStillTraining';
import { type Work, useInsights, useWorkout } from './useWorkout';
import { usePinnedNotes } from './usePinnedNotes';
import { ExerciseNotesSheet, ExercisePicker, NotesSheet } from './WorkoutSheets';

/** Room at the end of the list for its last row to scroll clear of the button. */
const buttonRoom = 160;
const iconOnly = labelStyle('iconOnly');

/** A sheet to open at once, for a picture of it. */
export type OpeningSheet = 'plates' | 'equipment' | 'settings';

/** The workout under way, then what it came to once it is finished. */
export function WorkoutScreen({ opens }: { opens?: OpeningSheet }) {
  const work = useWorkout();
  const { tracker, surroundings, dispatch } = work;
  const { finish, discard } = useFinishWorkout(surroundings);
  const [finishedId, setFinishedId] = useState<string>();
  const save = async (endedAt?: Date) => setFinishedId(await finish(endedAt));

  useStillTraining(tracker, { onKeepGoing: () => dispatch({ type: 'seen' }), onFinish: (at) => void save(at) });

  const staysAwake = tracker !== undefined && surroundings.settings.keepAlive;
  useEffect(() => {
    if (!staysAwake) return;
    // A screen that can't be kept awake simply sleeps.
    activateKeepAwakeAsync('workout').catch(() => undefined);
    return () => void deactivateKeepAwake('workout').catch(() => undefined);
  }, [staysAwake]);

  if (finishedId) {
    return (
      <Tab>
        <WorkoutDetailScreen sessionId={finishedId} onClose={() => router.back()} />
      </Tab>
    );
  }
  return (
    <Host style={{ flex: 1 }}>
      {tracker ? (
        <Active
          work={{ ...work, tracker }}
          opens={opens}
          onFinish={save}
          onDiscard={() => {
            router.back();
            discard();
          }}
        />
      ) : (
        <NavigationStack modifiers={[tint(Colors.accent)]}>
          <Toolbar>
            <ContentUnavailableView title={t('trackerNoWorkoutTitle')} systemImage={Symbol.workout} description={t('trackerNoWorkoutMessage')} />
            <Toolbar.Content>
              <Minimize />
            </Toolbar.Content>
          </Toolbar>
        </NavigationStack>
      )}
    </Host>
  );
}

const Minimize = () => (
  <ToolbarItem placement="cancellationAction">
    <Button systemImage={Symbol.minimize} label={t('trackerMinimize')} onPress={() => router.back()} modifiers={[iconOnly]} />
  </ToolbarItem>
);

type SheetKind = { of: 'add' | 'workoutNotes' | 'finish' } | { of: ExerciseSheet; exercise: WorkoutExercise } | { of: 'plates'; setup: PlateSetup; gym: GymProfile } | { of: 'screen'; route: Route };

type ActiveProps = { work: Work; opens?: OpeningSheet; onFinish: () => Promise<void>; onDiscard: () => void };

function Active({ work, opens, onFinish, onDiscard }: ActiveProps) {
  const { tracker, surroundings, dispatch } = work;
  const { session, keypad } = tracker;
  const insights = useInsights(session, surroundings);
  const { pinnedNotes } = usePinnedNotes();

  const [isPresented, setIsPresented] = useState(false);
  // Outlives the sheet's closing, so it doesn't empty on its way out.
  const [sheet, setSheet] = useState<SheetKind>();
  const present = (next: SheetKind) => {
    dispatch({ type: 'closeKeypad' });
    setSheet(next);
    setIsPresented(true);
  };
  const close = () => setIsPresented(false);
  /** Run once the sheet has gone: the screen under it must not change while it leaves. */
  const afterClose = useRef<() => void>(undefined);

  /** Over the keypad, which is there again once it closes. */
  const openPlates = (setup: PlateSetup) => {
    if (!surroundings.gym) return;
    setSheet({ of: 'plates', setup, gym: surroundings.gym });
    setIsPresented(true);
  };

  const opening = useRef(opens);
  useEffect(() => {
    const exercise = currentExercise(tracker);
    // The equipment is the gym's, which is read a moment later.
    if (!opening.current || !surroundings.gym || !exercise) return;
    if (opening.current === 'plates') {
      const typed = findSet(session, keypad?.setId);
      const setup = typed && plateSetup(typed.exercise, typed.set, surroundings);
      if (setup) openPlates(setup);
    } else present({ of: opening.current, exercise });
    opening.current = undefined;
  });

  const discard = async () => {
    if (await confirmed(t('trackerDiscardTitle'), t('trackerDiscardMessage'), t('trackerDiscardConfirm'))) onDiscard();
  };
  /** Asks only when something would be left out. Notes are in the menu, before and after. */
  const askToFinish = () => {
    if (hasLoggedSet(tracker)) return setsLeft(tracker) === 0 ? void onFinish() : present({ of: 'finish' });
    Alert.alert(t('trackerNoSetsTitle'), undefined, [
      { text: t('trackerDiscard'), style: 'destructive', onPress: onDiscard },
      { text: t('trackerSaveAnyway'), onPress: () => present({ of: 'finish' }) },
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };

  const sheetContent = (): ReactElement | null => {
    switch (sheet?.of) {
      case 'add':
        return (
          <ExercisePicker
            onClose={close}
            onPick={(exercises) => {
              dispatch({ type: 'addExercises', exercises });
              close();
            }}
          />
        );
      case 'swap':
        return (
          <ExercisePicker
            alternatives={sheet.exercise.substituteExerciseIds ?? []}
            onClose={close}
            onPick={([replacement]) => {
              if (replacement) dispatch({ type: 'swap', exerciseId: sheet.exercise.id, replacement });
              close();
            }}
          />
        );
      case 'notes': {
        const { exercise } = sheet;
        return (
          <ExerciseNotesSheet
            exercise={exercise}
            lastTime={insights.last[insightKey(exercise, session)]?.notes?.trim()}
            onSave={(text) => dispatch({ type: 'exerciseNotes', exerciseId: exercise.id, text })}
            onClose={close}
          />
        );
      }
      case 'equipment':
        return (
          <EquipmentSheet
            work={work}
            exercise={sheet.exercise}
            onGymEdited={() => {
              afterClose.current = () => dispatch({ type: 'refit', exerciseId: sheet.exercise.id });
            }}
            onClose={close}
          />
        );
      case 'settings':
      case 'targets': {
        const { of, exercise } = sheet;
        const own = surroundings.library.get(exercise.templateId);
        if (!own) return null;
        if (of === 'settings') return <ExerciseSettingsSheet work={work} exercise={exercise} own={own} onClose={close} />;
        return <TargetsSheet exercise={exercise} own={own} onSave={(targets) => dispatch({ type: 'setTargets', exerciseId: exercise.id, targets })} onClose={close} />;
      }
      case 'screen':
        return <ScreenSheet route={sheet.route} onClose={close} />;
      case 'plates':
        return <PlateCalculator setup={sheet.setup} gym={sheet.gym} onClose={close} />;
      case 'workoutNotes':
      case 'finish': {
        const isFinishing = sheet.of === 'finish';
        return (
          <NotesSheet
            title={t(isFinishing ? 'trackerFinishTitle' : 'trackerWorkoutNotesTitle')}
            message={isFinishing && setsLeft(tracker) > 0 ? t('trackerSetsLeft', { count: setsLeft(tracker) }) : undefined}
            saveLabel={t(isFinishing ? 'trackerFinish' : 'trackerSave')}
            fields={[{ label: t('trackerNotes'), initial: session.notes ?? '' }]}
            onClose={close}
            onSave={([text = '']) => {
              dispatch({ type: 'workoutNotes', text });
              if (isFinishing) afterClose.current = () => void onFinish();
              close();
            }}
          />
        );
      }
      default:
        return null;
    }
  };

  return (
    <BottomSheet
      isPresented={isPresented}
      onIsPresentedChange={setIsPresented}
      onDismiss={() => {
        afterClose.current?.();
        afterClose.current = undefined;
      }}
      anchor={
        <NavigationStack modifiers={[tint(Colors.accent)]}>
          <Toolbar modifiers={[navigationTitle(session.name), navigationBarTitleDisplayMode('inline')]}>
            {session.exercises.length === 0 ? (
              <ContentUnavailableView
                title={t('trackerNoExercisesTitle')}
                systemImage={Symbol.exercise}
                description={t('trackerNoExercisesMessage')}
                actions={
                  <Button onPress={() => present({ of: 'add' })} modifiers={[buttonStyle('borderedProminent')]}>
                    <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('trackerAddExercise')}</Text>
                  </Button>
                }
              />
            ) : (
              <ReadableWidth>
                <ZStack alignment="bottom" modifiers={[background(Colors.canvas, { ignoresSafeAreaEdges: 'all' })]}>
                  <VStack spacing={0}>
                    <ExerciseStrip work={work} onAdd={() => present({ of: 'add' })} />
                    <List modifiers={[scrollIndicators('hidden')]}>
                      <ExerciseCard
                        work={work}
                        insights={insights}
                        pinnedNotes={pinnedNotes}
                        onOpen={(of, exercise) => present({ of, exercise })}
                      />
                      <Section>
                        <Spacer modifiers={[frame({ height: keypad ? keypadRoom : buttonRoom }), listRowBackground('clear'), listRowSeparator('hidden')]} />
                      </Section>
                    </List>
                  </VStack>
                  {keypad ? <SetKeypad work={work} onPlates={openPlates} /> : <Foot work={work} onFinish={askToFinish} />}
                </ZStack>
              </ReadableWidth>
            )}
            <Toolbar.Content>
              <Minimize />
              <ToolbarItem placement="principal">
                <Title tracker={tracker} />
              </ToolbarItem>
              <ToolbarItem placement="topBarTrailing">
                <Menu label={t('trackerOptions')} systemImage={Symbol.more} modifiers={[iconOnly]}>
                  <Section>
                    <Button
                      label={t(tracker.pausedAt === undefined ? 'trackerPause' : 'trackerResume')}
                      systemImage={tracker.pausedAt === undefined ? Symbol.pause : Symbol.start}
                      onPress={() => dispatch({ type: 'togglePause' })}
                    />
                    <Button label={t('trackerFinishMenu')} systemImage={Symbol.selected} onPress={askToFinish} />
                  </Section>
                  <Section>
                    <Button label={t('trackerAddExercise')} systemImage={Symbol.add} onPress={() => present({ of: 'add' })} />
                    <Button label={t('trackerNotesMenu')} systemImage={Symbol.note} onPress={() => present({ of: 'workoutNotes' })} />
                  </Section>
                  <Section>
                    <Button
                      label={t('settingsWorkoutSettings')}
                      systemImage={Symbol.settings}
                      onPress={() => present({ of: 'screen', route: { screen: 'settings', page: 'workout' } })}
                    />
                    {surroundings.gym ? (
                      <Button
                        label={t('gymSettingsMenu')}
                        systemImage={Symbol.gym}
                        onPress={() => surroundings.gym && present({ of: 'screen', route: { screen: 'gym', gymId: surroundings.gym.id } })}
                      />
                    ) : null}
                  </Section>
                  <Section>
                    <Button label={t('trackerDiscard')} systemImage={Symbol.delete} role="destructive" onPress={() => void discard()} />
                  </Section>
                </Menu>
              </ToolbarItem>
            </Toolbar.Content>
          </Toolbar>
        </NavigationStack>
      }>
      {sheetContent()}
    </BottomSheet>
  );
}

/** The workout's name over its date and running clock, which stops while it is paused. */
function Title({ tracker }: { tracker: Tracker }) {
  const { session, pausedAt } = tracker;
  return (
    <VStack spacing={0} modifiers={[accessibilityElement('combine')]}>
      <Text modifiers={[Type.rowTitleStrong, lineLimit(1)]}>{session.name}</Text>
      <HStack spacing={0} modifiers={[Type.label, monospacedDigit()]}>
        <Text>{`${workoutDate(session.dateCreated)} · `}</Text>
        {pausedAt === undefined ? <Text date={clockStart(tracker)} dateStyle="timer" /> : <Text>{t('trackerPaused')}</Text>}
      </HStack>
    </VStack>
  );
}
