import { Picker, Text } from '@expo/ui/swift-ui';
import { accessibilityHint, accessibilityLabel, controlSize, tag } from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';
import { useMemo } from 'react';

import { type Macros, macroProgress } from '@maths';

import { useUserData } from '@/data/LiveProvider';
import { QuietButton } from '@/design/components';
import { largeExercisePicture } from '@/design/exercisePictures';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { checkInFlow } from '@/features/checkIn/checkIn';
import { trendText } from '@/features/checkIn/text';
import { useCheckIn, useCheckInActions } from '@/features/checkIn/useCheckIn';
import { useConnectSteps } from '@/features/health/useHealth';
import { type Macro, itemMacros, macroOf } from '@/features/nutrition/mealDay';
import { macroName } from '@/features/nutrition/text';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { microcycleCount } from '@/features/programs/schedule';
import type { Planned, TodaysWorkout } from '@/features/programs/todaysWorkout';
import { useProgramActions } from '@/features/programs/useProgramActions';
import { useStartingFigures } from '@/features/programs/useStartingFigures';
import { strategy } from '@/features/settings/documents';
import { activeSeconds, personalRecords, recordText, sessionSetCount, volumeText } from '@/features/workout/stats';
import { programDay, useStartWorkout } from '@/features/workout/useStartWorkout';
import * as format from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';
import type { MealLog } from '@/models/nutrition';
import type { WorkoutSession } from '@/models/training';
import { useNavigation } from '@/navigation';
import { launchScenario } from '@/sample/scenario';

import { mealMacros, stepGoalChoices } from './day';
import { mealNames } from './momentText';
import { type MealName, type Moment, mealName } from './moments';
import { Figure, GoalMenu, Lines, MainAction, Message, Meter, RecordStrip, Stage, Stats, Titled, WeighInLine, WideAction } from './Stage';
import type { useToday } from './useToday';

type Today = ReturnType<typeof useToday>;
/** Everything about today, once it has arrived, and what can be changed about it. */
export type Shown = NonNullable<Today['shown']> & Pick<Today, 'setStepGoal' | 'dismissStarter'>;

/** The picked moment, filling the stage. */
export function MomentStage({ moment, today }: { moment: Moment; today: Shown }) {
  const { workout, logs } = today;
  switch (moment.kind) {
    case 'checkIn':
      return <CheckInStage week={moment.week} />;
    case 'weighIn':
      return <WeighInStage today={today} />;
    case 'meals':
      return <MealsStage meals={moment.meals} />;
    case 'nextMeal':
      return <NextMealStage today={today} meal={moment.meal} isLast={moment.isLast} />;
    case 'steps':
      return today.day.steps ? <StepsStage {...today.day.steps} onGoalChosen={today.setStepGoal} /> : null;
    case 'health':
      return <HealthStage onHide={today.dismissStarter} />;
    case 'break':
      return <BreakStage />;
    case 'rest':
      return <RestStage next={workout.kind === 'rest' ? workout.next : undefined} isComplete={today.isComplete} />;
    case 'program':
      return <ProgramStage workout={workout} />;
    case 'workout':
      if (moment.isDone) return <DoneStage name={workout.kind === 'done' ? workout.plan.name : undefined} session={today.session} sessions={logs.sessions} isComplete={today.isComplete} />;
      return workout.kind === 'planned' ? <WorkoutStage planned={workout} sessions={logs.sessions} /> : null;
  }
}

/** The art of the first exercise that has any. */
const artOf = (images: readonly (string | undefined)[]) => images.map(largeExercisePicture).find((art) => art);

