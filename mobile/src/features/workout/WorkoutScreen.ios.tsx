import {
  Button,
  Divider,
  HStack,
  Host,
  Image,
  Label,
  List,
  Menu,
  NavigationStack,
  ProgressView,
  ScrollView,
  Section,
  Spacer,
  Text,
  Toolbar,
  ToolbarItem,
  VStack,
  ZStack,
} from '@expo/ui/swift-ui';
import {
  Animation,
  accessibilityAddTraits,
  accessibilityElement,
  accessibilityHint,
  accessibilityLabel,
  accessibilityValue,
  animation,
  background,
  buttonStyle,
  clipShape,
  contentShape,
  disabled,
  fixedSize,
  foregroundStyle,
  frame,
  labelStyle,
  lineLimit,
  listRowBackground,
  listRowSeparator,
  listSectionMargins,
  monospacedDigit,
  multilineTextAlignment,
  navigationBarTitleDisplayMode,
  navigationTitle,
  padding,
  progressViewStyle,
  scrollIndicators,
  shapes,
  strokeBorder,
  tint,
} from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';
import { Alert } from 'react-native';

import { BundledImage, CallToActionButton, Chip } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';

import { t } from '@/l10n';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { type Action, type Exercise, type Workout, correctionTarget, currentExercise, findSet, primarySlot, progress, rirChoices, rirText } from './model';
import { SetKeypad } from './SetKeypad';
import { AddSetRow, RestRow, SetRow, SetTableHeadings } from './SetTable';
import { correctionTitle, slotTitle, workoutDate } from './text';
import { useLogSet, useWorkout } from './WorkoutProvider';

/** Room at the end of the list, so its last row scrolls clear of the button or the keypad. */
const footRoom = { button: 120, keypad: 300 } as const;

/** The active workout: the strip of exercises, the current one's sets, and one button that does what is next. */
export function WorkoutScreen() {
  const { workout, dispatch, end } = useWorkout();
  const onLog = useLogSet();
  const exercise = workout && currentExercise(workout);
  if (!workout || !exercise) return null;

  const keypadSet = workout.keypad && findSet(workout, workout.keypad.setId)?.set;
  const discard = () =>
    Alert.alert(t('trackerDiscardTitle'), t('trackerDiscardMessage'), [
      { text: t('trackerCancel'), style: 'cancel' },
      { text: t('trackerDiscard'), style: 'destructive', onPress: () => leave(end) },
    ]);

  return (
    <Host style={{ flex: 1 }}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle(workout.name), navigationBarTitleDisplayMode('inline')]}>
          <ZStack alignment="bottom" modifiers={[background(Colors.canvas, { ignoresSafeAreaEdges: 'all' })]}>
            <VStack spacing={0}>
              <ExerciseStrip workout={workout} dispatch={dispatch} />
              <List modifiers={[scrollIndicators('hidden')]}>
                <ExerciseCard key={exercise.id} exercise={exercise} workout={workout} dispatch={dispatch} onLog={onLog} />
                <Section>
                  <Spacer modifiers={[frame({ height: keypadSet ? footRoom.keypad : footRoom.button }), listRowBackground('clear'), listRowSeparator('hidden')]} />
                </Section>
              </List>
            </VStack>
            {workout.keypad && keypadSet ? (
              <SetKeypad keypad={workout.keypad} set={keypadSet} dispatch={dispatch} onLog={onLog} />
            ) : (
              <Foot workout={workout} dispatch={dispatch} onLog={onLog} onFinish={() => leave(end)} />
            )}
          </ZStack>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button systemImage={Symbol.minimize} label={t('trackerMinimize')} onPress={() => router.back()} modifiers={[iconOnly]} />
            </ToolbarItem>
            <ToolbarItem placement="principal">
              <Title workout={workout} />
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Menu label={t('trackerOptions')} systemImage={Symbol.more} modifiers={[iconOnly]}>
                <Button label={t('trackerFinishTitle')} systemImage={Symbol.selected} onPress={() => leave(end)} />
                <Divider />
                <Button label={t('trackerDiscard')} systemImage={Symbol.delete} role="destructive" onPress={discard} />
              </Menu>
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </Host>
  );
}

const iconOnly = labelStyle('iconOnly');

function leave(end: () => void) {
  router.back();
  end();
}

/** The workout's name over its date and running clock. */
function Title({ workout }: { workout: Workout }) {
  return (
    <VStack spacing={0} modifiers={[accessibilityElement('combine')]}>
      <Text modifiers={[Type.rowTitleStrong, lineLimit(1)]}>{workout.name}</Text>
      <HStack spacing={0} modifiers={[Type.label, monospacedDigit()]}>
        <Text>{`${workoutDate(workout.startedAt)} · `}</Text>
        <Text date={new Date(workout.startedAt)} dateStyle="timer" />
      </HStack>
    </VStack>
  );
}

