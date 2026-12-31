import { Circle, HStack, Image, Section, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityLabel, accessibilityValue, foregroundStyle, frame, monospacedDigit, opacity } from '@expo/ui/swift-ui/modifiers';

import { startOfDay } from '@/day';
import { Chip } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { formatNumber, locale, t } from '@/l10n';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import type { Streak } from './day';

/** This week's workouts against the goal, day by day, and the weeks in a row it was met. */
export function WeekCard({ streak, today }: { streak: Streak; today: string }) {
  return (
    <Section header={<MethodInfoHeader title={t('todayThisWeek')} method="habits.weeklyGoal" />}>
      <VStack alignment="leading" spacing={Spacing.l}>
        <HStack spacing={Spacing.s}>
          <Text modifiers={[Type.metric, foregroundStyle(Ink.primary), monospacedDigit()]}>{t('todayWorkoutsOfGoal', { sessions: streak.sessionsThisWeek, goal: streak.goal })}</Text>
          <Spacer />
          {streak.state === 'met' ? (
            <Chip text={t('streakGoalMet')} systemImage={Symbol.success} ink={Ink.primary} iconInk={Colors.metric.workouts} fill={Tinted.workouts} />
          ) : streak.state === 'atRisk' ? (
            <Chip text={t('streakAtRisk')} systemImage={Symbol.warning} ink={Ink.primary} iconInk={Colors.warning} fill={Tinted.workouts} />
          ) : null}
        </HStack>
        <HStack spacing={0}>
          {streak.week.map((day) => (
            <Weekday key={day.dayKey} {...day} today={today} />
          ))}
        </HStack>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit()]}>
          {[t('todayWeekStreak', { weeks: streak.weeks }), t('streakRecord', { best: formatNumber(streak.best), count: streak.totalWorkouts })].join(' · ')}
        </Text>
      </VStack>
    </Section>
  );
}

function Weekday({ dayKey, isTrained, today }: { dayKey: string; isTrained: boolean; today: string }) {
  const date = startOfDay(dayKey);
  const isToday = dayKey === today;
  return (
    <VStack
      spacing={Spacing.xs}
      modifiers={[
        frame({ maxWidth: Infinity }),
        accessibilityElement('ignore'),
        accessibilityLabel(date.toLocaleDateString(locale, { weekday: 'long' })),
        accessibilityValue(t(isTrained ? 'streakWorkoutLogged' : 'streakNoWorkout')),
      ]}>
      <Text modifiers={[isToday ? Type.caption2Strong : Type.caption2, foregroundStyle(isToday ? Ink.primary : Ink.secondary)]}>
        {date.toLocaleDateString(locale, { weekday: 'narrow' })}
      </Text>
      <ZStack modifiers={[frame({ width: ControlSize.day, height: ControlSize.day }), opacity(dayKey > today ? 0.5 : 1)]}>
        <Circle modifiers={[foregroundStyle(isTrained ? Colors.metric.workouts : Colors.secondaryFill)]} />
        {isTrained ? <Image systemName={Symbol.selected} modifiers={[Type.labelStrong, foregroundStyle(Colors.onPhoto)]} /> : null}
      </ZStack>
    </VStack>
  );
}