function WorkoutStage({ planned, sessions }: { planned: Planned; sessions: readonly WorkoutSession[] }) {
  const { push } = useNavigation();
  const { startPlan, isUnderWay } = useStartWorkout();
  const { skip } = useProgramActions();
  const [figures] = useStartingFigures(planned, sessions, 1);
  const { plan, mesocycle, slot, minutes } = planned;
  const [first] = plan.exercises;
  return (
    <Stage
      actions={
        <>
          <MainAction label={t(isUnderWay(plan) ? 'trackerResume' : 'startWorkout')} systemImage={Symbol.start} onPress={() => startPlan(plan, programDay(planned))} />
          <QuietButton
            label={t('programSkip')}
            onPress={() => void skip(slot)}
            modifiers={[controlSize('large'), accessibilityLabel(t('programSkipWorkout')), accessibilityHint(t('programSkipHint'))]}
          />
        </>
      }>
      <Titled
        title={plan.name}
        lines={[
          t('todayWeekOf', { week: slot.cycleIndex + 1, weeks: microcycleCount(mesocycle) }),
          t('exerciseCount', { count: plan.exercises.length }),
          ...(minutes === undefined ? [] : [t('programMinutesEstimate', { minutes })]),
        ]}
        art={artOf(plan.exercises.map(({ exercise }) => exercise.imageUrl))}
        onOpen={() => push({ screen: 'workoutPlan', workoutId: plan.workoutId, mesocycleId: mesocycle.id, microcycle: slot.cycleIndex + 1 })}
        hint={t('programOpensTodaysWorkout')}
      />
      {first && figures ? <Message>{t('todayOpensAt', { exercise: first.exercise.name, figures })}</Message> : null}
    </Stage>
  );
}

type DoneProps = { name?: string; /** Missing until it has synced. */ session?: WorkoutSession; sessions: readonly WorkoutSession[]; isComplete: boolean };

/** What today's workout came to, and its first record. */
function DoneStage({ name, session, sessions, isComplete }: DoneProps) {
  const { profile } = useUserData();
  const { push } = useNavigation();
  const title = isComplete ? t('todayDayComplete') : (session?.name ?? name ?? t('todayMomentWorkout'));
  const [record] = useMemo(() => (session ? personalRecords(session, sessions) : []), [session, sessions]);
  if (!session) {
    return (
      <Stage>
        <Titled title={title} lines={[t('programCompletedToday')]} />
      </Stage>
    );
  }
  const open = () => push({ screen: 'workoutDetail', sessionId: session.id });
  const lifted = volumeText(session);
  return (
    <Stage actions={<WideAction label={t('todaySeeWorkout')} onPress={open} />}>
      <Titled
        title={title}
        lines={[isComplete ? session.name : t('programCompletedToday')]}
        art={artOf(session.exercises.map(({ imageName }) => imageName))}
        isShort
        onOpen={open}
        hint={t('programOpensTodaysWorkout')}
      />
      <Stats
        stats={[
          { value: formatNumber(Math.round((activeSeconds(session) ?? 0) / 60)), label: t('todayStatMinutes') },
          { value: formatNumber(sessionSetCount(session)), label: t('todayStatSets') },
          ...(lifted ? [{ value: lifted, label: t('todayStatLifted') }] : []),
        ]}
      />
      {record ? (
        <RecordStrip>{t('todayYourBest', { exercise: record.exerciseName, record: recordText(record, profile.submittedDistanceUnitPreference ?? 'kilometers') })}</RecordStrip>
      ) : null}
    </Stage>
  );
}

function RestStage({ next, isComplete }: { next?: Planned; isComplete: boolean }) {
  const { startPlan } = useStartWorkout();
  return (
    <Stage
      actions={
        <>
          {next ? <WideAction label={t('programStartInstead', { name: next.plan.name })} hint={t('programStartInsteadHint')} onPress={() => startPlan(next.plan, programDay(next))} /> : null}
          <QuietButton label={t('tabTraining')} onPress={() => router.navigate('/training')} modifiers={[controlSize('large')]} />
        </>
      }>
      <Titled title={t(isComplete ? 'todayDayComplete' : 'programRestDay')} />
      <Message>{t('programRestDayMessage')}</Message>
    </Stage>
  );
}

