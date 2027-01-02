import { Button, List, Section, Text, VStack } from '@expo/ui/swift-ui';
import { padding } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useState } from 'react';

import type { Change } from '@/data/changes';
import { LoadFailure } from '@/data/LoadFailure';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { dayKeyOf, startOfDay } from '@/day';
import { CallToActionButton, ListRow, LoadingView, RowValue } from '@/design/components';
import { ToggleRow } from '@/design/rows';
import { Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { FigureWheels, weightUnits } from '@/features/body/LogBodySheet';
import { latestOf, openingFigure, units, weighInWrites, weightSpan } from '@/features/body/logBody';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { useSaveWeight } from '@/features/health/useHealth';
import { strategy } from '@/features/settings/documents';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import { SheetPage } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { type CheckInDay, type CheckInStep, type DayMark, breakEnded, breakStarted, checkInFlow, markChanges, markedDays, weekRecorded } from './checkIn';
import { adherenceText, expenditureText, proposalText, trendText } from './text';
import { useCheckIn, useCheckInActions } from './useCheckIn';

type SheetProps = { week: Date; onClose: () => void };
type CheckIn = ReturnType<typeof useCheckIn>;
type Read = CheckIn & { [K in 'logs' | 'latest']: NonNullable<CheckIn[K]> };

const titles = {
  introduction: 'checkInStepIntroduction',
  partialLogging: 'checkInStepPartialLogging',
  weighIn: 'checkInStepWeighIn',
  fasting: 'checkInStepFasting',
  loggingBreak: 'checkInStepLoggingBreak',
  programUpdate: 'checkInStepProgramUpdate',
} as const satisfies Record<CheckInStep, string>;

/** The weekly check-in: tidies the week up, a step at a time, and then says whether the target should move. */
export function CheckInSheet({ week, onClose }: SheetProps) {
  const checkIn = useCheckIn();
  const { hasFailed, logs, latest } = checkIn;
  if (logs && latest) return <Steps week={week} onClose={onClose} read={{ ...checkIn, logs, latest }} />;
  return (
    <SheetPage title={t('checkInTitle')} onClose={onClose}>
      {hasFailed ? <LoadFailure title={t('checkInLoadFailed')} /> : <LoadingView />}
    </SheetPage>
  );
}

type Answer = { label: string; onPress: () => void };

function Steps({ week, onClose, read }: SheetProps & { read: Read }) {
  const { uid, profile } = useUserData();
  const { save } = useCheckInActions();
  const { logs, latest, proposal, adherence, isPaused } = read;
  const settings = logs.strategy ?? strategy.defaults;
  const [flow] = useState(() => checkInFlow({ ...logs, week, settings, expenditureKcal: latest.kcal, isPaused }, new Date()));
  const [index, setIndex] = useState(0);
  const [marks, setMarks] = useState(() => ({
    isPartiallyLogged: markedDays(logs.annotations, 'isPartiallyLogged'),
    isFastingDay: markedDays(logs.annotations, 'isFastingDay'),
  }));
  const saveWeight = useSaveWeight();
  const [unitName, setUnitName] = useState(profile.submittedWeightUnitPreference ?? 'kilograms');
  const [weightKg, setWeightKg] = useState(() => openingFigure(latestOf(logs.measurements, 'weightKg') ?? profile.submittedWeightKilograms, weightSpan, units[unitName]));
  const step = flow.steps[index]!;
  const unit = profile.submittedWeightUnitPreference ?? 'kilograms';

  /** The last step also records the week as done. Closing before it leaves the check-in waiting, with what was answered saved. */
  const next = async () => {
    if (index < flow.steps.length - 1) return setIndex(index + 1);
    if (!(await save('checkInCompleteFailed', [weekRecorded(uid, 'lastCompletedWeekStart', week)]))) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    onClose();
  };
  /** Stays on the step when the answer isn't saved, so it is never taken for one that was. */
  const answer = async (changes: Change[], failure: Parameters<typeof save>[0] = 'checkInSaveFailed') => {
    if (await save(failure, changes)) await next();
  };
  const mark = (kind: DayMark, days: readonly CheckInDay[]) => () => void answer(markChanges(uid, kind, days, marks[kind], logs.annotations, new Date()));

  const answers: Record<CheckInStep, [Answer, Answer?]> = {
    introduction: [{ label: t('checkInContinue'), onPress: () => void next() }],
    partialLogging: [{ label: t('checkInContinue'), onPress: mark('isPartiallyLogged', flow.partialDays) }],
    weighIn: [
      {
        label: t('checkInLogWeight'),
        onPress: () => {
          const now = new Date();
          void saveWeight(weightKg, now).then((healthKitUuid) =>
            answer(weighInWrites({ id: newId(), uid, date: now, now, entries: logs.measurements, healthKitUuid }, weightKg, unitName), 'checkInLogWeightFailed'),
          );
        },
      },
      { label: t('checkInSkip'), onPress: () => void next() },
    ],
    fasting: [{ label: t('checkInContinue'), onPress: mark('isFastingDay', flow.fastingDays) }],
    loggingBreak: [{ label: t('checkInEndBreak'), onPress: () => void answer([breakEnded(uid, new Date())]) }, { label: t('checkInStayOnBreak'), onPress: () => void next() }],
    programUpdate: proposal
      ? [
          { label: t('checkInAccept'), onPress: () => void read.accept().then((isSaved) => (isSaved ? next() : undefined)) },
          { label: t('checkInNotNow'), onPress: () => void next() },
        ]
      : [{ label: t('checkInDone'), onPress: () => void next() }],
  };

  const days = (kind: DayMark, reviewed: readonly CheckInDay[]) =>
    reviewed.map(({ dayKey, intakeKcal }) => (
      <ToggleRow
        key={dayKey}
        title={format.weekdayName(startOfDay(dayKey).getDay() + 1)}
        subtitle={intakeKcal === undefined ? t('checkInNothingLogged') : format.kcal(intakeKcal)}
        isOn={marks[kind].has(dayKey)}
        onChange={(isOn) =>
          setMarks((current) => {
            const marked = new Set(current[kind]);
            if (isOn) marked.add(dayKey);
            else marked.delete(dayKey);
            return { ...current, [kind]: marked };
          })
        }
      />
    ));
  const trend = <ListRow title={t('checkInWeightTrend')} accessory={<RowValue>{trendText(latest.weeklyTrendChangeKg, unit)}</RowValue>} />;

  const content: Record<CheckInStep, () => ReactNode> = {
    introduction: () => (
      <Section header={<MethodInfoHeader title={t(flow.isLate ? 'todayLastWeek' : 'checkInLastSevenDays')} method="weight-trend" />}>
        <ListRow title={t('checkInDaysLogged')} accessory={<RowValue>{t('checkInDaysLoggedValue', { count: flow.loggedDays })}</RowValue>} />
        <ListRow title={t('checkInWeighIns')} accessory={<RowValue>{formatNumber(flow.weighIns)}</RowValue>} />
        {trend}
      </Section>
    ),
    partialLogging: () => (
      <Section header={<MethodInfoHeader title={t('checkInPartialHeader')} method="check-in-rules" />} footer={<Text>{t('checkInPartialFooter')}</Text>}>
        {days('isPartiallyLogged', flow.partialDays)}
      </Section>
    ),
    weighIn: () => (
      <>
        <Section>
          <Text>{t('checkInWeighInPrompt')}</Text>
        </Section>
        <FigureWheels label={t('logWeightWeight')} span={weightSpan} options={weightUnits} unitName={unitName} metric={weightKg} onUnitChange={setUnitName} onMetricChange={setWeightKg} />
      </>
    ),
    fasting: () => (
      <Section header={<MethodInfoHeader title={t('checkInFastingHeader')} method="check-in-rules" />} footer={<Text>{t('checkInFastingFooter')}</Text>}>
        {days('isFastingDay', flow.fastingDays)}
      </Section>
    ),
    loggingBreak: () => (
      <Section title={t('checkInOnBreakHeader')}>
        <Text>{t('checkInOnBreakDetail')}</Text>
      </Section>
    ),
    programUpdate: () => (
      <>
        {proposal ? (
          <Section header={<MethodInfoHeader title={t('checkInNewTargets')} method="target-proposal" />}>
            <Text modifiers={[Type.rowTitle]}>{proposalText(proposal)}</Text>
          </Section>
        ) : (
          <>
            {adherence ? (
              <Section header={<MethodInfoHeader title={t('checkInAboutIntake')} method="target-proposal" />}>
                <Text>{adherenceText(adherence)}</Text>
              </Section>
            ) : null}
            <Section header={<MethodInfoHeader title={t('checkInTargetsUnchanged')} method="adaptive-expenditure" />}>
              <ListRow title={t('expenditureTitle')} subtitle={expenditureText(latest)} />
              {trend}
            </Section>
          </>
        )}
        {/* Not to someone who was asked about a break they are on, even once they end it. */}
        {settings.loggingBreakEnabled && !flow.steps.includes('loggingBreak') ? (
          <Section footer={<Text>{t('checkInTakeBreakDetail')}</Text>}>
            <Button label={t('checkInStartBreak')} onPress={() => void answer([breakStarted(uid, new Date())])} />
          </Section>
        ) : null}
      </>
    ),
  };

  const [first, second] = answers[step];
  return (
    <SheetPage
      title={t(titles[step])}
      onClose={onClose}
      actions={<AskCoachItem about={{ kind: 'check_in', date: dayKeyOf(week), title: t('checkInTitle') }} />}>
      <FootButton
        button={
          <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
            <CallToActionButton label={first.label} onPress={first.onPress} />
            {second ? <CallToActionButton isPrimary={false} label={second.label} onPress={second.onPress} /> : null}
          </VStack>
        }>
        <List key={step}>{content[step]()}</List>
      </FootButton>
    </SheetPage>
  );
}
