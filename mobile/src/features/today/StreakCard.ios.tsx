import { Circle, Divider, HStack, Image, Section, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityLabel, accessibilityValue, foregroundStyle, frame, monospacedDigit, opacity, padding } from '@expo/ui/swift-ui/modifiers';

import { startOfDay } from '@/day';
import { Chip, Glyph, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { formatNumber, locale, t } from '@/l10n';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import type { Streak } from './day';

const weeks = (count: number) => t('streakWeeks', { weeks: count });

/** Weeks in a row the weekly goal was met, and this week day by day. */
export function StreakCard({ streak, today }: { streak: Streak; today: string }) {
  return (
    <Section header={<MethodInfoHeader title={t('streakTitle')} method="habits.weeklyGoal" />}>
      <VStack alignment="leading" spacing={Spacing.l}>
        <HStack spacing={Spacing.s}>
          <Glyph name={Symbol.streak} style={Colors.metric.workouts} />
          <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[accessibilityElement('combine')]}>
            <Text modifiers={[Type.display, foregroundStyle(Colors.metric.workouts)]}>{weeks(streak.weeks)}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit()]}>
              {t('streakThisWeek', { sessions: streak.sessionsThisWeek, goal: streak.goal })}
            </Text>
          </VStack>
          <Spacer />
          {streak.state === 'met' ? (
            <Chip text={t('streakGoalMet')} systemImage={Symbol.success} iconInk={Colors.metric.workouts} ink={Ink.primary} fill={Tinted.workouts} />
          ) : streak.state === 'atRisk' ? (
            <Chip text={t('streakAtRisk')} systemImage={Symbol.warning} iconInk={Colors.warning} ink={Ink.primary} fill={Tinted.workouts} />
          ) : null}
        </HStack>
        <HStack spacing={0}>
          {streak.week.map((day) => (
            <Weekday key={day.dayKey} {...day} today={today} />
          ))}
        </HStack>
        <Divider />
        <HStack modifiers={[padding({ bottom: Spacing.xs })]}>
          <Stat value={weeks(streak.best)} label={t('streakBest')} />
          <Spacer />
          <Stat value={formatNumber(streak.totalWorkouts)} label={t('streakTotalWorkouts')} alignment="trailing" />
        </HStack>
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