// The strip

/** The workout as a row of thumbnails, each underlined with its progress. A tap opens that exercise. */
function ExerciseStrip({ workout, dispatch }: { workout: Workout; dispatch: (action: Action) => void }) {
  return (
    <ScrollView axes="horizontal" showsIndicators={false} modifiers={[fixedSize({ horizontal: false, vertical: true })]}>
      <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l, bottom: Spacing.xs })]}>
        {workout.exercises.map((exercise) => (
          <StripItem
            key={exercise.id}
            exercise={exercise}
            isCurrent={exercise.id === workout.currentExerciseId}
            onPress={() => dispatch({ type: 'selectExercise', exerciseId: exercise.id })}
          />
        ))}
      </HStack>
    </ScrollView>
  );
}

function StripItem({ exercise, isCurrent, onPress }: { exercise: Exercise; isCurrent: boolean; onPress: () => void }) {
  const { done, total, fraction } = progress(exercise);
  const progressText = t('trackerStripProgress', { done, total });
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(exercise.name),
        accessibilityValue(isCurrent ? t('trackerStripCurrent', { progress: progressText }) : progressText),
        accessibilityHint(t('trackerOpensExercise')),
        ...(isCurrent ? [accessibilityAddTraits(['isSelected'])] : []),
      ]}>
      <VStack spacing={Spacing.xs} modifiers={[padding({ vertical: Spacing.xs }), frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        <BundledImage
          source={exercise.image}
          modifiers={[
            frame({ width: ControlSize.thumbnail, height: ControlSize.thumbnail }),
            background(Colors.surface),
            clipShape('roundedRectangle', Radius.s),
            // Ringed as well as tinted, so the current exercise is not marked by color alone.
            ...(isCurrent
              ? [strokeBorder({ color: Colors.accent, style: { lineWidth: 2 }, shape: 'roundedRectangle', cornerRadius: Radius.s })]
              : []),
          ]}
        />
        <ProgressView
          value={fraction}
          modifiers={[
            progressViewStyle('linear'),
            tint(total > 0 && done === total ? Colors.success : isCurrent ? Colors.accent : 'secondary'),
            frame({ width: ControlSize.thumbnail }),
          ]}
        />
      </VStack>
    </Button>
  );
}

// The card

type CardProps = { exercise: Exercise; workout: Workout; dispatch: (action: Action) => void; onLog: (setId: string) => void };

function ExerciseCard({ exercise, workout, dispatch, onLog }: CardProps) {
  return (
    <Section
      header={
        <HStack spacing={Spacing.s}>
          <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), accessibilityAddTraits(['isHeader'])]}>{exercise.name}</Text>
          <Spacer />
          <Menu
            label={
              <Image systemName={Symbol.more} modifiers={[Type.sectionTitle, frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]} />
            }
            modifiers={[buttonStyle('plain'), accessibilityLabel(t('trackerExerciseOptions'))]}>
            <Button label={t('trackerAddSet')} systemImage={Symbol.add} onPress={() => dispatch({ type: 'addSet' })} />
          </Menu>
        </HStack>
      }
      modifiers={[listSectionMargins({ edges: 'top', length: Spacing.s }), animation(Animation.smooth(), exercise.sets.length)]}>
      {exercise.progressionNote ? <ProgressionNote text={exercise.progressionNote} onDismiss={() => dispatch({ type: 'dismissNote' })} /> : null}
      <SetTableHeadings />
      {exercise.sets.flatMap((set) => [
        <SetRow key={set.id} exercise={exercise} set={set} keypad={workout.keypad} dispatch={dispatch} onLog={onLog} />,
        ...(workout.rest?.setId === set.id ? [<RestRow key={`${set.id}-rest`} rest={workout.rest} />] : []),
      ])}
      <AddSetRow onPress={() => dispatch({ type: 'addSet' })} />
    </Section>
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
        <Label title={t('workoutSettingsSmartProgression')} systemImage={Symbol.smartProgression} modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary)]} />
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

// The foot

type FootProps = { workout: Workout; dispatch: (action: Action) => void; onLog: (setId: string) => void; onFinish: () => void };

