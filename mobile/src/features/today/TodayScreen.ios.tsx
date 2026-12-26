import {
  Button, ContextMenu, HStack, Image, List, Menu, Picker, Section, Spacer, Text, Toolbar, ToolbarItem, VStack,
} from '@expo/ui/swift-ui';
import { accessibilityLabel, buttonStyle, foregroundStyle, labelStyle, navigationTitle, scrollIndicators, tag } from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';
import { Fragment } from 'react';

import { Chip, Glyph, ListRowButton, LoadingView, type SymbolName } from '@/design/components';
import { LoadFailure } from '@/data/LoadFailure';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { TodaysWorkoutCard } from '@/features/programs/TodaysWorkoutCard';
import { addDays } from '@/day';
import { programDay, useStartWorkout } from '@/features/workout/useStartWorkout';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { grams } from '@/format';
import { ProfileButton } from '@/features/social/ProfileButton';
import { formatNumber, t } from '@/l10n';
import type { WorkoutTemplate } from '@/models/training';
import { useNavigation } from '@/navigation';
import { notBuilt } from '@/notBuilt';
import { launchScenario } from '@/sample/scenario';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import type { ChecklistItem, ChecklistKind } from './checklist';
import { type StarterStep, starterSteps, stepGoalChoices } from './day';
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
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('coachAskCoach')} systemImage={Symbol.coach} onPress={notBuilt} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function TodayContent() {
  const today = useToday();
  const { push, present } = useNavigation();
  const { startPlan } = useStartWorkout();

  if (today.status === 'failed') return <LoadFailure title={t('todayLoadFailure')} />;
  const { items, workout, streak } = today;
  if (!items || !workout || !streak) return <LoadingView />;

  const open = (kind: ChecklistKind) => {
    if (kind === 'training' && workout.kind === 'planned') return startPlan(workout.plan, programDay(workout));
    if (kind === 'training' && workout.kind === 'done' && workout.session) return push({ screen: 'workoutDetail', sessionId: workout.session.id });
    if (kind === 'weighIn') return present({ sheet: 'logWeight' });
    if (kind === 'nutrition') return router.navigate('/nutrition');
    return notBuilt();
  };
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {today.showsStarter ? <StarterCard remaining={today.starter ?? []} onDismiss={today.dismissStarter} /> : null}
      <DayChecklist items={items} stepGoal={today.stepGoal} onPress={open} onStepGoalChosen={today.setStepGoal} />
      {today.checkInWeek ? <CheckInCard onSkip={today.skipCheckIn} /> : null}
      <TodaysWorkoutCard workout={workout} sessions={today.sessions ?? []} />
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
    </List>
  );
}

const starterRows: Record<StarterStep, { title: string; symbol: SymbolName }> = {
  firstWorkout: { title: t('todayFirstWorkout'), symbol: Symbol.workout },
  firstMeal: { title: t('todayFirstMeal'), symbol: Symbol.meal },
  firstWeighIn: { title: t('todayFirstWeighIn'), symbol: Symbol.scaleWeight },
  appleHealth: { title: t('healthConnectApple'), symbol: Symbol.steps },
};

/** A new account's first steps, until they are done or hidden. */
function StarterCard({ remaining, onDismiss }: { remaining: StarterStep[]; onDismiss: () => void }) {
  const { present } = useNavigation();
  const open = (step: StarterStep) => {
    if (step === 'firstMeal') return router.navigate('/nutrition');
    return step === 'firstWeighIn' ? present({ sheet: 'logWeight' }) : notBuilt();
  };
  return (
    <Section
      header={
        <HStack>
          <Text>{t('todayGetStarted', { done: starterSteps.length - remaining.length, total: starterSteps.length })}</Text>
          <Spacer />
          <Button label={t('todayStarterHide')} onPress={onDismiss} modifiers={[Type.rowDetail, buttonStyle('borderless')]} />
        </HStack>
      }>
      {remaining.map((step) => (
        <ListRowButton
          key={step}
          title={starterRows[step].title}
          systemImage={starterRows[step].symbol}
          onPress={() => open(step)}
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
            <Chip text={t('todayDayComplete')} systemImage={Symbol.success} ink={Colors.success} />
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
            accessory={
              <Image
                systemName={item.isDone ? Symbol.success : Symbol.notDone}
                modifiers={[Type.rowTitle, foregroundStyle(item.isDone ? Colors.success : Ink.tertiary)]}
              />
            }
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

function CheckInCard({ onSkip }: { onSkip: () => void }) {
  return (
    <Section>
      <VStack alignment="leading" spacing={Spacing.s}>
        <Text modifiers={[Type.sectionTitle]}>{t('checkInReadyTitle')}</Text>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('checkInReadyMessage')}</Text>
        <HStack spacing={Spacing.m}>
          <Button onPress={notBuilt} modifiers={[buttonStyle('borderedProminent')]}>
            <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('buttonStart')}</Text>
          </Button>
          <Button label={t('checkInSkipWeek')} onPress={onSkip} modifiers={[buttonStyle('bordered')]} />
        </HStack>
      </VStack>
    </Section>
  );
}

function ProteinGapCard({ gap }: { gap: number }) {
  const logMeal = useLogMeal();
  const { startEmpty } = useStartWorkout();
  return (
    <Section>
      <HStack spacing={Spacing.m}>
        <Glyph name={Symbol.protein} />
        <Text modifiers={[Type.rowTitle]}>{t('todayProteinGap', { amount: grams(gap) })}</Text>
        <Spacer />
        <Button label={t('nutritionLogMeal')} onPress={() => logMeal(new Date())} modifiers={[buttonStyle('bordered')]} />
      </HStack>
    </Section>
  );
}
