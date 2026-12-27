import { Button, ContentUnavailableView, HStack, Image, Label, Section, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHint, accessibilityLabel, buttonStyle, contentShape, controlSize, fixedSize, foregroundStyle, frame, lineLimit, monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { useUserData } from '@/data/LiveProvider';
import { bordered, Chevron, ExerciseDisc, Glyph, type SymbolName, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { targetsIn } from '@/features/library/workouts';
import { personalRecords, recordText, sessionFigures } from '@/features/workout/stats';
import { programDay, useStartWorkout } from '@/features/workout/useStartWorkout';
import { formatNumber, t } from '@/l10n';
import type { SetTarget, WorkoutSession, WorkoutTemplate } from '@/models/training';
import { useNavigation } from '@/navigation';

import { type Slot, microcycleCount } from './schedule';
import type { Planned, TodaysWorkout } from './todaysWorkout';
import { useProgramActions } from './useProgramActions';
import { useStartingFigures } from './useStartingFigures';

type Props = { workout: TodaysWorkout; sessions: readonly WorkoutSession[] };

/** What the program holds for today: a workout to start, a rest day, or what today's workout came to. */
export function TodaysWorkoutCard(props: Props) {
  const { push } = useNavigation();
  const { startPlan, startEmpty } = useStartWorkout();
  const { skip, repeat } = useProgramActions();
  const actions: Actions = {
    onStart: (planned: Planned) => startPlan(planned.plan, programDay(planned)), onStartEmpty: startEmpty,
    onChoose: () => push({ screen: 'mesocycles' }),
    onSkip: (slot: Slot) => void skip(slot), onRepeat: () => void repeat(),
    onOpen: ({ plan, mesocycle, slot }: Planned) => push({ screen: 'workoutPlan', workoutId: plan.workoutId, mesocycleId: mesocycle.id, microcycle: slot.cycleIndex + 1 }),
  };
  return <Section title={t('programTodaysWorkout')}>{content({ ...props, ...actions })}</Section>;
}

type Actions = {
  onStart: (planned: Planned) => void;
  onOpen: (planned: Planned) => void;
  onSkip: (slot: Slot) => void;
  onStartEmpty: () => void;
  onChoose: () => void;
  onRepeat: () => void;
};

function content({ workout, sessions, onStart, onOpen, onSkip, onStartEmpty, onChoose, onRepeat }: Props & Actions) {
  switch (workout.kind) {
    case 'planned':
      return <PlannedWorkout planned={workout} sessions={sessions} onStart={() => onStart(workout)} onOpen={() => onOpen(workout)} onSkip={() => onSkip(workout.slot)} />;
    case 'done':
      return <DoneWorkout plan={workout.plan} session={workout.session} sessions={sessions} />;
    case 'rest': {
      const { next } = workout;
      return (
        <VStack alignment="leading" spacing={Spacing.m}>
          <Footer symbol={Symbol.restDay} title={t('programRestDay')} subtitle={t('programRestDayMessage')} />
          {next ? (
            <Button
              onPress={() => onStart(next)}
              modifiers={[...bordered, controlSize('large'), accessibilityHint(t('programStartInsteadHint'))]}>
              <Label title={t('programStartInstead', { name: next.plan.name })} systemImage={Symbol.start} modifiers={[foregroundStyle(Ink.primary), frame({ maxWidth: Infinity })]} />
            </Button>
          ) : null}
        </VStack>
      );
    }
    case 'macrocycleComplete':
      return (
        <ContentUnavailableView
          title={t('programMacrocycleComplete', { name: workout.name })}
          systemImage={Symbol.success}
          description={t('programMacrocycleCompleteMessage')}
          actions={
            <>
              <ProminentButton label={t('programRepeatMacrocycle')} onPress={onRepeat} />
              <QuietButton label={t('programChooseMesocycle')} onPress={onChoose} />
            </>
          }
        />
      );
    case 'nothingScheduled':
    case 'noMesocycle': {
      const hasMesocycle = workout.kind === 'nothingScheduled';
      return (
        <ContentUnavailableView
          title={t(hasMesocycle ? 'programNothingScheduled' : 'programNoActiveMesocycle')}
          systemImage={hasMesocycle ? Symbol.rest : Symbol.mesocycle}
          description={t('programEmptyWorkoutMessage')}
          actions={
            <>
              <ProminentButton label={t('startEmptyWorkout')} onPress={onStartEmpty} />
              {hasMesocycle ? null : <QuietButton label={t('programChooseMesocycle')} onPress={onChoose} />}
            </>
          }
        />
      );
    }
  }
}

function ProminentButton({ label, onPress }: { label: string; onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('borderedProminent')]}>
      <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{label}</Text>
    </Button>
  );
}

/** The glyph, title and subtitle along the foot of each card. */
function Footer({ symbol, tint = Colors.accent, title, subtitle, trailing }: {
  symbol: SymbolName;
  tint?: typeof Colors.accent;
  title: string;
  subtitle: string;
  trailing?: ReactNode;
}) {
  return (
    <HStack spacing={Spacing.m} modifiers={[accessibilityElement('combine')]}>
      <Glyph name={symbol} style={tint} />
      <VStack alignment="leading" spacing={Spacing.xxs}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary), lineLimit(1)]}>{title}</Text>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>{subtitle}</Text>
      </VStack>
      <Spacer />
      {trailing}
    </HStack>
  );
}

