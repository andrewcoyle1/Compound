import {
  Button, ContentUnavailableView, ContextMenu, HStack, Host, Image, List, Menu, NavigationStack, Picker, Section, Spacer, Text, Toolbar, ToolbarItem, VStack,
} from '@expo/ui/swift-ui';
import { accessibilityLabel, buttonStyle, foregroundStyle, labelStyle, navigationTitle, scrollIndicators, tag, tint } from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';
import { Fragment } from 'react';

import { Chip, Glyph, ListRowButton, LoadingView, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { TodaysWorkoutCard } from '@/features/programs/TodaysWorkoutCard';
import { useWorkout } from '@/features/workout/WorkoutProvider';
import { grams } from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutTemplate } from '@/models/training';
import { notBuilt } from '@/notBuilt';
import { launchScenario } from '@/sample/scenario';
import { canTrack } from '@/sample/workout';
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
  return (
    <Host style={{ flex: 1 }}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle(t('tabToday'))]}>
          <TodayContent />
          <Toolbar.Content>
            {/* Trailing first: Expo adds each item to the left of the one before. */}
            <ToolbarItem placement="topBarTrailing">
              <Button label={t('profileTitle')} systemImage={Symbol.profile} onPress={notBuilt} modifiers={[labelStyle('iconOnly')]} />
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Menu label={t('todayLogMenu')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
                <Button label={t('nutritionLogMeal')} systemImage={Symbol.meal} onPress={notBuilt} />
                <Button label={t('logWeightTitle')} systemImage={Symbol.scaleWeight} onPress={notBuilt} />
                <Button label={t('startEmptyWorkout')} systemImage={Symbol.workout} onPress={notBuilt} />
              </Menu>
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Button label={t('coachAskCoach')} systemImage={Symbol.coach} onPress={notBuilt} modifiers={[labelStyle('iconOnly')]} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </Host>
  );
}

function TodayContent() {
  const today = useToday();
  const { workout: underWay, start } = useWorkout();
  const startWorkout = (plan: WorkoutTemplate) => {
    if (!underWay && !canTrack(plan.workoutId)) return notBuilt();
    start();
    router.push('/workout');
  };

  if (today.status === 'failed') {
    return (
      <ContentUnavailableView
        title={t('todayLoadFailure')}
        systemImage={Symbol.warning}
        actions={<Button label={t('tryAgainButton')} onPress={today.retry} modifiers={[buttonStyle('bordered')]} />}
      />
    );
  }
  const { items, workout, streak } = today;
  if (!items || !workout || !streak) return <LoadingView />;

  const open = (kind: ChecklistKind) => {
    if (kind === 'training' && workout.kind === 'planned') return startWorkout(workout.plan);
    if (kind === 'nutrition') return router.navigate('/nutrition');
    return notBuilt();
  };
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {today.showsStarter ? <StarterCard remaining={today.starter ?? []} onDismiss={today.dismissStarter} /> : null}
      <DayChecklist items={items} stepGoal={today.stepGoal} onPress={open} onStepGoalChosen={today.setStepGoal} />
      {today.checkInWeek ? <CheckInCard onSkip={today.skipCheckIn} /> : null}
      <TodaysWorkoutCard workout={workout} sessions={today.sessions ?? []} onStart={startWorkout} />
      {today.proteinGap ? <ProteinGapCard gap={today.proteinGap} /> : null}
      {today.showsReview ? (
        <Section>
          <ListRowButton
            title={t('weeklyReviewReady')}
            systemImage={Symbol.weeklyReview}
            onPress={() => {
              today.openReview();
              notBuilt();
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
          onPress={() => (step === 'firstMeal' ? router.navigate('/nutrition') : notBuilt())}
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
  return (
    <Section>
      <HStack spacing={Spacing.m}>
        <Glyph name={Symbol.protein} />
        <Text modifiers={[Type.rowTitle]}>{t('todayProteinGap', { amount: grams(gap) })}</Text>
        <Spacer />
        <Button label={t('nutritionLogMeal')} onPress={notBuilt} modifiers={[buttonStyle('bordered'), accessibilityLabel(t('nutritionLogMeal'))]} />
      </HStack>
    </Section>
  );
}
