import { HStack, Picker, Section, Slider, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityValue, foregroundStyle, frame, monospacedDigit, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { IconLine, ListRow, LoadingView, RowValue, bareRow } from '@/design/components';
import { Choices, QuestionScreen, closeButton } from '@/design/question';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { latestOf, units } from '@/features/body/logBody';
import { buildPlan, choicesOf, planSaved } from '@/features/nutrition/dietPlan';
import { usePlanSaving } from '@/features/nutrition/usePlanSaving';
import { objectiveName } from '@/features/progress/goal';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { PathStack, SheetPage, usePath } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import {
  type Aim, type Body, type Direction, type Objective, goalChanges, goalSet, monthsIn, nearestTarget, rateStep, ratesFor, startingTarget, targetsOffered, timelineOf,
} from './goalSetup';

type Step = 'target' | 'rate' | 'summary';
type QuestionsProps = {
  isEditing?: boolean;
  /** A later question to open at, for a picture of it. */
  opensOn?: Step;
  /** Left out in onboarding, which has no way past a goal. */
  onClose?: () => void;
  onSaved?: () => void;
};
type Read = NonNullable<ReturnType<typeof usePlanSaving>['read']>;

/** Sets a weight goal, or edits the running one, a question at a time. The calorie target follows it at once. */
export const WeightGoalSheet = ({ onClose, ...questions }: QuestionsProps & { onClose: () => void }) => <GoalQuestions {...questions} onClose={onClose} onSaved={onClose} />;

export function GoalQuestions(props: QuestionsProps) {
  const { hasFailed, read, save } = usePlanSaving('onboardingUnableToSaveGoal');
  if (read) return <Questions {...props} read={read} save={save} />;
  return (
    <SheetPage title={t('weightGoalTitle')} onClose={props.onClose}>
      {hasFailed ? <LoadFailure title={t('planLoadFailed')} /> : <LoadingView />}
    </SheetPage>
  );
}

const about = { loseWeight: 'objectiveLoseWeightDetail', maintain: 'objectiveMaintainDetail', gainWeight: 'objectiveGainWeightDetail' } as const;
const motivation = { loseWeight: 'onboardingMotivationLose', maintain: 'onboardingMotivationMaintain', gainWeight: 'onboardingMotivationGain' } as const;
const objectives: readonly Objective[] = ['loseWeight', 'maintain', 'gainWeight'];

const steps: readonly Step[] = ['target', 'rate', 'summary'];
type Picked = { target?: number; rateKg?: number };

function Questions({ isEditing = false, opensOn, onClose, onSaved, read: { logs, expenditureKcal }, save }: QuestionsProps & { read: Read; save: ReturnType<typeof usePlanSaving>['save'] }) {
  const { uid, profile } = useUserData();
  const path = usePath<Step>();
  const { push } = path;
  useEffect(() => {
    if (opensOn) push(...steps.slice(0, steps.indexOf(opensOn) + 1));
  }, [opensOn, push]);
  // As they were when the sheet opened, so saving doesn't change the questions on their way out.
  const [opened] = useState(() => ({
    previous: logs.goal,
    editing: isEditing && logs.goal?.status === 'active' ? logs.goal : undefined,
    weightKg: latestOf(logs.measurements, 'weightKg') ?? profile.submittedWeightKilograms,
  }));
  const { previous, editing, weightKg } = opened;
  const [objective, setObjective] = useState(editing?.objective);
  /** By direction, so going back to the first question and on again loses nothing. */
  const [picked, setPicked] = useState<Partial<Record<Objective, Picked>>>({});

  const unitName = profile.submittedWeightUnitPreference ?? 'kilograms';
  const unit = units[unitName];
  const body: Body | undefined = weightKg === undefined ? undefined : { weightKg, heightCm: profile.submittedHeightCentimeters };

  const answers = (() => {
    if (!objective || !body) return undefined;
    if (objective === 'maintain') return { aim: { objective, targetKg: body.weightKg, rateKg: 0 } satisfies Aim };
    const edited = editing?.objective === objective ? editing : undefined;
    const targets = targetsOffered(objective, body, unit);
    const rates = ratesFor(objective, body);
    const target = picked[objective]?.target ?? nearestTarget(targets, edited?.targetWeightKg ?? body.weightKg, unit);
    const rateKg = picked[objective]?.rateKg ?? (edited && edited.weeklyChangeKg > 0 ? rates.snapped(edited.weeklyChangeKg) : rates.initial);
    const pick = (change: Picked) => setPicked((current) => ({ ...current, [objective]: { ...current[objective], ...change } }));
    return { toward: { direction: objective, targets, target, rates, pick }, aim: { objective, targetKg: (target ?? 0) / unit.perMetric, rateKg } satisfies Aim };
  })();

  const finish = () => {
    if (!answers || !body) return;
    const now = new Date();
    const goal = goalSet({ id: newId(), uid, now, currentKg: body.weightKg, aim: answers.aim, previous, isEditing: editing !== undefined });
    const { dietPlan, mesocycle } = logs;
    const plan = dietPlan && buildPlan({ profile, choices: choicesOf(dietPlan), expenditureKcal, goal, mesocycle }, now);
    void save([...goalChanges(uid, goal, previous), ...(plan ? [planSaved(uid, plan)] : [])], onSaved);
  };

  const render = (step: Step) => {
    if (!answers || !body) return null;
    const { aim, toward } = answers;
    switch (step) {
      case 'target':
        return toward ? (
          <QuestionScreen index={1} title={t('onboardingTargetTitle')} action={{ isDisabled: toward.target === undefined, onPress: () => path.push('rate') }}>
            <TargetQuestion {...toward} hasHeight={body.heightCm !== undefined} unitName={unitName} />
          </QuestionScreen>
        ) : null;
      case 'rate':
        return toward ? (
          <QuestionScreen index={2} title={t('onboardingRateTitle')} action={{ onPress: () => path.push('summary') }}>
            <RateQuestion {...toward} aim={aim} weightKg={body.weightKg} unitName={unitName} startsAt={startingTarget(aim, expenditureKcal, profile.submittedGender)} />
          </QuestionScreen>
        ) : null;
      case 'summary':
        return (
          <QuestionScreen index={3} title={t('onboardingSummaryTitle')} action={{ label: onClose && t('goalComplete'), onPress: finish }}>
            <Summary aim={aim} weightKg={body.weightKg} unitName={unitName} />
          </QuestionScreen>
        );
    }
  };

  return (
    <PathStack path={path} render={render}>
      <QuestionScreen
        index={0}
        title={t('onboardingObjectiveTitle')}
        subtitle={onClose ? undefined : t('onboardingObjectiveSubtitle')}
        leave={closeButton(onClose)}
        action={{ isDisabled: !answers, onPress: () => path.push(objective === 'maintain' ? 'summary' : 'target') }}>
        <Choices
          options={objectives.map((value) => ({ value, label: t(objectiveName[value]), about: t(about[value]) }))}
          selected={objective}
          footer={body ? undefined : t('onboardingNoCurrentWeight')}
          onSelect={setObjective}
        />
      </QuestionScreen>
    </PathStack>
  );
}

type Toward = {
  direction: Direction;
  targets: number[];
  target?: number;
  rates: ReturnType<typeof ratesFor>;
  pick: (change: Picked) => void;
  unitName: format.WeightUnit;
};

function TargetQuestion({ direction, targets, target, pick, unitName, hasHeight }: Toward & { hasHeight: boolean }) {
  const [lowest] = targets;
  const note =
    direction === 'gainWeight' || !hasHeight
      ? undefined
      : lowest === undefined
        ? t('onboardingAlreadyUnderweight')
        : t('onboardingLowestTarget', { lowest: format.amountIn(lowest, unitName) });
  if (target === undefined) return <Section>{note ? <Text>{note}</Text> : null}</Section>;
  return (
    <Section title={t('onboardingTargetLabel')} footer={note ? <Text>{note}</Text> : undefined}>
      <Picker
        label={t('onboardingTargetLabel')}
        selection={target}
        onSelectionChange={(whole: number) => pick({ target: whole })}
        modifiers={[pickerStyle('wheel'), frame({ height: ControlSize.wheel }), ...bareRow]}>
        {targets.map((whole) => (
          <Text key={whole} modifiers={[tag(whole)]}>
            {format.amountIn(whole, unitName)}
          </Text>
        ))}
      </Picker>
    </Section>
  );
}

const paces = { conservative: 'onboardingRateConservative', standard: 'onboardingRateStandard', aggressive: 'onboardingRateAggressive' } as const;
const weeksInMonth = 365.25 / 12 / 7;

type RateQuestionProps = Toward & { aim: Aim; weightKg: number; startsAt: ReturnType<typeof startingTarget> };

function RateQuestion({ direction, rates, pick, unitName, aim, weightKg, startsAt }: RateQuestionProps) {
  const { rateKg } = aim;
  const isLosing = direction === 'loseWeight';
  const pace = rates.paceOf(rateKg);
  const { weeks, stepKcal } = timelineOf(aim, weightKg);
  const change = (kilograms: number) => ({
    sign: isLosing ? '−' : '+',
    amount: formatNumber(format.inUnit(kilograms, unitName), 2),
    unit: format.weightSymbol(unitName),
    percent: formatNumber(rates.percentOf(kilograms), 1),
  });
  const weekly = t('onboardingWeeklyChange', change(rateKg));
  const end = (kilograms: number) => <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit()]}>{format.weight(kilograms, unitName, 2)}</Text>;
  // The slider counts steps, which are whole numbers.
  const stepsIn = (kilograms: number) => Math.round(kilograms / rateStep);
  const today = new Date();
  return (
    <>
      <Section header={<MethodInfoHeader title={t('onboardingWeeklyRate')} method="weight-change-rate" />}>
        <VStack alignment="leading" spacing={Spacing.s}>
          <Text modifiers={[Type.sectionTitle]}>{t(paces[pace])}</Text>
          <Slider
            value={stepsIn(rateKg)}
            min={stepsIn(rates.minimum)}
            max={stepsIn(rates.maximum)}
            step={1}
            label={<Text>{t('onboardingWeeklyRate')}</Text>}
            onValueChange={(value) => pick({ rateKg: rates.snapped(value * rateStep) })}
            modifiers={[accessibilityValue(weekly)]}
          />
          <HStack>
            {end(rates.minimum)}
            <Spacer />
            {end(rates.maximum)}
          </HStack>
        </VStack>
        {pace === 'aggressive' ? (
          <IconLine systemImage={Symbol.warning} title={t(isLosing ? 'onboardingRateLossWarning' : 'onboardingRateGainWarning')} modifiers={[foregroundStyle(Colors.warning)]} />
        ) : null}
        <Text>{weekly}</Text>
        <Text>{t('onboardingMonthlyChange', change(rateKg * weeksInMonth))}</Text>
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingTargetAndTimeline')} method="goal-timeline" />}>
        <Text>{t('onboardingEstimatedTarget', { kcal: formatNumber(Math.round(startsAt.kcal)) })}</Text>
        {startsAt.isCapped ? <Text>{t('onboardingDeficitCapped')}</Text> : null}
        <Text>{t('onboardingEndDate', { date: format.date(new Date(today.getFullYear(), today.getMonth(), today.getDate() + weeks * 7)) })}</Text>
        {stepKcal > 0 ? <Text>{t(isLosing ? 'onboardingStepDown' : 'onboardingStepUp', { kcal: formatNumber(stepKcal) })}</Text> : null}
      </Section>
    </>
  );
}

