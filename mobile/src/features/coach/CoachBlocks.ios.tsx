import { Button, HStack, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityLabel, background, buttonBorderShape, buttonStyle, foregroundStyle, frame, lineLimit, minimumScaleFactor, monospacedDigit, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { checkInWeekStart } from '@maths';

import { dayKeyOf, startOfDay } from '@/day';
import { QuietButton } from '@/design/components';
import { ChartThumbnail, ProgressThumbnail } from '@/design/charts';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { CardGrid, Flow } from '@/design/views';
import { macroName } from '@/features/nutrition/text';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { useStartWorkout } from '@/features/workout/useStartWorkout';
import { date, fullDate, placeholder } from '@/format';
import { formatNumber, t } from '@/l10n';
import { useLeaveSheet } from '@/leaveSheet';
import type { CoachBlock } from '@/models/social';
import { useNavigation } from '@/navigation';

import { type CoachAction, type CoachDrawing, type CoachPoint, type CoachStat, drawingOf } from './blocks';
import { actionTitle, figure, statTitle } from './words';

type Of<Kind extends CoachDrawing['kind']> = Extract<CoachDrawing, { kind: Kind }>;

/** What the coach drew. In a chat from another day it says which, as its figures are from then. */
export function CoachBlockView({ block, isPast, onAsk }: { block: CoachBlock; isPast: boolean; onAsk?: (question: string) => void }) {
  const drawing = drawingOf(block);
  // Buttons to today's screens and questions to ask on are no use in a chat that has ended.
  if (drawing?.kind === 'followUps') return onAsk ? <FollowUps {...drawing} onAsk={onAsk} /> : null;
  if (drawing?.kind === 'actions') return <Actions {...drawing} />;
  return (
    <VStack alignment="leading" spacing={Spacing.xs} modifiers={[accessibilityElement('ignore'), accessibilityLabel(block.fallback)]}>
      {drawing?.kind === 'trend' ? <TrendChart {...drawing} /> : null}
      {drawing?.kind === 'targets' ? <Targets {...drawing} asOf={block.asOf} /> : null}
      {drawing?.kind === 'stats' ? <CardGrid>{drawing.stats.map((stat, index) => <StatCard key={index} stat={stat} />)}</CardGrid> : null}
      {drawing ? null : (
        <CoachCard>
          <Text modifiers={[Type.rowDetail]}>{block.fallback}</Text>
        </CoachCard>
      )}
      {isPast ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('coachBlockAsOf', { date: date(startOfDay(block.asOf.slice(0, 10))) })}</Text> : null}
    </VStack>
  );
}

const CoachCard = ({ children }: { children: ReactNode }) => (
  <VStack
    alignment="leading"
    spacing={Spacing.s}
    modifiers={[padding({ all: Spacing.l }), frame({ maxWidth: Infinity, alignment: 'topLeading' }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.l }))]}>
    {children}
  </VStack>
);

const Figure = ({ value, unit }: { value: string; unit?: string }) => (
  <HStack alignment="firstTextBaseline" spacing={Spacing.xs}>
    <Text modifiers={[Type.metric, monospacedDigit(), lineLimit(1)]}>{value}</Text>
    {unit ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1), minimumScaleFactor(0.75)]}>{unit}</Text> : null}
  </HStack>
);

const trends = {
  weight: { title: 'coachBlockWeight', tint: 'scaleWeight' },
  expenditure: { title: 'coachBlockExpenditure', tint: 'expenditure' },
  steps: { title: 'coachBlockSteps', tint: 'steps' },
  exercise_e1rm: { title: 'coachBlockOneRepMax', tint: 'exercises' },
} as const;

/** The trend as a line over its readings' bars, or the readings alone. */
function TrendChart({ metric, points, trend, unit, exerciseName }: Of<'trend'>) {
  const { title, tint } = trends[metric];
  const name = metric === 'exercise_e1rm' && exerciseName ? t('coachBlockExerciseOneRepMax', { exercise: exerciseName }) : t(title);
  const readings = (points: readonly CoachPoint[]) => points.map(({ day, value }) => ({ at: startOfDay(day), value }));
  const latest = figure((trend ?? points).at(-1)?.value, unit);
  const color = Colors.metric[tint];
  return (
    <CoachCard>
      <Text modifiers={[Type.sectionTitle]}>{name}</Text>
      <Figure {...latest} />
      <ChartThumbnail
        kind={metric === 'steps' ? 'bars' : 'line'}
        height={ChartSize.trend}
        series={trend ? [{ name: t('coachBlockTrend'), color, readings: readings(trend) }] : [{ name, color, readings: readings(points) }]}
        label={name}
        value={`${latest.value} ${latest.unit ?? ''}`}
      />
    </CoachCard>
  );
}

