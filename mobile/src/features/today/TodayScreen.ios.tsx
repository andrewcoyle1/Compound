import {
  Button, ContextMenu, HStack, Image, Menu, Picker, Section, Spacer, Text, Toolbar, ToolbarItem, VStack,
} from '@expo/ui/swift-ui';
import { accessibilityHidden, buttonStyle, foregroundStyle, frame, labelStyle, navigationTitle, tag } from '@expo/ui/swift-ui/modifiers';
import { router, useIsFocused } from 'expo-router';
import { Fragment } from 'react';
import type { ColorValue } from 'react-native';

import { Chip, Glyph, ListRowButton, LoadingView, type SymbolName, QuietButton } from '@/design/components';
import { LoadFailure } from '@/data/LoadFailure';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, Ink, Spacing, Type } from '@/design/tokens';
import { Dashboard, Ring } from '@/design/views';
import { CheckInCard, LoggingBreakCard } from '@/features/checkIn/Cards';
import { TodaysWorkoutCard } from '@/features/programs/TodaysWorkoutCard';
import { addDays } from '@/day';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { programDay, useStartWorkout } from '@/features/workout/useStartWorkout';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { grams } from '@/format';
import { useConnectSteps } from '@/features/health/useHealth';
import { useReminderOffer } from '@/features/notifications/useReminderOffer';
import { ProfileButton } from '@/features/social/ProfileButton';
import { formatNumber, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { launchScenario } from '@/sample/scenario';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import type { ChecklistItem, ChecklistKind } from './checklist';
import { type StarterStep, stepGoalChoices } from './day';
import { StreakCard } from './StreakCard';
import { useToday } from './useToday';

const rows: Record<ChecklistKind, { title: string; symbol: SymbolName }> = {
  training: { title: t('todayTrain'), symbol: Symbol.workout },
  nutrition: { title: t('todayEatToTarget'), symbol: Symbol.meal },
  weighIn: { title: t('todayWeighIn'), symbol: Symbol.scaleWeight },
  steps: { title: t('todaySteps'), symbol: Symbol.steps },
};

/** The user's own day: a checklist to complete, today's workout, what is waiting, the week's streak and who trained. */
export function TodayScreen() {
  const { present } = useNavigation();
  const logMeal = useLogMeal();
  const { startEmpty } = useStartWorkout();
  return (
    <Toolbar modifiers={[navigationTitle(t('tabToday'))]}>
      <TodayContent />
      <Toolbar.Content>
        {/* Trailing first: Expo adds each item to the left of the one before. */}
        <ProfileButton />
        <ToolbarItem placement="topBarTrailing">
          <Menu label={t('todayLogMenu')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
            <Button label={t('nutritionLogMeal')} systemImage={Symbol.meal} onPress={() => logMeal(new Date())} />
            <Button label={t('logWeightTitle')} systemImage={Symbol.scaleWeight} onPress={() => present({ sheet: 'logWeight' })} />
            <Button label={t('startEmptyWorkout')} systemImage={Symbol.workout} onPress={startEmpty} />
          </Menu>
        </ToolbarItem>
        <AskCoachItem about={{ kind: 'today' }} />
      </Toolbar.Content>
    </Toolbar>
  );
}

function TodayContent() {
  const today = useToday();
  const { push, present } = useNavigation();
  const { startPlan } = useStartWorkout();
  useReminderOffer('streak', { isHere: useIsFocused(), weeks: today.streak?.weeks });

  if (today.status === 'failed') return <LoadFailure title={t('todayLoadFailure')} />;
  const { items, workout, streak } = today;
  if (!items || !workout || !streak) return <LoadingView />;
  // A day with a program opens on what it asks for. Without one, the card only offers to start something.
  const hasPlan = workout.kind === 'planned' || workout.kind === 'done' || workout.kind === 'rest';
  const workoutCard = <TodaysWorkoutCard workout={workout} sessions={today.sessions ?? []} />;

  /** What there is to do about training today; on a rest day, or without a program, that is picked in Training. */
  const train = () => {
    if (workout.kind === 'planned') return startPlan(workout.plan, programDay(workout));
    if (workout.kind === 'done' && workout.session) return push({ screen: 'workoutDetail', sessionId: workout.session.id });
    return router.navigate('/training');
  };
  const open: Record<ChecklistKind, () => void> = {
    training: train,
    weighIn: () => present({ sheet: 'logWeight' }),
    nutrition: () => router.navigate('/nutrition'),
    steps: () => push({ screen: 'metric', metric: { of: 'steps' } }),
  };
  return (
    <Dashboard>
      {today.showsStarter ? <StarterCard remaining={today.starter} total={today.starterCount} onTrain={train} onDismiss={today.dismissStarter} /> : null}
      {hasPlan ? workoutCard : null}
      <DayChecklist items={items} stepGoal={today.stepGoal} onPress={(kind) => open[kind]()} onStepGoalChosen={today.setStepGoal} />
      {today.checkInWeek ? <CheckInCard week={today.checkInWeek} /> : null}
      {today.isOnBreak ? <LoggingBreakCard /> : null}
      {hasPlan ? null : workoutCard}
      {today.proteinGap ? <ProteinGapCard gap={today.proteinGap} /> : null}
      {today.showsReview ? (
        <Section>
          <ListRowButton
            title={t('weeklyReviewReady')}
            systemImage={Symbol.weeklyReview}
            onPress={() => {
              today.openReview();
              push({ screen: 'weeklyReview', week: addDays(today.thisWeek!, -7) });
            }}
          />
        </Section>
      ) : null}
      <StreakCard streak={streak} today={today.today} />
      {today.pulse ? (
        <Section>
          <ListRowButton title={today.pulse} systemImage={Symbol.friends} onPress={() => router.navigate('/social')} />
        </Section>
      ) : null}
    </Dashboard>
  );
}

const starterRows: Record<StarterStep, { title: string; symbol: SymbolName }> = {
  firstWorkout: { title: t('todayFirstWorkout'), symbol: Symbol.workout },
  firstMeal: { title: t('todayFirstMeal'), symbol: Symbol.meal },
  firstWeighIn: { title: t('todayFirstWeighIn'), symbol: Symbol.scaleWeight },
  appleHealth: { title: t('healthConnectApple'), symbol: Symbol.steps },
  strava: { title: t('stravaOfferConnect'), symbol: Symbol.cardio },
};

type StarterCardProps = { remaining: StarterStep[]; total: number; onTrain: () => void; onDismiss: () => void };

/** A new account's first steps, until they are done or hidden. */
function StarterCard({ remaining, total, onTrain, onDismiss }: StarterCardProps) {
  const { push, present } = useNavigation();
  const connectSteps = useConnectSteps();
  const logMeal = useLogMeal();
  const open: Record<StarterStep, () => void> = {
    firstWorkout: onTrain,
    firstMeal: () => logMeal(new Date()),
    firstWeighIn: () => present({ sheet: 'logWeight' }),
    appleHealth: () => void connectSteps(),
    strava: () => push({ screen: 'settings', page: 'integrations' }),
  };
  return (
    <Section
      header={
        <HStack>
          <Text>{t('todayGetStarted', { done: total - remaining.length, total })}</Text>
          <Spacer />
          <Button label={t('todayStarterHide')} onPress={onDismiss} modifiers={[Type.rowDetail, buttonStyle('borderless')]} />
        </HStack>
      }>
      {remaining.map((step) => (
        <ListRowButton
          key={step}
          title={starterRows[step].title}
          systemImage={starterRows[step].symbol}
          onPress={open[step]}
        />
      ))}
    </Section>
  );
}

type DayChecklistProps = {
  items: ChecklistItem[];
  stepGoal: number | undefined;
  onPress: (kind: ChecklistKind) => void;
  onStepGoalChosen: (goal: number) => void;
};

function DayChecklist({ items, stepGoal, onPress, onStepGoalChosen }: DayChecklistProps) {
  const done = items.filter((item) => item.isDone).length;
  const stepGoalPicker = stepGoal === undefined ? null : <StepGoalPicker goal={stepGoal} onChosen={onStepGoalChosen} />;
  return (
    <Section
      header={
        <HStack>
          <Text>{t('todayYourDay')}</Text>
          <Spacer />
          {done === items.length ? (
            <Chip text={t('todayDayComplete')} systemImage={Symbol.success} iconInk={Colors.success} ink={Ink.primary} />
          ) : (
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('todayDoneOf', { done, total: items.length })}</Text>
          )}
        </HStack>
      }
      footer={
        <VStack alignment="leading" spacing={Spacing.xxs}>
          <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
            <Text>{t('todayCalorieBandFooter')}</Text>
            <MethodInfoButton method="habits.adherenceBand" />
          </HStack>
          {stepGoal === undefined ? null : (
            <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
              {/* A menu here as well as under the row's long press, which nothing on the screen points to. */}
              <Menu
                label={
                  <HStack spacing={Spacing.xxs}>
                    <Text modifiers={[Type.label]}>{t('todayStepGoalFooter', { goal: formatNumber(stepGoal) })}</Text>
                    <Image systemName={Symbol.choose} modifiers={[Type.caption2]} />
                  </HStack>
                }>
                {stepGoalPicker}
              </Menu>
              <MethodInfoButton method="habits.stepGoal" startsOpen={launchScenario() === 'methodInfo'} />
            </HStack>
          )}
        </VStack>
      }>
      {items.map((item) => {
        const row = (
          <ListRowButton
            title={rows[item.kind].title}
            subtitle={item.detail}
            systemImage={rows[item.kind].symbol}
            value={t(item.isDone ? 'todayItemDone' : 'todayItemNotDone')}
            onPress={() => onPress(item.kind)}
            accessory={<Mark item={item} />}
          />
        );
        if (item.kind !== 'steps') return <Fragment key={item.kind}>{row}</Fragment>;
        return (
          <ContextMenu key={item.kind}>
            <ContextMenu.Trigger>{row}</ContextMenu.Trigger>
            <ContextMenu.Items>{stepGoalPicker}</ContextMenu.Items>
          </ContextMenu>
        );
      })}
    </Section>
  );
}

const ringColors: Partial<Record<ChecklistKind, ColorValue>> = { nutrition: Colors.metric.calories, steps: Colors.metric.steps };

/** A check once it is done, and until then how far along it is. */
function Mark({ item: { kind, isDone, fraction } }: { item: ChecklistItem }) {
  const size = frame({ width: ChartSize.rowRing, height: ChartSize.rowRing });
  const color = ringColors[kind];
  if (!isDone && fraction !== undefined && color) {
    return <Ring to={fraction} color={color} lineWidth={ChartSize.rowStroke} modifiers={[size, accessibilityHidden(true)]} />;
  }
  return <Image systemName={isDone ? Symbol.success : Symbol.notDone} modifiers={[Type.doneMark, foregroundStyle(isDone ? Colors.success : Ink.tertiary)]} />;
}

function StepGoalPicker({ goal, onChosen }: { goal: number; onChosen: (goal: number) => void }) {
  return (
    <Picker label={t('todayStepGoal')} selection={goal} onSelectionChange={(choice: number) => choice !== goal && onChosen(choice)}>
      {[...new Set([...stepGoalChoices, goal])]
        .sort((a, b) => a - b)
        .map((choice) => (
          <Text key={choice} modifiers={[tag(choice)]}>
            {t('todayStepGoalChoice', { steps: formatNumber(choice) })}
          </Text>
        ))}
    </Picker>
  );
}

function ProteinGapCard({ gap }: { gap: number }) {
  const logMeal = useLogMeal();
  return (
    <Section>
      <HStack spacing={Spacing.m}>
        <Glyph name={Symbol.protein} />
        <Text modifiers={[Type.rowTitle]}>{t('todayProteinGap', { amount: grams(gap) })}</Text>
        <Spacer />
        <QuietButton label={t('nutritionLogMeal')} onPress={() => logMeal(new Date())} />
      </HStack>
    </Section>
  );
}