function Summary({ aim, weightKg, unitName }: { aim: Aim; weightKg: number; unitName: format.WeightUnit }) {
  const { objective, targetKg, rateKg } = aim;
  const { weeks } = timelineOf(aim, weightKg);
  const months = monthsIn(weeks);
  const rate = format.weight(rateKg, unitName, 2);
  const row = (title: string, value: string) => <ListRow title={title} accessory={<RowValue>{value}</RowValue>} />;
  const isMoving = objective !== 'maintain';
  return (
    <>
      <Section title={t('onboardingGoalOverview')}>
        <ListRow title={t(objectiveName[objective])} subtitle={t(about[objective])} />
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingWeightDetails')} method="weight-change-rate" />}>
        {row(t('onboardingCurrentWeight'), format.weight(weightKg, unitName))}
        {row(t('onboardingTargetLabel'), format.weight(targetKg, unitName))}
        {isMoving ? row(t('onboardingWeightChange'), format.signedWeight(targetKg - weightKg, unitName)) : null}
        {isMoving ? row(t('onboardingWeeklyRate'), t('onboardingPerWeek', { weight: rate })) : null}
      </Section>
      <Section
        header={<MethodInfoHeader title={t('onboardingTimeline')} method="goal-timeline" />}
        footer={isMoving ? <Text>{t('onboardingTimelineDetail', { rate })}</Text> : undefined}>
        <ListRow
          title={t('onboardingEstimatedTimeline')}
          subtitle={!isMoving ? t('onboardingMaintaining') : months ? t('onboardingTimelineValue', { weeks, months }) : t('streakWeeks', { weeks })}
        />
      </Section>
      <Section title={t('onboardingMotivation')}>
        <ListRow title={t('onboardingYouveGotThis')} subtitle={t(motivation[objective])} subtitleLines={12} />
      </Section>
    </>
  );
}