function Targets({ day, rows, asOf }: Of<'targets'> & { asOf: string }) {
  return (
    <CoachCard>
      <Text modifiers={[Type.sectionTitle]}>{fullDate(startOfDay(day ?? asOf.slice(0, 10)))}</Text>
      {rows.map(({ nutrient, value, target, unit }) => {
        const eaten = value === undefined ? placeholder : formatNumber(value);
        const shown = `${target === undefined ? eaten : `${eaten} / ${formatNumber(target)}`} ${unit}`;
        return (
          <VStack key={nutrient} alignment="leading" spacing={Spacing.xxs}>
            <HStack modifiers={[Type.rowDetail]}>
              <Text>{t(macroName[nutrient])}</Text>
              <Spacer />
              <Text modifiers={[monospacedDigit(), foregroundStyle(Ink.secondary)]}>{shown}</Text>
            </HStack>
            <ProgressThumbnail
              amount={value ?? 0}
              target={target}
              maximum={Math.max(target ?? 0, value ?? 0, 1)}
              color={Colors.metric[nutrient]}
              height={Spacing.m}
              label={t(macroName[nutrient])}
              value={shown}
            />
          </VStack>
        );
      })}
    </CoachCard>
  );
}

const StatCard = ({ stat }: { stat: CoachStat }) => (
  <CoachCard>
    <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(2)]}>{statTitle(stat)}</Text>
    <Figure {...figure(stat.value, stat.unit)} />
  </CoachCard>
);

function Actions({ actions }: Of<'actions'>) {
  const { push, present } = useNavigation();
  const leave = useLeaveSheet();
  const logMeal = useLogMeal();
  const { startEmpty } = useStartWorkout();
  const open = (action: CoachAction) => {
    switch (action.kind) {
      case 'log_weight':
        return present({ sheet: 'logWeight' });
      case 'open_check_in':
        return present({ sheet: 'checkIn', week: startOfDay(checkInWeekStart(dayKeyOf(new Date()))).getTime() });
      case 'open_diet_plan':
        return present({ sheet: 'dietPlan' });
      case 'open_exercise':
        return push({ screen: 'exerciseDetail', exerciseId: action.exerciseId });
      case 'open_metric':
        return push({ screen: 'metric', metric: { of: action.metric === 'weight' ? 'weightTrend' : action.metric } });
      // These open over the tabs, where the coach's own sheet would be in the way.
      case 'log_meal':
        return leave(() => logMeal(new Date()));
      case 'start_workout':
        return leave(startEmpty);
    }
  };
  return (
    <Flow spacing={Spacing.s}>
      {actions.map((action, index) => (
        <QuietButton key={index} label={actionTitle(action)} onPress={() => open(action)} modifiers={[buttonBorderShape('capsule')]} />
      ))}
    </Flow>
  );
}

const FollowUps = ({ questions, onAsk }: Of<'followUps'> & { onAsk: (question: string) => void }) => (
  <VStack alignment="leading" spacing={Spacing.s}>
    <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary)]}>{t('coachFollowUpsTitle')}</Text>
    {questions.map((question) => (
      <Suggestion key={question} question={question} onPress={() => onAsk(question)} />
    ))}
  </VStack>
);

/** A question that a tap asks. */
export const Suggestion = ({ question, onPress }: { question: string; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('plain')]}>
    <HStack
      spacing={Spacing.s}
      modifiers={[padding({ all: Spacing.m }), frame({ maxWidth: Infinity, alignment: 'leading' }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.m }))]}>
      <Image systemName={Symbol.coach} modifiers={[Type.rowTitle, accessibilityHidden(true)]} />
      <Text modifiers={[Type.rowTitle]}>{question}</Text>
    </HStack>
  </Button>
);