/** Nothing to train: no mesocycle is followed, it holds nothing for today, or the macrocycle is done. */
function ProgramStage({ workout }: { workout: TodaysWorkout }) {
  const { push } = useNavigation();
  const { startEmpty } = useStartWorkout();
  const { repeat } = useProgramActions();
  const choose = () => push({ screen: 'mesocycles' });
  if (workout.kind === 'macrocycleComplete') {
    return (
      <Stage
        actions={
          <>
            <MainAction label={t('programRepeatMacrocycle')} onPress={() => void repeat()} />
            <QuietButton label={t('programChooseMesocycle')} onPress={choose} modifiers={[controlSize('large')]} />
          </>
        }>
        <Titled title={t('programMacrocycleComplete', { name: workout.name })} />
        <Message>{t('programMacrocycleCompleteMessage')}</Message>
      </Stage>
    );
  }
  if (workout.kind === 'nothingScheduled') {
    return (
      <Stage actions={<MainAction label={t('startEmptyWorkout')} onPress={startEmpty} />}>
        <Titled title={t('programNothingScheduled')} />
        <Message>{t('programEmptyWorkoutMessage')}</Message>
      </Stage>
    );
  }
  return (
    <Stage actions={<MainAction label={t('programChooseMesocycle')} onPress={choose} />}>
      <Titled title={t('todayStartTraining')} art={largeExercisePicture('DumbbellSeatedShoulderPress')} isShort />
      <Message>{t('programMesocycleMeaning')}</Message>
      <WideAction label={t('startEmptyWorkout')} onPress={startEmpty} />
    </Stage>
  );
}

/** The week's check-in, while it waits. */
function CheckInStage({ week }: { week: Date }) {
  const { profile } = useUserData();
  const { present } = useNavigation();
  const { skip } = useCheckInActions();
  const { logs, latest, isPaused } = useCheckIn();
  const flow = useMemo(() => logs && latest && checkInFlow({ ...logs, week, settings: logs.strategy ?? strategy.defaults, expenditureKcal: latest.kcal, isPaused }, new Date()), [logs, latest, isPaused, week]);
  return (
    <Stage
      actions={
        <>
          <MainAction label={t('buttonStart')} onPress={() => present({ sheet: 'checkIn', week: week.getTime() })} />
          <QuietButton label={t('checkInSkip')} onPress={() => void skip(week)} modifiers={[controlSize('large'), accessibilityLabel(t('checkInSkipWeek'))]} />
        </>
      }>
      <Titled title={t('checkInTitle')} />
      <Message>{t('checkInReadyMessage')}</Message>
      {flow && latest ? (
        <Lines
          rows={[
            { name: t('checkInDaysLogged'), value: t('checkInDaysLoggedValue', { count: flow.loggedDays }) },
            { name: t('checkInWeighIns'), value: formatNumber(flow.weighIns) },
            { name: t('checkInWeightTrend'), value: trendText(latest.weeklyTrendChangeKg, profile.submittedWeightUnitPreference ?? 'kilograms'), method: 'weight-trend' },
          ]}
        />
      ) : null}
    </Stage>
  );
}

const daysShown = 30;