/** "Week 3 of 6 · Day 2 · ~55 min" */
function plannedSubtitle({ slot, mesocycle, minutes }: Planned) {
  const day = t('programWeekDay', { week: slot.cycleIndex + 1, weeks: microcycleCount(mesocycle), day: slot.position + 1 });
  return minutes === undefined ? day : `${day} · ${t('programMinutesEstimate', { minutes })}`;
}

/** "3 × 8–12", from the plan */
function targetText(targets: readonly SetTarget[]): string | undefined {
  const first = targets[0];
  const low = first?.minReps ?? first?.maxReps;
  if (low === undefined) return targets.length > 0 ? t('setCount', { count: targets.length }) : undefined;
  const high = first?.maxReps ?? low;
  return `${formatNumber(targets.length)} × ${high === low ? formatNumber(low) : `${formatNumber(low)}–${formatNumber(high)}`}`;
}

type PlannedWorkoutProps = { planned: Planned; sessions: readonly WorkoutSession[]; onStart: () => void; onOpen: () => void; onSkip: () => void };

/** How many of its exercises the card has room for. */
const shown = 4;

function PlannedWorkout({ planned, sessions, onStart, onOpen, onSkip }: PlannedWorkoutProps) {
  const { isUnderWay } = useStartWorkout();
  const exercises = planned.plan.exercises.slice(0, shown);
  const starting = useStartingFigures(planned, sessions, shown);
  const targets = exercises.map((planning, index) => ({
    name: planning.exercise.name,
    target: starting[index] ?? targetText(targetsIn(planning, planned.slot.cycleIndex + 1)),
  }));
  const more = planned.plan.exercises.length - exercises.length;
  return (
    <VStack alignment="leading" spacing={Spacing.l} modifiers={[padding({ vertical: Spacing.xs })]}>
      <Button onPress={onOpen} modifiers={[buttonStyle('plain'), accessibilityHint(t('programOpensTodaysWorkout'))]}>
        <VStack alignment="leading" spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
          <HStack spacing={Spacing.m} modifiers={[accessibilityElement('combine')]}>
            <VStack alignment="leading" spacing={Spacing.xxs}>
              <Text modifiers={[Type.title, foregroundStyle(Ink.primary), lineLimit(2)]}>{planned.plan.name}</Text>
              <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>{plannedSubtitle(planned)}</Text>
            </VStack>
            <Spacer />
            <Chevron />
          </HStack>
          <HStack spacing={-Spacing.s}>
            {exercises.map(({ id, exercise }) => (
              <ExerciseDisc key={id} name={exercise.name} image={exercise.imageUrl} />
            ))}
          </HStack>
          <VStack
            alignment="leading"
            spacing={Spacing.s}
            modifiers={[accessibilityElement('ignore'), accessibilityLabel(targets.map(({ name, target }) => [name, target].filter(Boolean).join(' · ')).join(', '))]}>
            {targets.map(({ name, target }, index) => (
              <HStack key={index} spacing={Spacing.m}>
                <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.primary), lineLimit(1), frame({ maxWidth: Infinity, alignment: 'leading' })]}>{name}</Text>
                {target ? <Text modifiers={[Type.metricSmall, foregroundStyle(Ink.secondary), monospacedDigit(), fixedSize()]}>{target}</Text> : null}
              </HStack>
            ))}
          </VStack>
          {more > 0 ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('todayMoreExercises', { count: more })}</Text> : null}
        </VStack>
      </Button>
      <HStack spacing={Spacing.m}>
        <Button onPress={onStart} modifiers={[buttonStyle('borderedProminent'), controlSize('large')]}>
          <Label
            title={t(isUnderWay(planned.plan) ? 'trackerResume' : 'startWorkout')}
            systemImage={Symbol.start}
            modifiers={[Type.rowTitleStrong, foregroundStyle(Colors.onAccent), frame({ maxWidth: Infinity })]}
          />
        </Button>
        <QuietButton label={t('programSkip')} onPress={onSkip} modifiers={[controlSize('large'), accessibilityLabel(t('programSkipWorkout')), accessibilityHint(t('programSkipHint'))]} />
      </HStack>
    </VStack>
  );
}

/** What today's workout came to, and its first record. */
function DoneWorkout({ plan, session, sessions }: { plan: WorkoutTemplate; session?: WorkoutSession; sessions: readonly WorkoutSession[] }) {
  const { profile } = useUserData();
  const { push } = useNavigation();
  if (!session) return <Footer symbol={Symbol.success} tint={Colors.success} title={plan.name} subtitle={t('programCompletedToday')} />;
  const records = personalRecords(session, sessions);
  const [first] = records;
  return (
    <Button
      onPress={() => push({ screen: 'workoutDetail', sessionId: session.id })}
      modifiers={[buttonStyle('plain'), accessibilityHint(t('programOpensTodaysWorkout'))]}>
      <VStack alignment="leading" spacing={Spacing.xs} modifiers={[contentShape(shapes.rectangle())]}>
        <Footer symbol={Symbol.success} tint={Colors.success} title={plan.name} subtitle={sessionFigures(session)} trailing={<Chevron />} />
        {first ? (
          <HStack spacing={Spacing.s}>
            <Image systemName={Symbol.personalRecord} modifiers={[Type.rowDetail, foregroundStyle(Colors.personalRecord)]} />
            <Text modifiers={[Type.rowDetail, lineLimit(1)]}>
              {[t('programPrCount', { count: records.length }), `${first.exerciseName} ${recordText(first, profile.submittedDistanceUnitPreference ?? 'kilometers')}`].join(' · ')}
            </Text>
          </HStack>
        ) : null}
      </VStack>
    </Button>
  );
}