/** One button for whatever comes next, with +15s beside it and the last set to correct above it while resting. */
function Foot({ workout, dispatch, onLog, onFinish }: FootProps) {
  const slot = primarySlot(workout);
  const press = () => {
    switch (slot.kind) {
      case 'log':
        return onLog(slot.setId);
      case 'skipRest':
        return dispatch({ type: 'skipRest' });
      case 'next':
        return dispatch({ type: 'selectExercise', exerciseId: slot.exerciseId });
      case 'finish':
        return onFinish();
    }
  };
  const title = slotTitle(workout, slot);

  return (
    <VStack
      spacing={Spacing.s}
      modifiers={[padding({ horizontal: Spacing.l, bottom: Spacing.s }), animation(Animation.smooth(), slot.kind === 'skipRest')]}>
      <CorrectionBar workout={workout} dispatch={dispatch} />
      <HStack spacing={Spacing.s}>
        <CallToActionButton onPress={press} label={title}>
          {slot.kind === 'skipRest'
            ? [
                <Text key="title">{title}</Text>,
                <Text
                  key="clock"
                  timerInterval={{ lower: new Date(workout.rest?.startedAt ?? slot.endsAt), upper: new Date(slot.endsAt) }}
                  countsDown
                  modifiers={[monospacedDigit(), frame({ maxWidth: 48 })]}
                />,
              ]
            : [
                <Text key="title" modifiers={[lineLimit(2), multilineTextAlignment('center')]}>
                  {title}
                </Text>,
              ]}
        </CallToActionButton>
        {slot.kind === 'skipRest' ? (
          <CallToActionButton isPrimary={false} label={t('trackerAddRestSpoken')} onPress={() => dispatch({ type: 'addRest', seconds: 15 })}>
            <Text>{t('trackerAddRestShort')}</Text>
          </CallToActionButton>
        ) : null}
      </HStack>
    </VStack>
  );
}

function CorrectionBar({ workout, dispatch }: { workout: Workout; dispatch: (action: Action) => void }) {
  const target = correctionTarget(workout);
  if (!target) return null;
  const { exercise, set } = target;
  return (
    <VStack
      alignment="leading"
      spacing={Spacing.xxs}
      modifiers={[
        padding({ horizontal: Spacing.m, vertical: Spacing.xs }),
        background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl, roundedCornerStyle: 'continuous' })),
      ]}>
      <HStack spacing={Spacing.s}>
        <Image systemName={Symbol.success} modifiers={[Type.labelStrong, foregroundStyle(Colors.success)]} />
        <Text modifiers={[Type.labelStrong, monospacedDigit(), lineLimit(2), frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          {correctionTitle(exercise, set)}
        </Text>
        <RepsButton systemImage={Symbol.decrease} label={t('trackerRemoveRep')} isDisabled={(set.reps ?? 0) <= 1} onPress={() => dispatch({ type: 'correctReps', setId: set.id, delta: -1 })} />
        <RepsButton systemImage={Symbol.add} label={t('trackerAddRep')} onPress={() => dispatch({ type: 'correctReps', setId: set.id, delta: 1 })} />
        <Button onPress={() => dispatch({ type: 'unlog', setId: set.id })} modifiers={[buttonStyle('borderless')]}>
          <Text modifiers={[Type.labelStrong, frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>{t('trackerUndo')}</Text>
        </Button>
      </HStack>
      <HStack spacing={Spacing.m}>
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('trackerRirTitle')}</Text>
        <ScrollView axes="horizontal" showsIndicators={false} modifiers={[fixedSize({ horizontal: false, vertical: true })]}>
          <HStack spacing={Spacing.s}>
            {rirChoices.map((rir) => {
              const isSelected = set.rir === rir;
              return (
                <Button
                  key={rir}
                  onPress={() => dispatch({ type: 'toggleRir', setId: set.id, rir })}
                  modifiers={[
                    buttonStyle('borderless'),
                    accessibilityLabel(t('trackerRirChip', { value: rirText(rir) })),
                    ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : []),
                  ]}>
                  <HStack modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
                    <Chip text={rirText(rir)} ink={isSelected ? Colors.onAccent : Colors.accent} fill={isSelected ? Colors.accent : Tinted.accent} />
                  </HStack>
                </Button>
              );
            })}
          </HStack>
        </ScrollView>
      </HStack>
    </VStack>
  );
}

function RepsButton({ systemImage, label, isDisabled = false, onPress }: { systemImage: 'plus' | 'minus'; label: string; isDisabled?: boolean; onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('borderless'), disabled(isDisabled), accessibilityLabel(label)]}>
      <Image
        systemName={systemImage}
        modifiers={[
          Type.labelStrong,
          frame({ width: ControlSize.row, height: ControlSize.row }),
          background(Colors.secondaryFill, shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' })),
          contentShape(shapes.rectangle()),
        ]}
      />
    </Button>
  );
}