function WeighInStage({ today: { day, logs, now } }: { today: Shown }) {
  const { push, present } = useNavigation();
  const { latestKg, isToday, weekChangeKg, goalWeeklyChangeKg, unit } = day.weighIn;
  const log = () => present({ sheet: 'logWeight' });
  const from = new Date(now.getFullYear(), now.getMonth(), now.getDate() - daysShown);
  const recent = logs.measurements.flatMap(({ date, weightKg }) => (weightKg !== undefined && date >= from ? { at: date, value: format.inUnit(weightKg, unit) } : []));
  if (latestKg === undefined) {
    return (
      <Stage actions={<MainAction label={t('logWeightTitle')} systemImage={Symbol.add} onPress={log} />}>
        <Titled title={t('todayWeighIn')} />
        <Message>{t('todayNoWeighIns')}</Message>
      </Stage>
    );
  }
  const latest = logs.measurements.findLast(({ weightKg }) => weightKg !== undefined)!;
  const label = !isToday ? 'todayWeighedLast' : latest.date.getHours() < 12 ? 'todayWeighedMorning' : 'todayWeighedToday';
  const change = [
    ...(weekChangeKg === undefined ? [] : [t('todayWeekChange', { change: format.signedWeight(weekChangeKg, unit) })]),
    ...(goalWeeklyChangeKg ? [t('todayGoalPace', { change: format.signedWeight(goalWeeklyChangeKg, unit) })] : []),
  ];
  const see = () => push({ screen: 'metric', metric: { of: 'weightTrend' } });
  return (
    <Stage
      actions={
        isToday ? (
          <WideAction label={t('todaySeeTrend')} onPress={see} />
        ) : (
          <>
            <MainAction label={t('logWeightTitle')} systemImage={Symbol.add} onPress={log} />
            <QuietButton label={t('todaySeeTrend')} onPress={see} modifiers={[controlSize('large')]} />
          </>
        )
      }>
      <Figure value={formatNumber(format.inUnit(latestKg, unit), 1)} label={t(label, { unit: format.weightSymbol(unit) })} />
      {recent.length > 1 ? (
        <WeighInLine
          readings={recent}
          label={t('todayMonthOfWeighIns')}
          value={t('progressTrendChartValue', { first: format.amountIn(recent[0]!.value, unit, 1), last: format.amountIn(recent.at(-1)!.value, unit, 1) })}
        />
      ) : null}
      {change.length > 0 ? <Message>{format.unbroken(change)}</Message> : null}
    </Stage>
  );
}

const atMeal: Record<MealName, MessageKey & `todayKcalAt${string}`> = {
  breakfast: 'todayKcalAtBreakfast', lunch: 'todayKcalAtLunch', dinner: 'todayKcalAtDinner', snack: 'todayKcalAtSnack',
};
/** The rows there is room for. */
const rowsShown = 4;

/** One meal and its foods, or several and what each came to. */
function MealsStage({ meals }: { meals: readonly MealLog[] }) {
  const { push } = useNavigation();
  const [meal] = meals as [MealLog, ...MealLog[]];
  const isOne = meals.length === 1;
  const kcal = meals.reduce((sum, one) => sum + mealMacros(one).calories, 0);
  const rows = isOne
    ? meal.items.map((item) => ({ name: item.displayName, value: format.kcal(itemMacros(item).calories) }))
    : meals.map((one) => ({ name: format.time(one.date), value: format.kcal(mealMacros(one).calories) }));
  const left = rows.slice(rowsShown - 1);
  const most = rows.length > rowsShown;
  return (
    <Stage
      actions={
        isOne ? (
          <WideAction label={t('todaySeeMeal')} onPress={() => push({ screen: 'mealDetail', mealId: meal.mealId })} />
        ) : (
          <WideAction label={t('todaySeeFood')} onPress={() => router.navigate('/nutrition')} />
        )
      }>
      <Figure value={formatNumber(kcal)} label={isOne ? t(atMeal[mealName(meal.date)]) : t('todayKcalInMeals', { count: meals.length })} />
      <Lines rows={most ? [...rows.slice(0, rowsShown - 1), { name: `+${formatNumber(left.length)}`, value: '' }] : rows} />
    </Stage>
  );
}

const meters: readonly Macro[] = ['protein', 'carbs', 'fat'];

/** What the day has left to eat, and where to log it. */
function NextMealStage({ today: { eaten, target, proteinGap }, meal, isLast }: { today: Shown; meal?: MealName; isLast: boolean }) {
  const logMeal = useLogMeal();
  const next = proteinGap ? t('todayProteinGap', { amount: format.grams(proteinGap) }) : meal && !(meal === 'dinner' && isLast) ? t('todayMealNext', { meal: t(mealNames[meal]) }) : undefined;
  return (
    <Stage actions={<MainAction label={t('nutritionLogMeal')} systemImage={Symbol.add} onPress={() => logMeal(new Date())} />}>
      {target && target.calories > 0 ? (
        <Left eaten={eaten} target={target} isForDinner={meal === 'dinner' && isLast} detail={next} />
      ) : (
        <Figure value={formatNumber(eaten.calories)} label={t('todayKcalSoFar')} detail={next} />
      )}
    </Stage>
  );
}

function Left({ eaten, target, isForDinner, detail }: { eaten: Macros; target: Macros; isForDinner: boolean; detail?: string }) {
  const left = Math.round(target.calories - eaten.calories);
  return (
    <>
      <Figure
        value={formatNumber(Math.abs(left))}
        label={t(left < 0 ? 'todayKcalOver' : isForDinner ? 'todayKcalLeftForDinner' : 'todayKcalLeft')}
        method="habits.adherenceBand"
        detail={detail}
      />
      {meters.map((macro) => (
        <Meter
          key={macro}
          name={t(macroName[macro])}
          value={`${formatNumber(macroOf(macro, eaten))} / ${format.grams(macroOf(macro, target))}`}
          fraction={macroProgress(macroOf(macro, eaten), macroOf(macro, target))}
          color={Colors.metric[macro]}
        />
      ))}
    </>
  );
}

function StepsStage({ today, goal, onGoalChosen }: { today: number; goal: number; onGoalChosen: (goal: number) => void }) {
  const { push } = useNavigation();
  const isReached = today >= goal;
  return (
    <Stage actions={<WideAction label={t('todaySeeSteps')} onPress={() => push({ screen: 'metric', metric: { of: 'steps' } })} />}>
      <Figure value={formatNumber(today)} label={t(isReached ? 'todayStepsReached' : 'todayStepsSoFar')} />
      <Meter
        name={isReached ? t('todaySteps') : t('todayStepsToGo', { steps: formatNumber(goal - today) })}
        value={formatNumber(goal)}
        fraction={goal > 0 ? Math.min(1, today / goal) : 0}
        color={Colors.metric.steps}
      />
      <GoalMenu label={t('todayStepGoalFooter', { goal: formatNumber(goal) })} method="habits.stepGoal" startsOpen={launchScenario() === 'methodInfo'}>
        <Picker label={t('todayStepGoal')} selection={goal} onSelectionChange={(choice: number) => choice !== goal && onGoalChosen(choice)}>
          {[...new Set([...stepGoalChoices, goal])]
            .sort((a, b) => a - b)
            .map((choice) => (
              <Text key={choice} modifiers={[tag(choice)]}>
                {t('todayStepGoalChoice', { steps: formatNumber(choice) })}
              </Text>
            ))}
        </Picker>
      </GoalMenu>
    </Stage>
  );
}

function HealthStage({ onHide }: { onHide: () => void }) {
  const connect = useConnectSteps();
  return (
    <Stage
      actions={
        <>
          <MainAction label={t('healthConnectApple')} onPress={() => void connect()} />
          <QuietButton label={t('todayStarterHide')} onPress={onHide} modifiers={[controlSize('large')]} />
        </>
      }>
      <Titled title={t('todayCountSteps')} />
      <Message>{t('todayCountStepsMessage')}</Message>
    </Stage>
  );
}

/** An open logging break, which stops the check-ins, and the way out of it. */
function BreakStage() {
  const { endBreak } = useCheckInActions();
  return (
    <Stage actions={<MainAction label={t('checkInEndBreak')} onPress={() => void endBreak()} />}>
      <Titled title={t('checkInStepLoggingBreak')} />
      <Message>{t('checkInOnBreakDetail')}</Message>
    </Stage>
  );
}
